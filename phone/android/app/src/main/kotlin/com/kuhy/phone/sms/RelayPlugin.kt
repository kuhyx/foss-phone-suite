package com.kuhy.phone.sms

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.lifecycle.DefaultLifecycleObserver
import androidx.lifecycle.LifecycleOwner
import com.kuhy.phone.relay.People
import com.kuhy.phone.relay.Relay
import com.kuhy.phone.relay.Relay_
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.embedding.engine.plugins.lifecycle.HiddenLifecycleReference
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Answers the channel of `lib/sms/relay/relay_android.dart`, which describes every method. */
class RelayPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler, DefaultLifecycleObserver {
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newCachedThreadPool()
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private val tell: (String) -> Unit = { state -> main.post { channel.invokeMethod("state", state) } }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "suite_phone/relay")
        channel.setMethodCallHandler(this)
        RelayLink.listeners.add(tell)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        RelayLink.listeners.remove(tell)
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) =
        (binding.lifecycle as HiddenLifecycleReference).lifecycle.addObserver(this)

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivity() = Unit

    override fun onDetachedFromActivityForConfigChanges() = Unit

    override fun onStart(owner: LifecycleOwner) = RelayLink.shown()

    override fun onStop(owner: LifecycleOwner) {
        RelayLink.hidden()
        worker.execute(RelayLink::rest)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) = worker.execute {
        val outcome = runCatching { answer(call) }
        main.post {
            outcome.fold(result::success) {
                when (it) {
                    is SmsError -> result.error(it.code, it.message, null)
                    else -> result.error("failed", "That did not work. Try again.", it.toString())
                }
            }
        }
    }

    private fun answer(call: MethodCall): Any? {
        if (call.method == "isPaired") return RelayLink.isPaired(context)
        if (call.method == "sendPlain") return sendPlain(call)
        if (call.method == "openDefaultApps") return openDefaultApps()
        return RelayLink.use(context) { relay ->
            if (call.method == "pair") RelayLink.pair(relay) else null.also { change(relay, call) }
        }
    }

    private fun change(relay: Relay_, call: MethodCall) = when (call.method) {
        "stopPairing" -> RelayLink.stopPairing(relay)
        "unpair" -> relay.unpair()
        "send" -> {
            val message = Relay.newMessage(call.argument<String>("text")!!)
            call.argument<List<Map<String, Any>>>("files")!!.forEach {
                message.addFile(it["bytes"] as ByteArray, it["name"] as String, it["type"] as String)
            }
            relay.send(people(call), message)
        }
        "markRead" -> relay.markRead(people(call))
        "deleteThread" -> relay.deleteConversation(people(call))
        "deleteMessage" ->
            relay.deleteMessage(people(call), call.argument<Number>("date")!!.toLong(), call.argument<String>("text")!!)
        else -> throw SmsError("failed", "This version cannot do that. Update the app.")
    }

    private fun people(call: MethodCall): People =
        Relay.newPeople().apply { call.argument<List<String>>("numbers")!!.forEach(::add) }

    private fun openDefaultApps(): Any? {
        val list = Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(list)
        return null
    }

    /** Any app may do this; Android itself writes the message into its database. */
    private fun sendPlain(call: MethodCall): Any? {
        val manager = Sims.manager(context, Sims.choose(context, null))
        val parts = manager.divideMessage(call.argument<String>("text")!!)
        call.argument<List<String>>("numbers")!!.forEach {
            manager.sendMultipartTextMessage(it, null, parts, null, null)
        }
        return null
    }
}
