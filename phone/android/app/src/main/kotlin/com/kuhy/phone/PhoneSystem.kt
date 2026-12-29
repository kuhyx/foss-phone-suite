package com.kuhy.phone

import android.annotation.SuppressLint
import android.app.Activity
import android.app.KeyguardManager
import android.app.role.RoleManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.telecom.PhoneAccountHandle
import android.telecom.TelecomManager
import android.telephony.TelephonyManager
import io.flutter.plugin.common.MethodCall

/** What can be read without a window; the hidden screen uses only this. */
@SuppressLint("MissingPermission") // Dart asks first; a refusal arrives as an error.
open class PhoneState(context: Context) {
    protected val telecom = context.getSystemService(TelecomManager::class.java)!!
    protected val telephony = context.getSystemService(TelephonyManager::class.java)!!
    protected val roles = context.getSystemService(RoleManager::class.java)!!
    val flags = context.getSharedPreferences("flags", Context.MODE_PRIVATE)!!

    fun list(key: String): List<String> = flags.getStringSet(key, null).orEmpty().toList()

    fun setList(call: MethodCall) {
        val values = call.argument<List<String>>("values")!!.toSet()
        flags.edit().putStringSet(call.argument("key"), values).apply()
    }

    fun isDefaultDialer() = roles.isRoleHeld(RoleManager.ROLE_DIALER)

    fun sims(): List<Map<String, Any?>> {
        val default = telecom.userSelectedOutgoingPhoneAccount
        return telecom.callCapablePhoneAccounts.map {
            mapOf(
                "id" to it.id,
                "label" to (telecom.getPhoneAccount(it)?.label?.toString() ?: "SIM"),
                "isDefault" to (it == default),
            )
        }
    }

    fun isEmergency(number: String) = telephony.isEmergencyNumber(number)
}

/** Placing calls and other parts of Android this app hands over to. */
@SuppressLint("MissingPermission") // Dart asks first; a refusal arrives as an error.
class PhoneSystem(private val activity: Activity) : PhoneState(activity) {
    fun requestDialerRole(): Intent = roles.createRequestRoleIntent(RoleManager.ROLE_DIALER)

    fun placeCall(number: String, simId: String?) {
        val extras = Bundle()
        simAccount(activity, simId)?.let {
            extras.putParcelable(TelecomManager.EXTRA_PHONE_ACCOUNT_HANDLE, it)
        }
        telecom.placeCall(Uri.fromParts("tel", number, null), extras)
    }

    fun callVoicemail() = telecom.placeCall(Uri.fromParts("voicemail", "", null), Bundle())

    /** Named, or the request could come straight back to this app. */
    fun systemDial(number: String) = activity.startActivity(
        Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null))
            .setPackage(telecom.systemDialerPackage),
    )

    fun sendSpecialCode(code: String) = telephony.sendDialerSpecialCode(code)

    fun openDeviceInfo() = activity.startActivity(Intent(Settings.ACTION_DEVICE_INFO_SETTINGS))

    fun openAppSettings() = activity.startActivity(
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activity.packageName, null)),
    )

    fun openUri(uri: Uri) {
        val action = if (uri.scheme in setOf("sms", "smsto", "mailto")) Intent.ACTION_SENDTO else Intent.ACTION_VIEW
        activity.startActivity(Intent(action, uri))
    }

    /** From the call screen, which may be on top of the lock screen. */
    fun openDialPad() {
        val open = {
            activity.startActivity(
                Intent(Intent.ACTION_DIAL).setClass(activity, MainActivity::class.java)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
        val keyguard = activity.getSystemService(KeyguardManager::class.java)
        if (!keyguard.isKeyguardLocked) return open()
        keyguard.requestDismissKeyguard(
            activity,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = open()
            },
        )
    }

    fun clearMissedCalls() {
        Notifications.cancelMissed(activity)
        if (isDefaultDialer()) telecom.cancelMissedCallsNotification()
    }

    companion object {
        @SuppressLint("MissingPermission")
        fun simAccount(context: Context, id: String?): PhoneAccountHandle? = id?.let {
            context.getSystemService(TelecomManager::class.java)
                .callCapablePhoneAccounts.firstOrNull { account -> account.id == id }
        }
    }
}
