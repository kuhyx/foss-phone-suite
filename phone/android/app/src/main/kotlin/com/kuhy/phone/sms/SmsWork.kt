package com.kuhy.phone.sms

import android.content.Context
import android.content.Intent
import android.net.Uri
import io.flutter.plugin.common.MethodCall

/** The calls from Dart that need no window; they run off the main thread. */
class SmsWork(private val context: Context) {
    /** Told apart from an answer of null. */
    object Unknown

    private val files = SharedFiles(context)
    private val prefs = SmsPrefs(context)

    fun answer(call: MethodCall): Any? = when (call.method) {
        "sims" -> Sims.list(context)
        "maxMmsSize" -> Sims.maxMmsSize(context, call.int("simId"))
        "threadFor" -> Rows(context).threadFor(call.argument<List<String>>("numbers")!!)
        "sendText" -> TextSender(context).send(
            call.long("threadId"),
            call.argument("numbers")!!,
            call.argument("text")!!,
            call.int("simId"),
            call.argument("deliveryReport")!!,
        ).map(Uri::toString)
        "sendMms" -> MmsSender(context).send(
            call.long("threadId"),
            call.argument("numbers")!!,
            call.argument("text")!!,
            call.argument<List<Map<String, Any>>>("parts")!!.map {
                Attachment(it["bytes"] as ByteArray, it["type"] as String, it["name"] as String)
            },
            call.int("simId"),
        ).toString()
        "retry" -> call.uri().let {
            if (it.authority == "mms") MmsSender(context).retry(it) else TextSender(context).retry(it)
            null
        }
        "download" -> nothing { MmsDownloader(context).start(call.uri(), isAutomatic = false) }
        "fileInfo" -> files.info(call.uri())
        "jpeg" -> files.jpeg(call.uri(), call.int("maxSide")!!, call.int("quality")!!)
        "clearNotification" -> nothing { Notifier(context).clear(call.long("threadId")) }
        "prefs" -> prefs.all()
        "setPref" -> nothing { prefs.set(call.argument("key")!!, call.argument("value")) }
        else -> Unknown
    }

    /** The window to open for "share" and "openFile". */
    fun outgoing(call: MethodCall): Intent {
        val type = call.argument<String>("type")
        val name = call.argument<String>("name")
        return if (call.method == "openFile") {
            files.viewIntent(call.uri(), type!!, name!!)
        } else {
            files.shareIntent(call.argument("text"), call.argument<String>("uri")?.let(Uri::parse), type, name)
        }
    }

    private fun nothing(action: () -> Unit): Any? {
        action()
        return null
    }

    private fun MethodCall.int(name: String) = argument<Number>(name)?.toInt()

    private fun MethodCall.long(name: String) = argument<Number>(name)!!.toLong()

    private fun MethodCall.uri(): Uri = Uri.parse(argument("uri"))
}
