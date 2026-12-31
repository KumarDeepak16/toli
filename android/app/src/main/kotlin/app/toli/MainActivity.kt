package app.toli

import android.Manifest
import android.app.Activity
import android.app.ActivityManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.media.SoundPool
import android.net.Uri
import android.os.BatteryManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.telephony.TelephonyManager
import android.util.Log
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.concurrent.thread
import kotlin.math.abs

/** The few things Flutter cannot do alone: sounds, battery state, notifications, room lifetime. */
class MainActivity : FlutterActivity() {
    companion object {
        const val ALERTS = "alerts"
        private const val ENGINE = "toli"
        var channel: MethodChannel? = null
        var alive = false

        /** Ends Dart, and with it the room. Only when the app is really gone. */
        fun end() {
            FlutterEngineCache.getInstance().run {
                val engine = get(ENGINE)
                remove(ENGINE)
                // The closing screen may still hear from Android, so the engine outlives it by a moment.
                Handler(Looper.getMainLooper()).post { engine?.destroy() }
            }
            channel = null
            song?.release()
            song = null
            pool?.release()
            pool = null
            clips.clear()
            ready.clear()
            early.clear()
        }

        // As old as the engine, not as the activity: Dart loads the sounds only once.
        private var pool: SoundPool? = null

        /** Plays on while another app is in front, as long as the room does. */
        private var song: MediaPlayer? = null

        /** The live voice of Toli puts the phone in the same state as a call in another app. */
        private var talked = false
        private var calls: Any? = null

        private fun inCall(c: Context) = when (c.getSystemService(AudioManager::class.java).mode) {
            AudioManager.MODE_RINGTONE, AudioManager.MODE_IN_CALL -> true
            AudioManager.MODE_IN_COMMUNICATION -> !talked
            else -> false
        }

        /** No song over a phone call: silent here at once, and back in step with the others after it. */
        private fun watchCalls(c: Context) {
            if (Build.VERSION.SDK_INT < 31 || calls != null) return
            val on = AudioManager.OnModeChangedListener {
                if (inCall(c)) song?.run { if (isPlaying) pause() } else channel?.invokeMethod("songback", null)
            }
            calls = on
            c.getSystemService(AudioManager::class.java).addOnModeChangedListener(c.mainExecutor, on)
        }
        private val clips = HashMap<String, Int>()
        private val ready = HashSet<Int>()

        /** Asked for while still loading: played as soon as it is there, unless that is too late. */
        private val early = HashMap<Int, Pair<Float, Long>>()
    }

    private var roomOpen
        get() = RoomService.open
        set(v) { RoomService.open = v }
    private var hosting
        get() = RoomService.host
        set(v) { RoomService.host = v }
    private val powerWatch = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            channel?.invokeMethod("power", low(i) || weak())
        }
    }

    override fun onCreate(state: Bundle?) {
        // Links only come as new intents, see LinkActivity. One that starts the app is an old one, remembered by Android.
        if (intent.action == Intent.ACTION_VIEW) intent = Intent(Intent.ACTION_MAIN)
        super.onCreate(state)
        alive = true
    }

    // Android may throw this screen away while another app is in front. The engine is kept apart from
    // it, so the room goes on and the app comes back exactly where it was.
    override fun provideFlutterEngine(context: Context): FlutterEngine = FlutterEngineCache.getInstance().run {
        get(ENGINE) ?: FlutterEngine(context.applicationContext).also { put(ENGINE, it) }
    }

    private fun newPool() = SoundPool.Builder().setMaxStreams(6).setAudioAttributes(
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        ).build().apply {
            setOnLoadCompleteListener { pool, id, status ->
                if (status == 0) {
                    ready.add(id)
                    early.remove(id)?.let { (v, at) ->
                        if (SystemClock.uptimeMillis() - at < 400) pool.play(id, v, v, 1, 0, 1f)
                    }
                }
            }
        }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        if (pool == null) pool = newPool()
        notifications().createNotificationChannel(
            NotificationChannel(ALERTS, "Game alerts", NotificationManager.IMPORTANCE_HIGH)
        )
        ContextCompat.registerReceiver(
            this, powerWatch, IntentFilter(Intent.ACTION_BATTERY_CHANGED), ContextCompat.RECEIVER_NOT_EXPORTED
        )
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "toli/device").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> {
                        val loader = FlutterInjector.instance().flutterLoader()
                        for (path in call.arguments<List<String>>()!!) {
                            assets.openFd(loader.getLookupKeyForAsset(path)).use { clips[path] = pool!!.load(it, 1) }
                        }
                        result.success(null)
                    }
                    "play" -> {
                        val id = clips[call.argument<String>("path")]
                        val v = call.argument<Double>("volume")!!.toFloat()
                        if (id != null) {
                            if (id in ready) pool?.play(id, v, v, 1, 0, 1f)
                            else early[id] = v to SystemClock.uptimeMillis()
                        }
                        result.success(null)
                    }
                    "speak" -> speak(call.arguments(), result)
                    "hush" -> {
                        hush()
                        result.success(null)
                    }
                    "record" -> record(call.argument("path")!!, call.argument("ms")!!, result)
                    "recorded" -> result.success(recorded())
                    "level" -> result.success(loud)
                    "songshrink" -> {
                        val from = call.argument<String>("from")!!
                        val to = call.argument<String>("to")!!
                        val longest = call.argument<Int>("longest")!!
                        thread {
                            val ms = runCatching { shrinkSong(from, to, longest) }.onFailure { Log.w("toli", "song: $it") }.getOrNull()
                            Handler(Looper.getMainLooper()).post { result.success(ms) }
                        }
                    }
                    "songopen" -> {
                        song?.release()
                        song = runCatching {
                            MediaPlayer().apply {
                                setAudioAttributes(
                                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build()
                                )
                                setDataSource(call.arguments<String>()!!)
                                setOnCompletionListener { channel?.invokeMethod("songover", null) }
                                prepare()
                            }
                        }.getOrNull()
                        // One that does not open must not hold up the list.
                        if (song == null) Handler(Looper.getMainLooper()).post { channel?.invokeMethod("songover", null) }
                        watchCalls(applicationContext)
                        result.success(null)
                    }
                    "songtalk" -> {
                        talked = true
                        result.success(null)
                    }
                    "songset" -> {
                        song?.run {
                            val at = call.argument<Int>("at")!!
                            // A jump can be heard, so small differences stay.
                            if (abs(currentPosition - at) > 150) seekTo(at.toLong(), MediaPlayer.SEEK_CLOSEST)
                            if (call.argument<Boolean>("on")!! && !inCall(this@MainActivity)) start() else if (isPlaying) pause()
                        }
                        result.success(null)
                    }
                    "songend" -> {
                        song?.release()
                        song = null
                        result.success(null)
                    }
                    "power" -> result.success(low(registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))) || weak())
                    // The network's country needs no permission, and says no more than "India".
                    "about" -> result.success(
                        mapOf(
                            "country" to getSystemService(TelephonyManager::class.java)?.networkCountryIso.orEmpty()
                                .ifEmpty { resources.configuration.locales[0].country }.uppercase(),
                            "android" to Build.VERSION.RELEASE,
                            "model" to Build.MODEL
                        )
                    )
                    "awake" -> {
                        if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                    "room" -> {
                        val open = call.argument<Boolean>("open")!!
                        val fresh = open && !roomOpen
                        roomOpen = open
                        hosting = call.argument<Boolean>("host")!!
                        if (fresh || !open && !front && RoomService.reach) RoomService.start(this@MainActivity, away = !front)
                        else if (!open) RoomService.stop(this@MainActivity)
                        result.success(null)
                    }
                    "reach" -> {
                        RoomService.reach = call.arguments == true
                        result.success(null)
                    }
                    "ask" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        ) requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1)
                        result.success(null)
                    }
                    "notify" -> {
                        alert(call.argument("title")!!, call.argument("body")!!, call.argument("picture"))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun notifications() = getSystemService(NotificationManager::class.java)

    /** 20% or less, and not charging. */
    private fun low(battery: Intent?): Boolean {
        val level = battery?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
        val scale = battery?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
        return level >= 0 && level * 100 <= scale * 20 && battery?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) == 0
    }
    private fun weak() = getSystemService(ActivityManager::class.java).isLowRamDevice

    private var speaker: MediaPlayer? = null
    private var spoken: MethodChannel.Result? = null

    private fun asset(path: String) = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(path)

    private fun speak(path: String?, result: MethodChannel.Result) {
        hush()
        spoken = result
        speaker = MediaPlayer()
        // A clip that cannot be played is simply over at once.
        runCatching {
            speaker!!.apply {
                // Recordings are files, everything else ships inside the app.
                if (path!!.startsWith("/")) setDataSource(path)
                else assets.openFd(asset(path)).use { setDataSource(it.fileDescriptor, it.startOffset, it.length) }
                setOnCompletionListener { hush() }
                setOnErrorListener { _, _, _ -> hush(); true }
                prepare()
                start()
            }
        }.onFailure { hush() }
    }

    private fun hush() {
        speaker?.release()
        speaker = null
        spoken?.success(null)
        spoken = null
    }

    @Volatile private var taking = false
    private var taker: Thread? = null
    private var taken = 0

    /** Loudest sample of the last piece, 0 to 1. */
    @Volatile private var loud = 0.0
    private var asking: MethodChannel.Result? = null

    /**
     * Records mono 16 bit WAV, plain enough for Dart to turn it around.
     * Answers "on" when recording, "ready" when the microphone was only just allowed, "no" otherwise.
     */
    private fun record(path: String, ms: Int, result: MethodChannel.Result) {
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            asking?.success("no")
            asking = result
            return requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), 2)
        }
        hush()
        recorded()
        val rate = 16000
        val size = maxOf(8192, AudioRecord.getMinBufferSize(rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT))
        val mic = runCatching {
            AudioRecord(MediaRecorder.AudioSource.MIC, rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, size).also {
                it.startRecording()
                check(it.recordingState == AudioRecord.RECORDSTATE_RECORDING)
            }
        }.getOrNull() ?: return result.success("no")
        taking = true
        taken = 0
        taker = thread {
            val sound = ByteArrayOutputStream()
            val part = ByteArray(2048)
            while (taking && sound.size() < ms * rate / 1000 * 2) {
                val n = mic.read(part, 0, part.size)
                if (n < 0) break
                sound.write(part, 0, n)
                var top = 0
                for (i in 0 until n - 1 step 2) top = maxOf(top, abs((part[i + 1].toInt() shl 8) or (part[i].toInt() and 0xff)))
                loud = top / 32768.0
            }
            loud = 0.0
            runCatching { mic.stop() }
            mic.release()
            val n = sound.size()
            val head = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
                .put("RIFF".toByteArray()).putInt(36 + n).put("WAVEfmt ".toByteArray()).putInt(16)
                .putShort(1).putShort(1).putInt(rate).putInt(rate * 2).putShort(2).putShort(16)
                .put("data".toByteArray()).putInt(n)
            runCatching { File(path).outputStream().use { it.write(head.array()); sound.writeTo(it) } }.onSuccess { taken = n }
        }
        result.success("on")
    }

    /** Ends a recording. False when there was none, or it was too short to keep. */
    private fun recorded(): Boolean {
        val t = taker ?: return false
        taking = false
        taker = null
        t.join(1500)
        return taken > 16000 * 2 / 4
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<String>, grants: IntArray) {
        super.onRequestPermissionsResult(code, names, grants)
        if (code != 2) return
        asking?.success(if (grants.firstOrNull() == PackageManager.PERMISSION_GRANTED) "ready" else "no")
        asking = null
    }

    private fun alert(title: String, body: String, picture: String?) {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return
        val face = picture?.let { p -> runCatching { assets.open(asset(p)).use(BitmapFactory::decodeStream) }.getOrNull() }
        notifications().notify(
            2, NotificationCompat.Builder(this, ALERTS).setLargeIcon(face).setColor(0xFFFFB020.toInt()).setSmallIcon(R.drawable.ic_stat)
                .setContentTitle(title).setContentText(body).setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_HIGH).setContentIntent(openApp(this)).build()
        )
    }

    private var front = false

    override fun onPause() {
        super.onPause()
        front = false
        hush()
        recorded()
        if ((roomOpen || RoomService.reach) && !isFinishing) RoomService.start(this, away = true)
    }

    override fun onResume() {
        super.onResume()
        front = true
        if (roomOpen) RoomService.start(this, away = false) else RoomService.stop(this)
        notifications().cancel(2)
    }

    override fun onDestroy() {
        unregisterReceiver(powerWatch)
        val over = isFinishing
        alive = false
        super.onDestroy()
        if (over) {
            RoomService.stop(this)
            end()
        }
    }
}

/**
 * The door for invite links. Android remembers how a task was started and starts it the same way again
 * later, so a link must never be what opened the app: first the app as from its icon, then the link.
 */
class LinkActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val app = Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(Intent(app).setAction(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER))
        // A text shared from another app comes in as a link too.
        val link = if (intent.action == Intent.ACTION_SEND) {
            Uri.Builder().scheme("toli").authority("song").appendQueryParameter("text", intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty().take(2000)).build()
        } else intent.data
        startActivity(Intent(app).setAction(Intent.ACTION_VIEW).setData(link))
        finish()
    }
}

fun openApp(c: Context): PendingIntent = PendingIntent.getActivity(
    c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE
)
