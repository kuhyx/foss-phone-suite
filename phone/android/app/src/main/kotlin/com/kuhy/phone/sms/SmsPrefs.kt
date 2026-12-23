package com.kuhy.phone.sms

import android.content.Context
import android.content.SharedPreferences

/** The settings Dart keeps. Only what is needed without Dart is read here. */
class SmsPrefs(context: Context) {
    private val file: SharedPreferences = context.getSharedPreferences("sms", Context.MODE_PRIVATE)

    fun all(): Map<String, String> = file.all.mapValues { it.value.toString() }

    fun set(key: String, value: String?) = file.edit().putString(key, value).apply()

    fun isMuted(threadId: Long) = isOn("muted.$threadId")

    val deliveryReports get() = isOn("delivery_reports")
    val groupSms get() = isOn("group_sms")

    private fun isOn(key: String) = file.getString(key, null) == "1"
}
