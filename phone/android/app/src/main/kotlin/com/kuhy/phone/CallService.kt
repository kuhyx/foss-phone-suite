package com.kuhy.phone

import android.app.ActivityManager
import android.content.Intent
import android.telecom.Call
import android.telecom.CallAudioState
import android.telecom.DisconnectCause
import android.telecom.InCallService
import android.widget.Toast

/** Android binds this during calls while Phone is the default phone app. */
@Suppress("OVERRIDE_DEPRECATION") // See Calls.
class CallService : InCallService() {
    private val callback = object : Call.Callback() {
        override fun onStateChanged(call: Call, state: Int) = Calls.changed()
        override fun onDetailsChanged(call: Call, details: Call.Details) = Calls.changed()
        override fun onParentChanged(call: Call, parent: Call?) = Calls.changed()
        override fun onChildrenChanged(call: Call, children: MutableList<Call>) = Calls.changed()
        override fun onConferenceableCallsChanged(call: Call, others: MutableList<Call>) = Calls.changed()
        override fun onPostDialWait(call: Call, remaining: String) = Calls.waitToSend(call, remaining)
    }

    override fun onCallAdded(call: Call) {
        Calls.service = this
        Calls.add(call)
        call.registerCallback(callback)
        Calls.changed()
        // A ringing phone shows its full-screen notification instead, except
        // while an app holds the screen: Android then shows no notification.
        if (Calls.status(call) != "ringing" || !Notifications.canRing(this) || isScreenHeld()) {
            startActivity(CallActivity.intent(this))
        }
        val number = Calls.number(call)
        if (Calls.status(call) == "ringing" && !number.isNullOrBlank() && call.details.contactDisplayName == null) {
            CallerCheck.start(this, number)
        }
    }

    private fun isScreenHeld(): Boolean =
        getSystemService(ActivityManager::class.java).lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE

    override fun onCallRemoved(call: Call) {
        call.unregisterCallback(callback)
        Calls.remove(call)
        explain(call.details.disconnectCause)
        if (Calls.all().isEmpty()) Proximity.set(this, false)
        Calls.changed()
    }

    override fun onCallAudioStateChanged(state: CallAudioState) = Calls.changed()

    override fun onBringToForeground(showDialpad: Boolean) =
        startActivity(CallActivity.intent(this))

    override fun onUnbind(intent: Intent): Boolean {
        Calls.clear()
        Calls.changed()
        Calls.service = null
        Proximity.set(this, false)
        return super.onUnbind(intent)
    }

    /** Why a call did not go through, in the words of Android or the network. */
    private fun explain(cause: DisconnectCause?) {
        val failed = setOf(DisconnectCause.ERROR, DisconnectCause.BUSY, DisconnectCause.RESTRICTED)
        if (cause?.code !in failed) return
        val text = cause?.description?.takeIf { it.isNotBlank() } ?: cause?.label
        if (!text.isNullOrBlank()) Toast.makeText(this, text, Toast.LENGTH_LONG).show()
    }
}
