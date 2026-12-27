package com.kuhy.diagnostics

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.graphics.Rect
import android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    // Playing and recording run at the same time.
    private val workers = Executors.newCachedThreadPool()
    private lateinit var phone: Phone
    private lateinit var sensors: Sensors
    private lateinit var sound: Sound
    private lateinit var camera: TestCamera
    private var screenOff: BroadcastReceiver? = null
    private var asking: CancellationSignal? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        phone = Phone(this)
        sensors = Sensors(this)
        sound = Sound(this)
        camera = TestCamera(this, flutterEngine.renderer)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "kuhy_diagnostics/device").setMethodCallHandler { call, result ->
            answering(result) { handle(call, result) }
        }
        EventChannel(messenger, "kuhy_diagnostics/screen").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    val receiver = object : BroadcastReceiver() {
                        override fun onReceive(context: Context, intent: Intent) = events.success(null)
                    }
                    registerReceiver(receiver, IntentFilter(Intent.ACTION_SCREEN_OFF))
                    screenOff = receiver
                }

                override fun onCancel(arguments: Any?) = forgetScreen()
            },
        )
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        forgetScreen()
        asking?.cancel()
        camera.close()
        workers.shutdown()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    // While fingers are used Android focuses nothing, and an unfocused Flutter
    // view never hears the volume buttons: they change the volume instead.
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) findViewById<View>(FLUTTER_VIEW_ID)?.requestFocus()
    }

    private fun forgetScreen() {
        screenOff?.let(::unregisterReceiver)
        screenOff = null
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // The one folder that adb can read as well.
            "info" -> result.success(phone.info() + ("records" to getExternalFilesDir("records")?.path))
            "battery" -> result.success(phone.battery())
            "radio" -> result.success(phone.radio(call.argument<String>("name")!!))
            "samples" -> sensors.samples(
                call.argument<String>("sensor")!!,
                call.argument<Int>("ms")!!.toLong(),
                result::success,
            )
            "vibrationOn" -> result.success(phone.vibrationOn())
            "vibrate" -> result.success(phone.vibrate(call.argument<Int>("ms")!!.toLong()).let { null })
            "play" -> aside(result) {
                sound.play(call.argument<ByteArray>("sound")!!, call.argument<Boolean>("earpiece")!!)
                null
            }
            "record" -> aside(result) { sound.record(call.argument<Int>("ms")!!) }
            "volume" -> result.success(sound.volume)
            "setVolume" -> {
                sound.volume = call.argument<Double>("volume")!!
                result.success(null)
            }
            "torch" -> aside(result) {
                phone.torch(call.argument<Boolean>("on")!!)
                null
            }
            "fingerprint" -> askFinger(result)
            "ownEdges" -> {
                val view = window.decorView
                view.systemGestureExclusionRects =
                    if (call.argument<Boolean>("on")!!) listOf(Rect(0, 0, view.width, view.height)) else emptyList()
                result.success(null)
            }
            "openCamera" -> camera.open(call.argument<Boolean>("front")!!, result)
            "takePhoto" -> camera.take(result)
            "closeCamera" -> {
                camera.close()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Runs slow [work] off the main thread and answers with what it returns. */
    private fun aside(result: MethodChannel.Result, work: () -> Any?) = workers.execute {
        val answer = runCatching(work)
        runOnUiThread { answering(result) { result.success(answer.getOrThrow()) } }
    }

    /** Whatever a broken part throws is a finding, not a crash. */
    private fun answering(result: MethodChannel.Result, work: () -> Unit) {
        try {
            work()
        } catch (_: Absent) {
            result.error("absent", null, null)
        } catch (@Suppress("TooGenericExceptionCaught") e: Exception) {
            result.error("failed", e.message ?: e.javaClass.simpleName, null)
        }
    }

    private fun askFinger(result: MethodChannel.Result) {
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_FINGERPRINT)) throw Absent()
        asking?.cancel()
        val signal = CancellationSignal().also { asking = it }
        BiometricPrompt.Builder(this)
            .setTitle("Touch the fingerprint sensor")
            .setAllowedAuthenticators(BIOMETRIC_STRONG)
            .setConfirmationRequired(false)
            .setNegativeButton("Cancel", mainExecutor) { _, _ -> result.success(false) }
            .build()
            .authenticate(
                signal,
                mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(found: BiometricPrompt.AuthenticationResult) =
                        result.success(true)

                    override fun onAuthenticationError(code: Int, message: CharSequence) = when (code) {
                        BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS ->
                            result.error("empty", "No finger is saved in the settings", null)
                        BiometricPrompt.BIOMETRIC_ERROR_HW_NOT_PRESENT -> result.error("absent", null, null)
                        BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED, BiometricPrompt.BIOMETRIC_ERROR_CANCELED ->
                            result.success(false)
                        else -> result.error("failed", message.toString(), null)
                    }
                },
            )
    }
}
