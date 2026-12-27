package app.toli

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

/** Keeps the room alive for two minutes after the app is left, then closes it. Never longer. */
class RoomService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private val close = Runnable { end() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val host = intent?.getBooleanExtra("host", false) ?: false
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel("room", "Open room", NotificationManager.IMPORTANCE_LOW)
        )
        val note = NotificationCompat.Builder(this, "room").setSmallIcon(R.drawable.ic_stat)
            .setContentTitle(if (host) "Your room is open" else "You are in a room")
            .setContentText(if (host) "It closes in 2 minutes unless you come back" else "You leave in 2 minutes unless you come back")
            .setOngoing(true).setContentIntent(openApp(this)).build()
        val type = if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SHORT_SERVICE else 0
        ServiceCompat.startForeground(this, 1, note, type)
        handler.removeCallbacks(close)
        handler.postDelayed(close, 120_000)
        return START_NOT_STICKY
    }

    private fun end() {
        handler.removeCallbacks(close)
        MainActivity.channel?.invokeMethod("away", null)
        // Give the goodbye packets a moment to leave.
        handler.postDelayed({ stopSelf() }, 800)
    }

    override fun onTimeout(startId: Int) = end()

    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }
}
