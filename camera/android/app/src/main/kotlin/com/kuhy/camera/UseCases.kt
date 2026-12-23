package com.kuhy.camera

import android.util.Range
import android.util.Rational
import android.view.Surface
import androidx.camera.core.CameraInfo
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageCapture
import androidx.camera.core.Preview
import androidx.camera.core.ViewPort
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.extensions.ExtensionMode
import androidx.camera.extensions.ExtensionsManager
import androidx.camera.video.FallbackStrategy
import androidx.camera.video.Quality
import androidx.camera.video.QualitySelector
import androidx.camera.video.Recorder
import androidx.camera.video.VideoCapture

val qualities = mapOf(
    "uhd" to Quality.UHD,
    "fhd" to Quality.FHD,
    "hd" to Quality.HD,
    "sd" to Quality.SD,
)

private val effects = mapOf("night" to ExtensionMode.NIGHT, "hdr" to ExtensionMode.HDR)

fun MainActivity.displayRotation() = display?.rotation ?: Surface.ROTATION_0

/** The extensions this phone offers for [selector]. */
fun effectsFor(manager: ExtensionsManager?, selector: CameraSelector) =
    effects.filterValues { manager?.isExtensionAvailable(selector, it) == true }

fun frameRates(info: CameraInfo): List<Int> =
    listOf(30, 60).filter { it == 30 || info.supportedFrameRateRanges.contains(Range(it, it)) }

/** A square is cut out of the 4:3 sensor picture. */
private fun shape(aspect: String) = ResolutionSelector.Builder().setAspectRatioStrategy(
    if (aspect == "sixteenNine") {
        AspectRatioStrategy.RATIO_16_9_FALLBACK_AUTO_STRATEGY
    } else {
        AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY
    },
)

fun viewPort(aspect: String, rotation: Int): ViewPort {
    val (long, short) = when (aspect) {
        "sixteenNine" -> 16 to 9
        "square" -> 1 to 1
        else -> 4 to 3
    }
    val upright = rotation == Surface.ROTATION_0 || rotation == Surface.ROTATION_180
    val ratio = if (upright) Rational(short, long) else Rational(long, short)
    return ViewPort.Builder(ratio, rotation).build()
}

fun previewUseCase(aspect: String, rotation: Int): Preview = Preview.Builder()
    .setResolutionSelector(shape(aspect).build())
    .setTargetRotation(rotation)
    .build()

fun photoUseCase(aspect: String, flash: String): ImageCapture = ImageCapture.Builder()
    .setCaptureMode(ImageCapture.CAPTURE_MODE_MINIMIZE_LATENCY)
    .setResolutionSelector(
        shape(aspect).setResolutionStrategy(ResolutionStrategy.HIGHEST_AVAILABLE_STRATEGY).build(),
    )
    .setFlashMode(flashMode(flash))
    .build()

fun videoUseCase(info: CameraInfo, qualityName: String, fps: Int): VideoCapture<Recorder> {
    val quality = qualities.getValue(qualityName)
    val recorder = Recorder.Builder()
        .setQualitySelector(
            QualitySelector.from(quality, FallbackStrategy.higherQualityOrLowerThan(quality)),
        )
        .build()
    val builder = VideoCapture.Builder(recorder)
    if (info.supportedFrameRateRanges.contains(Range(fps, fps))) {
        builder.setTargetFrameRate(Range(fps, fps))
    }
    return builder.build()
}

fun flashMode(name: String) = when (name) {
        "on" -> ImageCapture.FLASH_MODE_ON
        "off" -> ImageCapture.FLASH_MODE_OFF
        else -> ImageCapture.FLASH_MODE_AUTO
    }
