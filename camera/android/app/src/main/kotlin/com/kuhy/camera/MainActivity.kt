package com.kuhy.camera

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Environment
import android.os.StatFs
import android.provider.MediaStore
import android.provider.Settings
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

private const val PERMISSION_REQUEST = 1
private const val DELETE_REQUEST = 2

/** A thin pass-through: every decision is made in Dart. */
open class MainActivity : FlutterFragmentActivity() {
    protected open val secure = false

    private lateinit var channel: MethodChannel
    private lateinit var camera: CameraEngine
    private lateinit var media: MediaFiles
    private val background = Executors.newSingleThreadExecutor()
    private var permissionResult: MethodChannel.Result? = null
    private var deleteResult: MethodChannel.Result? = null
    private var shutterKeys = true

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (secure) setShowWhenLocked(true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "suite_camera")
        media = MediaFiles(this)
        camera = CameraEngine(this, flutterEngine.renderer, media) { event ->
            runOnUiThread { channel.invokeMethod("event", event) }
        }
        channel.setMethodCallHandler(::handle)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        camera.release()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStart() {
        super.onStart()
        if (::camera.isInitialized) camera.onStart()
    }

    override fun onStop() {
        if (::camera.isInitialized) camera.onStop()
        super.onStop()
    }

    private fun launchKind(intent: Intent): String = if (secure) {
        "secure"
    } else {
        when (intent.action) {
            MediaStore.ACTION_IMAGE_CAPTURE -> "imageCapture"
            MediaStore.ACTION_VIDEO_CAPTURE -> "videoCapture"
            MediaStore.INTENT_ACTION_VIDEO_CAMERA -> "video"
            else -> "normal"
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        channel.invokeMethod("event", mapOf("type" to "relaunched", "kind" to launchKind(intent)))
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        fun text(name: String) = call.argument<String>(name)!!
        fun flag(name: String) = call.argument<Boolean>(name)!!
        val preferences = getSharedPreferences("camera", MODE_PRIVATE)
        when (call.method) {
            "launchKind" -> result.success(launchKind(intent))
            "granted" -> result.success(granted(text("permission")))
            "request" -> request(text("permission"), result)
            "openAppSettings" -> {
                val uri = Uri.fromParts("package", packageName, null)
                startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, uri))
                result.success(null)
            }
            "loadSettings" -> result.success(preferences.getString("settings", null))
            "saveSettings" -> {
                preferences.edit().putString("settings", text("json")).apply()
                result.success(null)
            }
            "bind" -> camera.bind(call, result)
            "setZoom" -> done(result) { camera.setZoom(call.argument<Double>("ratio")!!) }
            "setExposure" -> done(result) { camera.setExposure(call.argument<Int>("index")!!) }
            "focus" -> done(result) {
                camera.focus(call.argument<Double>("x")!!, call.argument<Double>("y")!!)
            }
            "setTorch" -> done(result) { camera.setTorch(flag("on")) }
            "setFlash" -> done(result) { camera.setFlash(text("mode")) }
            "setShutterKeys" -> {
                shutterKeys = flag("enabled")
                result.success(null)
            }
            "setLocation" -> {
                camera.location.enabled = flag("enabled")
                result.success(null)
            }
            "freeBytes" ->
                result.success(StatFs(Environment.getExternalStorageDirectory().path).availableBytes)
            "takePhoto" -> camera.photo.take(text("name"), flag("review"), result)
            "startRecording" ->
                camera.video.start(text("name"), flag("review"), flag("audio"), result)
            "pauseRecording" -> done(result) { camera.video.pause() }
            "resumeRecording" -> done(result) { camera.video.resume() }
            "stopRecording" -> done(result) { camera.video.stop() }
            "listMedia" -> inBackground(result) { media.list() }
            "loadImage" -> inBackground(result) { media.image(text("uri"), call.argument<Int>("maxSide")!!) }
            "details" -> inBackground(result) { media.details(text("uri")) }
            "share" -> {
                media.share(text("uri"), flag("video"))
                result.success(null)
            }
            "delete" -> {
                deleteResult = result
                val request = MediaStore.createDeleteRequest(contentResolver, listOf(Uri.parse(text("uri"))))
                startIntentSenderForResult(request.intentSender, DELETE_REQUEST, null, 0, 0, 0)
            }
            "openLink" -> result.success(openLink(text("link")))
            "finishCapture" -> {
                media.finishCapture(call.argument<String>("uri"), call.argument<Boolean>("video") == true)
                result.success(null)
            }
            "discard" -> inBackground(result) { media.discard(text("uri")) }
            else -> result.notImplemented()
        }
    }

    private inline fun done(result: MethodChannel.Result, work: () -> Unit) {
        work()
        result.success(null)
    }

    private fun inBackground(result: MethodChannel.Result, work: () -> Any?) {
        background.execute {
            val answer = runCatching(work)
            runOnUiThread {
                answer.fold(
                    { result.success(if (it == Unit) null else it) },
                    { result.error("media", it.message, null) },
                )
            }
        }
    }

    private fun openLink(link: String): Boolean = try {
        // In a task of its own: otherwise the camera's icon brings up the browser.
        startActivity(
            Intent(Intent.ACTION_VIEW, Uri.parse(link).normalizeScheme())
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    private fun permissions(name: String): Array<String> = when (name) {
        "camera" -> arrayOf(Manifest.permission.CAMERA)
        "microphone" -> arrayOf(Manifest.permission.RECORD_AUDIO)
        else -> arrayOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        )
    }

    private fun granted(name: String) = permissions(name).any {
        checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    private fun request(name: String, result: MethodChannel.Result) {
        if (granted(name)) return result.success(true)
        if (permissionResult != null) return result.success(false)
        permissionResult = result
        pendingPermission = name
        requestPermissions(permissions(name), PERMISSION_REQUEST)
    }

    private var pendingPermission = ""

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, names, results)
        if (code != PERMISSION_REQUEST) return
        permissionResult?.success(granted(pendingPermission))
        permissionResult = null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != DELETE_REQUEST) return
        deleteResult?.success(resultCode == Activity.RESULT_OK)
        deleteResult = null
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        if (!shutterKeys || !isShutterKey(keyCode)) return super.onKeyDown(keyCode, event)
        if (event.repeatCount == 0) channel.invokeMethod("event", mapOf("type" to "shutterKey"))
        return true
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean =
        (shutterKeys && isShutterKey(keyCode)) || super.onKeyUp(keyCode, event)

    private fun isShutterKey(code: Int) = code == KeyEvent.KEYCODE_VOLUME_UP ||
        code == KeyEvent.KEYCODE_VOLUME_DOWN || code == KeyEvent.KEYCODE_CAMERA
}
