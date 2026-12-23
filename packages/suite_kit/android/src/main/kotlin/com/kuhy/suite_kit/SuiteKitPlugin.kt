package com.kuhy.suite_kit

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.File
import java.util.concurrent.Executors

private const val REQUEST_CODE = 0x5EED
private const val ALL_FILES = "all_files"

class SuiteKitPlugin :
    FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.RequestPermissionsResultListener {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var binding: ActivityPluginBinding? = null
    private var pending: MethodChannel.Result? = null
    private var asked: List<String> = emptyList()
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(b: FlutterPlugin.FlutterPluginBinding) {
        context = b.applicationContext
        channel = MethodChannel(b.binaryMessenger, "suite_kit/system").also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(b: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "has" -> result.success(names(call).all(::granted))
                "request" -> request(names(call), result)
                "openAppSettings" -> {
                    start(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri()))
                    result.success(null)
                }
                "openFile" -> {
                    val file = File(call.argument<String>("path")!!)
                    val view = Intent(Intent.ACTION_VIEW)
                        .setDataAndType(SuiteFileProvider.uri(context, file), call.argument<String>("mime"))
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    start(view)
                    result.success(null)
                }
                "openUri" -> {
                    val uri = Uri.parse(call.argument<String>("uri"))
                    val view = Intent(Intent.ACTION_VIEW)
                        .setDataAndType(uri, call.argument<String>("mime"))
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    start(view)
                    result.success(null)
                }
                "shareFiles" -> {
                    shareFiles(call.argument<List<String>>("paths")!!, call.argument<String>("mime")!!)
                    result.success(null)
                }
                "saveMedia" -> {
                    val path = call.argument<String>("path")!!
                    val mime = call.argument<String>("mime")!!
                    worker.execute {
                        val saved = runCatching { MediaSaver.save(context, path, mime) }
                        main.post {
                            saved.fold(result::success) { result.error("save_failed", it.message, null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        } catch (e: ActivityNotFoundException) {
            result.error("no_app", "No app can open this", null)
        } catch (e: IllegalArgumentException) {
            result.error("bad_argument", e.message, null)
        }
    }

    private fun names(call: MethodCall): List<String> = call.argument<List<String>>("permissions")!!

    private fun packageUri(): Uri = Uri.fromParts("package", context.packageName, null)

    private fun granted(name: String): Boolean = if (name == ALL_FILES) {
        Environment.isExternalStorageManager()
    } else {
        context.checkSelfPermission(name) == PackageManager.PERMISSION_GRANTED
    }

    private fun request(names: List<String>, result: MethodChannel.Result) {
        val missing = names.filterNot(::granted)
        val activity = binding?.activity
        when {
            missing.isEmpty() -> result.success(true)
            activity == null || pending != null -> result.success(false)
            ALL_FILES in missing -> {
                // A settings page, not a dialog: the caller looks again when the app resumes.
                start(Intent(Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION, packageUri()))
                result.success(false)
            }
            else -> {
                pending = result
                asked = names
                activity.requestPermissions(missing.toTypedArray(), REQUEST_CODE)
            }
        }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray): Boolean {
        if (code != REQUEST_CODE) return false
        pending?.success(asked.all(::granted))
        pending = null
        return true
    }

    private fun shareFiles(paths: List<String>, mime: String) {
        val uris = ArrayList(paths.map { if (it.startsWith("content:")) Uri.parse(it) else SuiteFileProvider.uri(context, File(it)) })
        val send = if (uris.size == 1) {
            Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris.first())
        } else {
            Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
        }
        send.type = mime
        send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        start(Intent.createChooser(send, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
    }

    private fun start(intent: Intent) {
        val activity: Activity? = binding?.activity
        if (activity != null) {
            activity.startActivity(intent)
        } else {
            context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }

    override fun onAttachedToActivity(b: ActivityPluginBinding) {
        binding = b
        b.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivity() {
        binding?.removeRequestPermissionsResultListener(this)
        binding = null
        pending?.success(false)
        pending = null
    }

    override fun onReattachedToActivityForConfigChanges(b: ActivityPluginBinding) = onAttachedToActivity(b)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
}
