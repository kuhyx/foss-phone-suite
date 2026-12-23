package com.kuhy.phone.sms

import android.app.role.RoleManager
import android.content.Context
import android.telephony.SmsManager
import android.telephony.SubscriptionInfo
import android.telephony.SubscriptionManager

/** An error whose [code] and sentence are part of the contract with Dart. */
class SmsError(val code: String, message: String) : Exception(message)

fun holdsSmsRole(context: Context): Boolean =
    context.getSystemService(RoleManager::class.java).isRoleHeld(RoleManager.ROLE_SMS)

fun requireSmsRole(context: Context) {
    if (!holdsSmsRole(context)) {
        throw SmsError("not_default", "Make Phone the default SMS app first.")
    }
}

object Sims {
    private fun active(context: Context): List<SubscriptionInfo> = try {
        context.getSystemService(SubscriptionManager::class.java).activeSubscriptionInfoList.orEmpty()
    } catch (_: SecurityException) {
        emptyList()
    }

    fun list(context: Context): List<Map<String, Any>> {
        val default = SubscriptionManager.getDefaultSmsSubscriptionId()
        return active(context).sortedBy { it.simSlotIndex }.map {
            mapOf(
                "id" to it.subscriptionId,
                "label" to (it.displayName?.toString() ?: "SIM ${it.simSlotIndex + 1}"),
                "isDefault" to (it.subscriptionId == default),
            )
        }
    }

    /** The SIM to send with: the asked one, or the default, or the only one. */
    fun choose(context: Context, asked: Int?): Int {
        val ids = active(context).map { it.subscriptionId }
        val default = SubscriptionManager.getDefaultSmsSubscriptionId()
        return when {
            asked != null && asked in ids -> asked
            asked != null && ids.isNotEmpty() ->
                throw SmsError("no_sim", "That SIM is not in the phone. Choose another one.")
            default in ids -> default
            else -> ids.firstOrNull()
                ?: throw SmsError("no_sim", "There is no active SIM. Insert one or switch it on.")
        }
    }

    fun manager(context: Context, subId: Int): SmsManager =
        context.getSystemService(SmsManager::class.java).createForSubscriptionId(subId)

    fun maxMmsSize(context: Context, asked: Int?): Int {
        val subId = asked ?: SubscriptionManager.getDefaultSmsSubscriptionId()
        val size = manager(context, subId).carrierConfigValues
            ?.getInt(SmsManager.MMS_CONFIG_MAX_MESSAGE_SIZE, 0) ?: 0
        return if (size > 0) size else 300 * 1024
    }

    /**
     * This phone's own number, which many SIM cards do not know. The first way also asks the
     * carrier but needs a permission; the second is open to every SMS app.
     */
    fun ownNumber(context: Context, subId: Int): String? {
        val known = runCatching {
            context.getSystemService(SubscriptionManager::class.java).getPhoneNumber(subId)
        }.getOrDefault("")
        return known.ifBlank { active(context).find { it.subscriptionId == subId }?.number }?.ifBlank { null }
    }
}
