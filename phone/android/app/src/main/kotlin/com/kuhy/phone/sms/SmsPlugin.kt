package com.kuhy.phone.sms

import android.app.Activity
import android.app.role.RoleManager
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/** Answers the channel that `lib/sms/sms_android.dart` describes. */
class SmsPlugin :
    FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler,
    PluginRegistry.ActivityResultListener, PluginRegistry.NewIntentListener,
    PluginRegistry.RequestPermissionsResultListener, ActivityPluginBinding.OnSaveInstanceStateListener {
    private lateinit var channel: MethodChannel
    private lateinit var work: SmsWork
    private lateinit var changes: MessageChanges
    private lateinit var worker: ExecutorService
    private val main = Handler(Looper.getMainLooper())
    private var binding: ActivityPluginBinding? = null
    private val activity: Activity
        get() = binding?.activity ?: throw SmsError("failed", "The window was closed. Try again.")
    private val waiting = mutableMapOf<Int, (Int, Intent?) -> Unit>()
    private var launchTaken = false
    private var openThread: Long? = null

    override fun onAttachedToEngine(engine: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(engine.binaryMessenger, "suite_phone/sms")
        channel.setMethodCallHandler(this)
        work = SmsWork(engine.applicationContext)
        worker = Executors.newFixedThreadPool(2)
        changes = MessageChanges(engine.applicationContext) { channel.invokeMethod("changed", null) }
        changes.start()
        worker.execute { runCatching { MmsDownloader(engine.applicationContext).recover() } }
    }

    override fun onDetachedFromEngine(engine: FlutterPlugin.FlutterPluginBinding) {
        changes.stop()
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding
        binding.addActivityResultListener(this)
        binding.addOnNewIntentListener(this)
        binding.addRequestPermissionsResultListener(this)
        binding.addOnSaveStateListener(this)
    }

    override fun onDetachedFromActivity() {
        // The call window has a plugin of its own: its end leaves the conversation in the other window open.
        if (Notifier.openThread == openThread) Notifier.openThread = null
        binding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onDetachedFromActivityForConfigChanges() {
        binding = null
    }

    override fun onSaveInstanceState(state: Bundle) = state.putBoolean(LAUNCH_TAKEN, launchTaken)

    override fun onRestoreInstanceState(state: Bundle?) {
        launchTaken = state?.getBoolean(LAUNCH_TAKEN) ?: false
    }

    override fun onNewIntent(intent: Intent): Boolean {
        val launch = Launches.describe(intent, activity.packageName) ?: return false
        launchTaken = true
        channel.invokeMethod("launched", launch)
        // The rest of the app may want to see it too.
        return false
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, results: IntArray): Boolean {
        if (changes.start()) channel.invokeMethod("changed", null)
        return false
    }

    override fun onActivityResult(code: Int, resultCode: Int, data: Intent?): Boolean {
        val done = waiting.remove(code) ?: return false
        done(resultCode, data)
        return true
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) = answering(result) {
        when (call.method) {
            "isDefault" -> result.success(holdsSmsRole(activity))
            "requestDefault" -> requestRole(result)
            "pickPictures" -> pickPictures(result)
            "pickFiles" -> start(FILES, documents("*/*")) { _, data -> result.success(chosen(data)) }
            "initialLaunch" -> {
                val launch = if (launchTaken) null else Launches.describe(activity.intent, activity.packageName)
                launchTaken = true
                result.success(launch)
            }
            "setOpenThread" -> {
                openThread = call.argument<Number>("threadId")?.toLong()
                Notifier.openThread = openThread
                result.success(null)
            }
            "share", "openFile" -> off(result, { work.outgoing(call) }) {
                SharedFiles.open(activity, it)
                result.success(null)
            }
            else -> off(result, { work.answer(call) }) {
                if (it == SmsWork.Unknown) result.notImplemented() else result.success(it)
            }
        }
    }

    private fun answering(result: MethodChannel.Result, action: () -> Unit) = try {
        action()
    } catch (e: SmsError) {
        result.error(e.code, e.message, null)
    } catch (e: Exception) {
        result.error("failed", "That did not work. Try again.", e.toString())
    }

    private fun <T> off(result: MethodChannel.Result, job: () -> T, done: (T) -> Unit) = worker.execute {
        val outcome = runCatching(job)
        main.post { answering(result) { done(outcome.getOrThrow()) } }
    }

    private fun start(code: Int, intent: Intent, done: (Int, Intent?) -> Unit) {
        waiting[code] = done
        try {
            activity.startActivityForResult(intent, code)
        } catch (e: Exception) {
            waiting.remove(code)
            throw e
        }
    }

    private fun requestRole(result: MethodChannel.Result) {
        val roles = activity.getSystemService(RoleManager::class.java)
        if (!roles.isRoleAvailable(RoleManager.ROLE_SMS) || holdsSmsRole(activity)) {
            return result.success(holdsSmsRole(activity))
        }
        val context = activity.applicationContext
        start(ROLE, roles.createRequestRoleIntent(RoleManager.ROLE_SMS)) { _, _ ->
            // The role brings the permission to read messages with it.
            if (changes.start()) channel.invokeMethod("changed", null)
            result.success(holdsSmsRole(context))
        }
    }

    private fun pickPictures(result: MethodChannel.Result) {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Intent(MediaStore.ACTION_PICK_IMAGES)
                .putExtra(MediaStore.EXTRA_PICK_IMAGES_MAX, minOf(10, MediaStore.getPickImagesMaxLimit()))
        } else {
            documents("image/*")
        }
        start(PICTURES, intent.setType("image/*")) { _, data -> result.success(chosen(data)) }
    }

    private fun documents(type: String) = Intent(Intent.ACTION_OPEN_DOCUMENT)
        .addCategory(Intent.CATEGORY_OPENABLE)
        .setType(type)
        .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)

    private fun chosen(data: Intent?): List<String> {
        val clip = data?.clipData ?: return listOfNotNull(data?.data?.toString())
        return (0 until clip.itemCount).map { clip.getItemAt(it).uri.toString() }
    }

    private companion object {
        // Away from the codes the rest of the app counts up from 100.
        const val ROLE = 41
        const val PICTURES = 42
        const val FILES = 43
        const val LAUNCH_TAKEN = "sms_launch_taken"
    }
}
