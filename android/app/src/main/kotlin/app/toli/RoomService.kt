package app.toli

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/** Keeps the room alive while another app is in front, until it is closed, or for three hours at most. */
class RoomService : Service() {
    companion object {
        const val CLOSE = "close"
        private const val LONGEST = 3 * 60 * 60 * 1000L
        var open = false
        var host = false
    }

    private val handler = Handler(Looper.getMainLooper())
    private val close = Runnable { end() }
    private val awake by lazy {
        getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "toli:room").apply { setReferenceCounted(false) }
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
            .setContentTitle(if (host) "Your room is open" else "You are in a room")
            .setContentText(if (host) "Friends can join while you are away" else "Your seat is safe while you are away")
            .setOngoing(true).setContentIntent(openApp(this))
            .addAction(0, if (host) "Close room" else "Leave room", stop).build()
        val type = if (Build.VERSION.SDK_INT >= 29) ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE else 0
        ServiceCompat.startForeground(this, 1, note, type)
        // Without it the processor sleeps with the screen, and everybody drops out.
        awake.acquire(LONGEST)
        handler.removeCallbacks(close)
        handler.postDelayed(close, LONGEST)
        return START_NOT_STICKY
    }

    private fun end() {
        handler.removeCallbacks(close)
        MainActivity.channel?.invokeMethod("away", null)
        // Give the goodbye packets a moment to leave.
        handler.postDelayed({ stopSelf() }, 800)
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        stopSelf()
        // Otherwise the screen ends it, once it is done itself.
        if (!MainActivity.alive) MainActivity.end()
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        if (awake.isHeld) awake.release()
        super.onDestroy()
    }
}
