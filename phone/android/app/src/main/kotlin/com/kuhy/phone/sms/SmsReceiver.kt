package com.kuhy.phone.sms

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.provider.Telephony.Sms.Intents
import android.telephony.SubscriptionManager

/** Takes incoming SMS. Android drops blocked numbers before they get here. */
class SmsDeliverReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val parts = Intents.getMessagesFromIntent(intent)?.filterNotNull().orEmpty()
        if (parts.isEmpty()) return
        val subId = intent.getIntExtra(
            SubscriptionManager.EXTRA_SUBSCRIPTION_INDEX,
            SubscriptionManager.getDefaultSmsSubscriptionId(),
        )
        inBackground {
            // Stored first: Android hands a message out only once.
            val thread = try {
                Rows(context).insertReceived(parts, subId)
            } catch (_: Exception) {
                return@inBackground Notifier(context).unsaved(Rows.sender(parts), Rows.body(parts))
            }
            Notifier(context).announce(thread)
        }
    }
}
