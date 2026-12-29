package com.kuhy.phone

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.database.ContentObserver
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.CallLog
import android.provider.ContactsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Answers the channel that `channel_android.dart` calls. */
class Bridge(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "suite_phone/android")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newFixedThreadPool(3)
    private val provider = Provider(activity.contentResolver)
    private val system = PhoneSystem(activity)
    private val documents = Documents(activity)
    val results = ActivityResults(activity)

    private val sendChanged = Runnable { channel.invokeMethod("changed", null) }
    private var observing = false
    private val observer = object : ContentObserver(main) {
        // A sync touches many rows: tell Dart once it is quiet.
        override fun onChange(selfChange: Boolean) {
            main.removeCallbacks(sendChanged)
            main.postDelayed(sendChanged, 400)
        }
    }
    private val callListener: (Map<String, Any?>) -> Unit = { channel.invokeMethod("calls", it) }

    init {
        channel.setMethodCallHandler(::handle)
        Calls.listeners += callListener
        observe()
    }

    fun close() {
        Calls.listeners -= callListener
        activity.contentResolver.unregisterContentObserver(observer)
        main.removeCallbacks(sendChanged)
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }

    fun launched(intent: Intent) = channel.invokeMethod("launched", describe(intent))

    /** Needs the permission to read them, so it is tried again once granted. */
    private fun observe() {
        if (observing) return
        try {
            val resolver = activity.contentResolver
            resolver.registerContentObserver(ContactsContract.AUTHORITY_URI, true, observer)
            resolver.registerContentObserver(CallLog.Calls.CONTENT_URI, true, observer)
            observing = true
        } catch (_: SecurityException) {
            activity.contentResolver.unregisterContentObserver(observer)
        }
    }

    private fun describe(intent: Intent): Map<String, String?> =
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) {
            emptyMap()
        } else {
            mapOf("action" to intent.action, "data" to intent.dataString, "type" to intent.type)
        }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        val reply = Reply(result)
        try {
            if (!direct(call, reply)) inBackground(call, reply)
        } catch (e: Exception) {
            reply.failure(e)
        }
    }

    /** Quick calls; [Reply.success] is sent here or once the user has chosen. */
    private fun direct(call: MethodCall, reply: Reply): Boolean {
        val text = call.arguments as? String ?: ""
        when (call.method) {
            "hasPermissions" -> reply.success(results.hasPermissions(call.names()))
            "requestPermissions" -> results.requestPermissions(call.names()) {
                observe()
                reply.success(it)
            }
            "openAppSettings" -> reply.run { system.openAppSettings() }
            "isDefaultDialer" -> reply.success(system.isDefaultDialer())
            "requestDefaultDialer" -> results.start(system.requestDialerRole()) { ok, _ ->
                observe()
                reply.success(ok)
            }
            "getFlag" -> reply.success(system.flags.getBoolean(text, false))
            "setFlag" -> reply.run { system.flags.edit().putBoolean(text, true).apply() }
            "getList" -> reply.success(system.list(text))
            "setList" -> reply.run {
                val values = call.argument<List<String>>("values")!!.toSet()
                system.flags.edit().putStringSet(call.argument("key"), values).apply()
            }
            "sims" -> reply.success(system.sims())
            "isEmergency" -> reply.success(system.isEmergency(text))
            "placeCall" -> reply.run {
                system.placeCall(call.argument<String>("number")!!, call.argument<String>("simId"))
            }
            "callVoicemail" -> reply.run { system.callVoicemail() }
            "systemDial" -> reply.run { system.systemDial(text) }
            "sendSpecialCode" -> reply.run { system.sendSpecialCode(text) }
            "openDeviceInfo" -> reply.run { system.openDeviceInfo() }
            "openUri" -> reply.run { system.openUri(Uri.parse(text)) }
            "openDialPad" -> reply.run { system.openDialPad() }
            "clearMissedCalls" -> reply.run { system.clearMissedCalls() }
            "share" -> reply.run {
                documents.share(Uri.parse(call.argument<String>("uri")), call.argument<String>("type")!!)
            }
            "openDocument" -> choose(documents.openIntent(call.names()), reply) { documents.read(it) }
            "pickImage" -> choose(documents.imageIntent(), reply) { documents.smallJpeg(it) }
            "saveDocument" -> {
                val bytes = call.argument<ByteArray>("bytes")!!
                val intent = documents.saveIntent(call.argument("name")!!, call.argument("type")!!)
                choose(intent, reply, cancelled = false) { documents.write(it, bytes) }
            }
            "calls" -> reply.success(Calls.snapshot())
            "callAction" -> reply.run { Calls.act(activity, call.arguments()!!) }
            "closeCallScreen" -> reply.run { if (activity is CallActivity) activity.finishAndRemoveTask() }
            "setProximity" -> reply.run { Proximity.set(activity, call.arguments as Boolean) }
            "initialLaunch" -> reply.success(describe(activity.intent))
            else -> return false
        }
        return true
    }

    private fun inBackground(call: MethodCall, reply: Reply) {
        val work: () -> Any? = when (call.method) {
            "query" -> { -> provider.query(call) }
            "batch" -> { -> provider.batch(call) }
            "readBytes" -> { -> documents.readIfThere(Uri.parse(call.arguments as String)) }
            "readOnlyAccountTypes" -> { -> provider.readOnlyAccountTypes() }
            else -> return reply.notImplemented()
        }
        off(reply, work)
    }

    private fun choose(intent: Intent, reply: Reply, cancelled: Any? = null, use: (Uri) -> Any?) =
        results.start(intent) { ok, data ->
            val uri = data?.data
            if (ok && uri != null) off(reply) { use(uri) } else reply.success(cancelled)
        }

    private fun off(reply: Reply, work: () -> Any?) = worker.execute {
        val outcome = runCatching(work)
        main.post {
            outcome.fold(reply::success) { reply.failure(it) }
        }
    }

    private fun MethodCall.names(): List<String> = arguments()!!
}

/** A channel result that puts errors in words. */
class Reply(private val result: MethodChannel.Result) {
    fun success(value: Any?) = result.success(value)

    fun notImplemented() = result.notImplemented()

    fun run(action: () -> Unit) {
        action()
        result.success(null)
    }

    fun failure(e: Throwable) = when (e) {
        is SecurityException -> result.error("denied", "Android did not allow it.", e.message)
        is ActivityNotFoundException -> result.error("no_app", "No app on this phone can do it.", e.message)
        else -> result.error("failed", e.message ?: e.javaClass.simpleName, null)
    }
}
