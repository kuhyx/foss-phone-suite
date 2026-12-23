package com.kuhy.camera

import android.hardware.display.DisplayManager
import android.media.MediaActionSound
import android.view.OrientationEventListener
import android.view.Surface
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.CameraState
import androidx.camera.core.DynamicRange
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.core.SurfaceOrientedMeteringPointFactory
import androidx.camera.core.UseCaseGroup
import androidx.camera.extensions.ExtensionsManager
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.video.Recorder
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.util.concurrent.Executors

/** CameraX, bound to the activity so it is released in the background. */
class CameraEngine(
    private val activity: MainActivity,
    textures: TextureRegistry,
    media: MediaFiles,
    private val send: (Map<String, Any?>) -> Unit,
) {
    val location = LocationSource(activity)
    private val sound = MediaActionSound()
    val photo = PhotoTaker(activity, media, location, sound)
    val video = VideoRecorder(activity, media, location, sound, send)

    private val main = ContextCompat.getMainExecutor(activity)
    private val analysis = Executors.newSingleThreadExecutor()
    private val texture = PreviewTexture(activity, textures, send)
    private var provider: ProcessCameraProvider? = null
    private var extensions: ExtensionsManager? = null
    private var camera: Camera? = null
    private var preview: Preview? = null

    private val orientation = object : OrientationEventListener(activity) {
        override fun onOrientationChanged(degrees: Int) {
            if (degrees == ORIENTATION_UNKNOWN) return
            val rotation = when (degrees) {
                in 45..134 -> Surface.ROTATION_270
                in 135..224 -> Surface.ROTATION_180
                in 225..314 -> Surface.ROTATION_90
                else -> Surface.ROTATION_0
            }
            photo.useCase?.targetRotation = rotation
            if (!video.active) video.useCase?.targetRotation = rotation
        }
    }

    private val displays = activity.getSystemService(DisplayManager::class.java)
    private val displayListener = object : DisplayManager.DisplayListener {
        override fun onDisplayAdded(id: Int) = Unit
        override fun onDisplayRemoved(id: Int) = Unit
        override fun onDisplayChanged(id: Int) {
            preview?.targetRotation = activity.displayRotation()
        }
    }

    init {
        displays.registerDisplayListener(displayListener, null)
        orientation.enable()
    }

    fun onStart() {
        orientation.enable()
        location.start()
    }

    fun onStop() {
        orientation.disable()
        location.stop()
    }

    fun release() {
        onStop()
        displays.unregisterDisplayListener(displayListener)
        video.stop()
        provider?.unbindAll()
        texture.release()
        analysis.shutdown()
        sound.release()
    }

    fun bind(call: MethodCall, result: MethodChannel.Result) {
        val future = ProcessCameraProvider.getInstance(activity)
        future.addListener({
            val ready = runCatching { future.get() }.getOrNull()
                ?: return@addListener result.error("noCamera", "No camera", null)
            provider = ready
            val manager = ExtensionsManager.getInstanceAsync(activity, ready)
            manager.addListener({
                extensions = runCatching { manager.get() }.getOrNull()
                runCatching { bindNow(ready, call, result) }.onFailure {
                    result.error("camera", it.message, null)
                }
            }, main)
        }, main)
    }

    private fun bindNow(
        provider: ProcessCameraProvider,
        call: MethodCall,
        result: MethodChannel.Result,
    ) {
        val hasBack = provider.hasCamera(CameraSelector.DEFAULT_BACK_CAMERA)
        val hasFront = provider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA)
        if (!hasBack && !hasFront) return result.error("noCamera", "No camera", null)
        val front = if (call.argument<String>("facing") == "front") hasFront else !hasBack
        var selector =
            if (front) CameraSelector.DEFAULT_FRONT_CAMERA else CameraSelector.DEFAULT_BACK_CAMERA
        val filming = call.argument<String>("mode") == "video"

        val available = if (filming) emptyMap() else effectsFor(extensions, selector)
        val info = provider.getCameraInfo(selector)
        available[call.argument<String>("effect")]?.let {
            selector = extensions!!.getExtensionEnabledCameraSelector(selector, it)
        }

        val aspect = if (filming) "sixteenNine" else call.argument<String>("aspect")!!
        val rotation = activity.displayRotation()

        provider.unbindAll()
        val view = previewUseCase(aspect, rotation)
        texture.attach(view, front)
        preview = view
        val group = UseCaseGroup.Builder()
            .setViewPort(viewPort(aspect, rotation))
            .addUseCase(view)

        photo.useCase = null
        video.useCase = null
        if (filming) {
            video.useCase = videoUseCase(
                info,
                call.argument<String>("quality")!!,
                call.argument<Int>("fps")!!,
            ).also { group.addUseCase(it) }
        } else {
            photo.useCase = photoUseCase(aspect, call.argument<String>("flash")!!)
                .also { group.addUseCase(it) }
            if (call.argument<Boolean>("scanQr") == true) {
                val scan = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .build()
                scan.setAnalyzer(analysis, QrAnalyzer { send(mapOf("type" to "qr", "text" to it)) })
                group.addUseCase(scan)
            }
        }

        val bound = provider.bindToLifecycle(activity, selector, group.build())
        camera = bound
        bound.cameraInfo.cameraState.removeObservers(activity)
        bound.cameraInfo.cameraState.observe(activity, ::report)

        val zoom = bound.cameraInfo.zoomState.value
        val exposure = bound.cameraInfo.exposureState
        val supported = Recorder.getVideoCapabilities(info).getSupportedQualities(DynamicRange.SDR)
        result.success(
            mapOf(
                "textureId" to texture.id,
                "minZoom" to (zoom?.minZoomRatio ?: 1f).toDouble(),
                "maxZoom" to (zoom?.maxZoomRatio ?: 1f).toDouble(),
                "hasFlash" to bound.cameraInfo.hasFlashUnit(),
                "minExposure" to
                    if (exposure.isExposureCompensationSupported) {
                        exposure.exposureCompensationRange.lower
                    } else {
                        0
                    },
                "maxExposure" to
                    if (exposure.isExposureCompensationSupported) {
                        exposure.exposureCompensationRange.upper
                    } else {
                        0
                    },
                "exposureStep" to exposure.exposureCompensationStep.toDouble(),
                "canSwitch" to (hasBack && hasFront),
                "qualities" to qualities.filterValues { it in supported }.keys.toList(),
                "frameRates" to frameRates(info),
                "effects" to available.keys.toList(),
            ),
        )
    }

    private fun report(state: CameraState) {
        val problem = when (state.error?.code) {
            null -> null
            CameraState.ERROR_CAMERA_IN_USE, CameraState.ERROR_MAX_CAMERAS_IN_USE -> "inUse"
            CameraState.ERROR_CAMERA_DISABLED, CameraState.ERROR_DO_NOT_DISTURB_MODE_ENABLED ->
                "disabled"
            else -> "failed"
        }
        if (problem != null || state.type == CameraState.Type.OPEN) {
            send(mapOf("type" to "cameraState", "problem" to problem))
        }
    }
    fun setZoom(ratio: Double) {
        camera?.cameraControl?.setZoomRatio(ratio.toFloat())
    }

    fun setExposure(index: Int) {
        camera?.cameraControl?.setExposureCompensationIndex(index)
    }

    fun focus(x: Double, y: Double) {
        val point = SurfaceOrientedMeteringPointFactory(1f, 1f, preview ?: return)
            .createPoint(x.toFloat(), y.toFloat())
        camera?.cameraControl?.startFocusAndMetering(FocusMeteringAction.Builder(point).build())
    }

    fun setTorch(on: Boolean) {
        camera?.cameraControl?.enableTorch(on)
    }

    fun setFlash(mode: String) {
        photo.useCase?.flashMode = flashMode(mode)
    }
}
