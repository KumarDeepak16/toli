package app.toli

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Runs as long as the room is open. It starts while Toli is in front, because Android may refuse it later,
 * and keeps the room alive while another app is in front, for three hours at most. With no room it runs
 * only while Toli is behind another app, so that friends can still ping.
 */
class RoomService : Service() {
    companion object {
        const val CLOSE = "close"
        private const val AWAY = "away"
        private const val LONGEST = 3 * 60 * 60 * 1000L
        var open = false
        var host = false

        /** Friends may ping while Toli is behind another app. */
        var reach = false
        private var behind = false

        /** Android ends the app when a service is stopped before it showed its notification. */
        private var up = false

        /** Once more when the screen comes or goes: [away] keeps the phone awake and starts the three hours. */
        fun start(c: Context, away: Boolean) {
            behind = away
            try {
                val i = Intent(c, RoomService::class.java).setAction(if (away) AWAY else null)
                if (up) c.startService(i) else ContextCompat.startForegroundService(c, i)
            } catch (_: IllegalStateException) {
                // Android refused; the room lasts as long as the process does.
            }
        }

        fun stop(c: Context) {
            open = false
            behind = false
            if (up) c.stopService(Intent(c, RoomService::class.java))
        }
    }

    private val handler = Handler(Looper.getMainLooper())
    private val close = Runnable { end() }
    private val awake by lazy {
        getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "toli:room").apply { setReferenceCounted(false) }
    }
    private val wifi by lazy {
        @Suppress("DEPRECATION")
        applicationContext.getSystemService(WifiManager::class.java).createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "toli:room").apply { setReferenceCounted(false) }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == CLOSE) {
            end()
            return START_NOT_STICKY
        }
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("room", "Open room", NotificationManager.IMPORTANCE_LOW)
        )
        val stop = PendingIntent.getService(this, 1, Intent(this, RoomService::class.java).setAction(CLOSE), PendingIntent.FLAG_IMMUTABLE)
        val note = NotificationCompat.Builder(this, "room").setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(if (!open) "Friends can ping you" else if (host) "Your room is open" else "You are in a room")
            .setContentText(if (!open) "Until you swipe Toli away" else if (host) "Friends can join while you are away" else "Your seat is safe while you are away")
            .setOngoing(true).setContentIntent(openApp(this))
            .addAction(0, if (!open) "Stop" else if (host) "Close room" else "Leave room", stop).build()
        val type = if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE else 0
        ServiceCompat.startForeground(this, 1, note, type)
        up = true
        handler.removeCallbacks(close)
        // Closed again before it was up.
        if (!open && !(reach && behind)) stopSelf()
        else if (behind) {
            // Without these the processor and Wi-Fi sleep with the screen, and everybody drops out.
            // Waiting for a ping is not worth that much battery.
            if (open) {
                awake.acquire(LONGEST)
                wifi.acquire()
            } else rest()
            handler.postDelayed(close, LONGEST)
        } else rest()
        return START_NOT_STICKY
    }

    private fun rest() {
        if (awake.isHeld) awake.release()
        if (wifi.isHeld) wifi.release()
    }

    private fun end() {
        handler.removeCallbacks(close)
        MainActivity.channel?.invokeMethod(if (open) "away" else "quiet", null)
        // Give the goodbye packets a moment to leave.
        handler.postDelayed({ stopSelf() }, 800)
    }

    /** Swiped away from the recent apps: that closes Toli, and the room with it. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        open = false
        stopSelf()
        // Otherwise the screen ends it, once it is done itself.
        if (!MainActivity.alive) MainActivity.end()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        rest()
        up = false
        super.onDestroy()
    }
}
