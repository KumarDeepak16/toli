package app.toli

import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaCodecInfo.CodecProfileLevel
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.SystemClock
import java.io.File
import java.nio.ByteBuffer

/** Small enough for a slow line, and for the 3 MB that pass where two phones have no direct one. */
private const val RATE = 56_000
private const val MOST = 2_800_000L

/**
 * Writes the song in [from] to [to], as AAC of about 400 KB a minute unless it is small already. Returns its length in
 * milliseconds, or -1 when it is longer than [longest]. Throws when it cannot be read.
 */
fun shrinkSong(from: String, to: String, longest: Int): Int {
    val src = MediaExtractor()
    var decoder: MediaCodec? = null
    var encoder: MediaCodec? = null
    var muxer: MediaMuxer? = null
    try {
        src.setDataSource(from)
        val track = (0 until src.trackCount).first { src.getTrackFormat(it).getString(MediaFormat.KEY_MIME)!!.startsWith("audio/") }
        src.selectTrack(track)
        val format = src.getTrackFormat(track)
        val us = format.getLong(MediaFormat.KEY_DURATION)
        if (us / 1000 > longest) return -1
        // Small already.
        if (File(from).length() < 2_000_000) {
            File(from).copyTo(File(to), overwrite = true)
            return (us / 1000).toInt()
        }
        format.setInteger(MediaFormat.KEY_PCM_ENCODING, AudioFormat.ENCODING_PCM_16BIT)
        decoder = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!).apply { configure(format, null, null, 0); start() }
        val file = MediaMuxer(to, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        muxer = file
        // A broken file must not keep the phone busy for ever.
        val end = SystemClock.elapsedRealtime() + 120_000
        fun inTime() = check(SystemClock.elapsedRealtime() < end) { "took too long" }

        val info = MediaCodec.BufferInfo()
        var out = -1
        var fed = false
        var done = false
        var rate = 0
        var channels = 0
        var frames = 0L

        /** Moves what the encoder has ready into the file. */
        fun write() {
            val e = encoder ?: return
            while (true) {
                val i = e.dequeueOutputBuffer(info, 0)
                if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    out = file.addTrack(e.outputFormat)
                    file.start()
                } else if (i >= 0) {
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 && info.size > 0) file.writeSampleData(out, e.getOutputBuffer(i)!!, info)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) done = true
                    e.releaseOutputBuffer(i, false)
                } else return
            }
        }

        /** A free place in the encoder, emptying it meanwhile. */
        fun room(): Int {
            while (true) {
                val i = encoder!!.dequeueInputBuffer(5_000)
                write()
                if (i >= 0) return i
                inTime()
            }
        }

        // The piece being filled for the encoder.
        var at = -1
        var into: ByteBuffer? = null
        fun hand(flags: Int) {
            val n = into!!.position()
            encoder!!.queueInputBuffer(at, 0, n, frames * 1_000_000 / rate, flags)
            frames += n / (2 * channels)
            at = -1
        }

        val part = MediaCodec.BufferInfo()
        while (true) {
            inTime()
            // As much as fits, so that the decoder never waits.
            while (!fed) {
                val i = decoder.dequeueInputBuffer(0)
                if (i < 0) break
                val n = src.readSampleData(decoder.getInputBuffer(i)!!, 0)
                fed = n < 0
                decoder.queueInputBuffer(i, 0, maxOf(n, 0), maxOf(src.sampleTime, 0), if (fed) MediaCodec.BUFFER_FLAG_END_OF_STREAM else 0)
                src.advance()
            }
            val o = decoder.dequeueOutputBuffer(part, 5_000)
            if (o < 0) continue
            if (encoder == null) {
                // Only now it is known what really comes out.
                val real = decoder.outputFormat
                rate = real.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                channels = real.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                val bits = minOf(RATE.toLong(), MOST * 8_000_000 / maxOf(us, 1)).toInt()
                encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC).apply {
                    configure(MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, rate, channels).apply {
                        setInteger(MediaFormat.KEY_AAC_PROFILE, CodecProfileLevel.AACObjectHE)
                        setInteger(MediaFormat.KEY_BIT_RATE, bits)
                        // Big pieces: handing over each small one costs far more than the work itself.
                        setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 1 shl 17)
                    }, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
                    start()
                }
            }
            val pcm = decoder.getOutputBuffer(o)!!.apply { position(part.offset); limit(part.offset + part.size) }
            while (pcm.hasRemaining()) {
                if (at < 0) {
                    at = room()
                    into = encoder.getInputBuffer(at)!!.apply { clear() }
                }
                val n = minOf(into!!.remaining(), pcm.remaining())
                into!!.put(pcm.duplicate().apply { limit(position() + n) })
                pcm.position(pcm.position() + n)
                if (!into!!.hasRemaining()) hand(0)
            }
            val last = part.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
            decoder.releaseOutputBuffer(o, false)
            if (last) break
        }
        if (at < 0) {
            at = room()
            into = encoder!!.getInputBuffer(at)!!.apply { clear() }
        }
        hand(MediaCodec.BUFFER_FLAG_END_OF_STREAM)
        while (!done) {
            write()
            inTime()
            Thread.sleep(2)
        }
        file.stop()
        return (us / 1000).toInt()
    } finally {
        src.release()
        runCatching { decoder?.release() }
        runCatching { encoder?.release() }
        runCatching { muxer?.release() }
    }
}
