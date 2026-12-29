package com.kuhy.phone

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.telecom.Call
import android.telecom.Call.Details
import android.telecom.CallAudioState
import android.telecom.TelecomManager
import android.telecom.VideoProfile
import java.util.concurrent.ConcurrentHashMap

/** The calls Android told [CallService] about, as `call_state.dart` reads them. */
@Suppress("DEPRECATION") // CallEndpoint, the replacement, starts with Android 14.
object Calls {
    var service: CallService? = null
    val listeners = mutableSetOf<(Map<String, Any?>) -> Unit>()

    private val calls = LinkedHashMap<String, Call>()
    private val postDial = mutableMapOf<Call, String>()

    /** What speaks against a number that rang; the notice of a missed call reads it from another thread. */
    private val warnings = ConcurrentHashMap<String, String>()
    private var next = 0
    private val main = Handler(Looper.getMainLooper())

    /** An old warning goes: the caller may be a contact by now, and nobody checks those. */
    fun add(call: Call): String {
        number(call)?.let(warnings::remove)
        return "call${next++}".also { calls[it] = call }
    }

    fun remove(call: Call) {
        calls.values.remove(call)
        postDial.remove(call)
    }

    fun clear() {
        calls.clear()
        postDial.clear()
    }

    /** The digits after a `;` in the number wait for the user. */
    fun waitToSend(call: Call, digits: String) {
        postDial[call] = digits
        changed()
    }

    /** The call may be over by now, and with it the service. */
    fun warn(context: Context, number: String, warning: String?) {
        if (warning == null) warnings.remove(number) else warnings[number] = warning
        changed()
        Notifications.warnOfMissed(context, number)
    }

    fun warning(number: String?): String? = number?.let(warnings::get)

    fun all(): Map<String, Call> = calls

    /** Something about the calls is new: screens and notifications follow. */
    fun changed() {
        val state = snapshot()
        listeners.toList().forEach { it(state) }
        service?.let(Notifications::showCalls)
    }

    fun snapshot(): Map<String, Any?> {
        val audio = service?.callAudioState
        return mapOf(
            "calls" to calls.map { (id, call) -> describe(id, call) },
            "muted" to (audio?.isMuted ?: false),
            "route" to routes.entries.firstOrNull { it.value == audio?.route }?.key,
            "routes" to routes.filterValues { (audio?.supportedRouteMask ?: 0) and it != 0 }.keys.toList(),
        )
    }

    private val routes = mapOf(
        "earpiece" to CallAudioState.ROUTE_EARPIECE,
        "wired" to CallAudioState.ROUTE_WIRED_HEADSET,
        "speaker" to CallAudioState.ROUTE_SPEAKER,
        "bluetooth" to CallAudioState.ROUTE_BLUETOOTH,
    )

    private fun describe(id: String, call: Call): Map<String, Any?> {
        val details = call.details
        return mapOf(
            "id" to id,
            "status" to status(call),
            "number" to number(call),
            "name" to details.callerDisplayName
                ?.takeIf { details.callerDisplayNamePresentation == TelecomManager.PRESENTATION_ALLOWED },
            "warning" to warning(number(call)),
            "connectedAt" to details.connectTimeMillis,
            "parentId" to call.parent?.let { parent -> calls.entries.firstOrNull { it.value == parent }?.key },
            "conference" to details.hasProperty(Details.PROPERTY_CONFERENCE),
            "canHold" to details.can(Details.CAPABILITY_HOLD),
            "canMerge" to
                (call.conferenceableCalls.isNotEmpty() || details.can(Details.CAPABILITY_MERGE_CONFERENCE)),
            "postDial" to postDial[call],
        )
    }

    fun number(call: Call): String? = call.details.handle?.schemeSpecificPart
        ?.takeIf { call.details.handlePresentation == TelecomManager.PRESENTATION_ALLOWED }

    fun status(call: Call) = when (call.details.state) {
        Call.STATE_RINGING, Call.STATE_SIMULATED_RINGING -> "ringing"
        Call.STATE_SELECT_PHONE_ACCOUNT -> "selectSim"
        Call.STATE_NEW, Call.STATE_CONNECTING, Call.STATE_PULLING_CALL -> "connecting"
        Call.STATE_DIALING -> "dialing"
        Call.STATE_ACTIVE -> "active"
        Call.STATE_HOLDING -> "holding"
        else -> "ending"
    }

    fun act(context: Context, args: Map<String, Any?>) {
        val action = args["action"]
        val service = service
        when (action) {
            "mute" -> return service?.setMuted(args["on"] as Boolean) ?: Unit
            "route" -> return service?.setAudioRoute(routes.getValue(args["route"] as String)) ?: Unit
        }
        // The call may have ended while the finger was on its way.
        val call = calls[args["id"]] ?: return
        when (action) {
            "answer" -> call.answer(VideoProfile.STATE_AUDIO_ONLY)
            "decline" -> call.reject(Call.REJECT_REASON_DECLINED)
            "hangUp" -> call.disconnect()
            "hold" -> call.hold()
            "unhold" -> call.unhold()
            "dtmf" -> {
                call.playDtmfTone((args["key"] as String).first())
                main.postDelayed({ call.stopDtmfTone() }, DTMF_MILLIS)
            }
            "postDial" -> {
                call.postDialContinue(args["on"] as Boolean)
                postDial.remove(call)
                changed()
            }
            "merge" -> call.conferenceableCalls.firstOrNull()?.let(call::conference)
                ?: call.mergeConference()
            "selectSim" -> PhoneSystem.simAccount(context, args["sim"] as String)
                ?.let { call.phoneAccountSelected(it, false) }
        }
    }

    private const val DTMF_MILLIS = 150L
}

/** Turns the screen off while the phone is at the ear. */
object Proximity {
    private var lock: PowerManager.WakeLock? = null

    @SuppressLint("WakelockTimeout") // Held as long as the call; the service releases it.
    fun set(context: Context, on: Boolean) {
        if (on && lock == null) {
            val power = context.getSystemService(PowerManager::class.java)
            if (!power.isWakeLockLevelSupported(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK)) return
            lock = power.newWakeLock(PowerManager.PROXIMITY_SCREEN_OFF_WAKE_LOCK, "phone:ear")
                .apply { acquire() }
        } else if (!on) {
            lock?.release(PowerManager.RELEASE_FLAG_WAIT_FOR_NO_PROXIMITY)
            lock = null
        }
    }
}
