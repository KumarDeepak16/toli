package app.toli

import android.Manifest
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
import android.media.MediaPlayer
import android.media.SoundPool
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.view.WindowManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** The few things Flutter cannot do alone: sounds, battery state, notifications, room lifetime. */
class MainActivity : FlutterActivity() {
    companion object {
        const val ALERTS = "alerts"
        var channel: MethodChannel? = null
    }

    private var roomOpen = false
    private var hosting = false
    private lateinit var pool: SoundPool
    private val clips = HashMap<String, Int>()
    private val ready = HashSet<Int>()

    /** Asked for while still loading: played as soon as it is there, unless that is too late. */
    private val early = HashMap<Int, Pair<Float, Long>>()

    private val powerWatch = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            channel?.invokeMethod("power", saving())
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        pool = SoundPool.Builder().setMaxStreams(6).setAudioAttributes(
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        ).build()
        pool.setOnLoadCompleteListener { _, id, status ->
            if (status == 0) {
                ready.add(id)
                early.remove(id)?.let { (v, at) ->
                    if (SystemClock.uptimeMillis() - at < 400) pool.play(id, v, v, 1, 0, 1f)
                }
            }
        }
        notifications().createNotificationChannel(
            NotificationChannel(ALERTS, "Game alerts", NotificationManager.IMPORTANCE_HIGH)
        )
        ContextCompat.registerReceiver(
            this, powerWatch, IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED), ContextCompat.RECEIVER_NOT_EXPORTED
        )
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "toli/device").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> {
                        val loader = FlutterInjector.instance().flutterLoader()
                        for (path in call.arguments<List<String>>()!!) {
                            assets.openFd(loader.getLookupKeyForAsset(path)).use { clips[path] = pool.load(it, 1) }
                        }
                        result.success(null)
                    }
                    "play" -> {
                        val id = clips[call.argument<String>("path")]
                        val v = call.argument<Double>("volume")!!.toFloat()
                        if (id != null) {
                            if (id in ready) pool.play(id, v, v, 1, 0, 1f)
                            else early[id] = v to SystemClock.uptimeMillis()
                        }
                        result.success(null)
                    }
                    "speak" -> speak(call.arguments(), result)
                    "hush" -> {
                        hush()
                        result.success(null)
                    }
                    "power" -> result.success(saving() || weak())
                    "awake" -> {
                        if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                    "room" -> {
                        roomOpen = call.argument<Boolean>("open")!!
                        hosting = call.argument<Boolean>("host")!!
                        if (!roomOpen) stopService(Intent(this@MainActivity, RoomService::class.java))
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
    private fun saving() = getSystemService(PowerManager::class.java).isPowerSaveMode
    private fun weak() = getSystemService(ActivityManager::class.java).isLowRamDevice

    private var speaker: MediaPlayer? = null
    private var spoken: MethodChannel.Result? = null

    private fun asset(path: String) = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(path)

    private fun speak(path: String?, result: MethodChannel.Result) {
        hush()
        spoken = result
        speaker = MediaPlayer()
        // A sound the player added may be broken: then it is simply over at once.
        runCatching {
            speaker!!.apply {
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

    // Leaving the app starts a short service so the room survives sharing the invite.
    override fun onPause() {
        super.onPause()
        hush()
        if (roomOpen && !isFinishing) try {
            startForegroundService(Intent(this, RoomService::class.java).putExtra("host", hosting))
        } catch (_: IllegalStateException) {
            // Android refused; the room lasts as long as the process does.
        }
    }

    override fun onResume() {
        super.onResume()
        stopService(Intent(this, RoomService::class.java))
        notifications().cancel(2)
    }

    override fun onDestroy() {
        stopService(Intent(this, RoomService::class.java))
        unregisterReceiver(powerWatch)
        channel = null
        pool.release()
        super.onDestroy()
    }
}

fun openApp(c: Context): PendingIntent = PendingIntent.getActivity(
    c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE
)
