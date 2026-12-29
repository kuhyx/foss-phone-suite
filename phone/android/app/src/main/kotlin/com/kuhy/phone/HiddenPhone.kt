package com.kuhy.phone

import android.content.ContentResolver
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import com.kuhy.hidden_screen.HiddenApp
import com.kuhy.hidden_screen.Refused
import com.kuhy.phone.sms.SmsWork
import com.kuhy.phone.sms.holdsSmsRole
import io.flutter.embedding.engine.FlutterEngine
import java.io.FileNotFoundException

/**
 * Phone on the hidden screen. It shows the real calls, messages and contacts, so it answers only what reads them:
 * no call, no message, no change. A method that is not named here is refused; test/hidden_phone_test.dart holds the list.
 */
class HiddenPhone : HiddenApp {
    override fun attach(context: Context, engine: FlutterEngine) {
        val phone = PhoneState(context)
        val provider = Provider(context.contentResolver)
        val sms = SmsWork(context)
        answer(engine, "suite_phone/android") { call ->
            when (call.method) {
                "hasPermissions" -> call.arguments<List<String>>()!!.all {
                    context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
                }
                "isDefaultDialer" -> phone.isDefaultDialer()
                "getFlag" -> phone.flags.getBoolean(call.arguments as String, false)
                "getList" -> phone.list(call.arguments as String)
                "sims" -> phone.sims()
                "isEmergency" -> phone.isEmergency(call.arguments as String)
                "calls" -> Calls.snapshot()
                "initialLaunch" -> emptyMap<String, String?>()
                "query" -> provider.query(call)
                "readBytes" -> context.contentResolver.bytes(Uri.parse(call.arguments as String))
                "readOnlyAccountTypes" -> provider.readOnlyAccountTypes()
                else -> throw Refused()
            }
        }
        // The link sends and marks read, so the hidden screen acts as if there were none.
        answer(engine, "suite_phone/relay") { call ->
            when (call.method) {
                "isPaired" -> false
                else -> throw Refused()
            }
        }
        answer(engine, "suite_phone/sms") { call ->
            when (call.method) {
                "isDefault" -> holdsSmsRole(context)
                "sims", "maxMmsSize", "fileInfo", "jpeg", "prefs" -> sms.answer(call)
                // It keeps the notice of the open conversation away; here there is nobody to see one.
                "initialLaunch", "setOpenThread" -> null
                else -> throw Refused()
            }
        }
    }

    private fun ContentResolver.bytes(uri: Uri): ByteArray? = try {
        openInputStream(uri)?.use { it.readBytes() }
    } catch (_: FileNotFoundException) {
        null
    }
}
