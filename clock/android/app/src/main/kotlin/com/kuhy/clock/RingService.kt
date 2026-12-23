package com.kuhy.clock

import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import org.json.JSONObject

/** Rings until someone stops it, one thing at a time, in the order they went off. */
class RingService : Service() {
    private val main = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { finish(missed = true) }
    private lateinit var notices: Notices
    private lateinit var noise: Noise

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        notices = Notices(this)
        noise = Noise(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            RING -> {
                ringing = ringing + ringOf(JSONObject(intent.getStringExtra(WHAT)!!))
                // Every startForegroundService call must be answered, also while another one rings.
                show()
                if (ringing.size == 1) begin()
            }
            LATER -> later()
            STOP -> finish(missed = false)
        }
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        noise.stop()
        main.removeCallbacks(giveUp)
        ringing = emptyList()
        awake?.takeIf { it.isHeld }?.release()
        awake = null
        super.onDestroy()
    }

    private fun show() = startForeground(NOTIFICATION, notices.ringing(ringing.first()))

    private fun begin() {
        val ring = ringing.first()
        noise.start(ring.sound, ring.vibrate)
        main.removeCallbacks(giveUp)
        main.postDelayed(giveUp, GIVE_UP_MS)
        ClockStore.changed()
    }

    private fun later() {
        val ring = ringing.firstOrNull() ?: return stopSelf()
        val store = ClockStore(this)
        if (ring.isTimer) store.changeTimer(ring.id) { extended(it) } else store.snooze(ring)
        finish(missed = false)
    }

    /** Ends the first ring and goes on with the one behind it, if any. */
    private fun finish(missed: Boolean) {
        ringing.firstOrNull()?.takeIf { missed }?.let(notices::missed)
        ringing = ringing.drop(1)
        noise.stop()
        if (ringing.isEmpty()) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            ClockStore.changed()
        } else {
            show()
            begin()
        }
    }

    companion object {
        const val LATER = "later"
        const val STOP = "stop"
        private const val RING = "ring"
        private const val WHAT = "what"
        private const val NOTIFICATION = 1
        private const val GIVE_UP_MS = 10 * Alarm.MINUTE
        private var awake: PowerManager.WakeLock? = null

        /** What rings now, first to last. */
        var ringing: List<Ring> = emptyList()
            private set

        fun intent(context: Context, action: String): Intent =
            Intent(context, RingService::class.java).setAction(action)

        fun ring(context: Context, ring: Ring) {
            // The phone may fall asleep again between this call and the service starting.
            if (awake == null) {
                awake = context.getSystemService(PowerManager::class.java)
                    .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "clock:ring")
                    .apply { setReferenceCounted(false) }
            }
            awake?.acquire(GIVE_UP_MS + Alarm.MINUTE)
            context.startForegroundService(intent(context, RING).putExtra(WHAT, ring.toJson().toString()))
        }
    }
}
