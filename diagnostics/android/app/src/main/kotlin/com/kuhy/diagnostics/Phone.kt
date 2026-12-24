package com.kuhy.diagnostics

import android.bluetooth.BluetoothManager
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.location.LocationManager
import android.net.wifi.WifiManager
import android.nfc.NfcAdapter
import android.os.BatteryManager
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.telephony.TelephonyManager

/** The phone has no such part. */
class Absent : Exception()

/** What Android says about the parts that answer at once. */
class Phone(private val context: Context) {
    private val features get() = context.packageManager

    fun info() = mapOf(
        "name" to "${Build.MANUFACTURER} ${Build.MODEL}",
        "android" to Build.VERSION.RELEASE,
        "patch" to Build.VERSION.SECURITY_PATCH,
        "cache" to context.cacheDir.path,
        // The one folder that adb can read as well.
        "records" to context.getExternalFilesDir("records")?.path,
        "app" to context.packageManager.getPackageInfo(context.packageName, 0).versionName,
    )

    fun battery(): Map<String, Any?> {
        val now = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))!!
        val charge = context.getSystemService(BatteryManager::class.java)
            .getIntProperty(BatteryManager.BATTERY_PROPERTY_CHARGE_COUNTER)
        return mapOf(
            "level" to now.getIntExtra(BatteryManager.EXTRA_LEVEL, 0) * 100 /
                now.getIntExtra(BatteryManager.EXTRA_SCALE, 100),
            "health" to when (now.getIntExtra(BatteryManager.EXTRA_HEALTH, 0)) {
                BatteryManager.BATTERY_HEALTH_GOOD -> "good"
                BatteryManager.BATTERY_HEALTH_COLD -> "cold"
                BatteryManager.BATTERY_HEALTH_DEAD -> "dead"
                BatteryManager.BATTERY_HEALTH_OVERHEAT -> "overheated"
                BatteryManager.BATTERY_HEALTH_OVER_VOLTAGE -> "voltage too high"
                BatteryManager.BATTERY_HEALTH_UNSPECIFIED_FAILURE -> "failure"
                else -> "unknown"
            },
            "temperature" to now.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0,
            "plugged" to (now.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0),
            "charge" to (charge / 1000.0).takeIf { charge > 0 },
            "capacity" to designCapacity(),
            // The extra came with Android 14; before that it is missing.
            "cycles" to now.getIntExtra("android.os.extra.CYCLE_COUNT", 0).takeIf { it > 0 },
        )
    }

    /** Android knows what the battery was built to hold, but has no public way to ask. */
    private fun designCapacity(): Double? = runCatching {
        val profile = Class.forName("com.android.internal.os.PowerProfile")
        val value = profile.getMethod("getBatteryCapacity")
            .invoke(profile.getConstructor(Context::class.java).newInstance(context)) as Double
        value.takeIf { it > 0 }
    }.getOrNull()

    fun radio(name: String): String {
        val (feature, on) = when (name) {
            "wifi" -> PackageManager.FEATURE_WIFI to {
                context.applicationContext.getSystemService(WifiManager::class.java).isWifiEnabled
            }
            "bluetooth" -> PackageManager.FEATURE_BLUETOOTH to {
                context.getSystemService(BluetoothManager::class.java).adapter.isEnabled
            }
            "nfc" -> PackageManager.FEATURE_NFC to { NfcAdapter.getDefaultAdapter(context)?.isEnabled == true }
            "gps" -> PackageManager.FEATURE_LOCATION_GPS to {
                context.getSystemService(LocationManager::class.java)
                    .isProviderEnabled(LocationManager.GPS_PROVIDER)
            }
            else -> PackageManager.FEATURE_TELEPHONY to {
                context.getSystemService(TelephonyManager::class.java).simState == TelephonyManager.SIM_STATE_READY
            }
        }
        return if (!features.hasSystemFeature(feature)) "absent" else if (on()) "on" else "off"
    }

    /** Off in the settings, Android drops every vibration, alarms too, and tells the app nothing. */
    fun vibrationOn(): Boolean =
        runCatching { Settings.System.getInt(context.contentResolver, "vibrate_on", 1) }.getOrDefault(1) != 0

    fun vibrate(ms: Long) {
        val vibrator: Vibrator = context.getSystemService(VibratorManager::class.java).defaultVibrator
        if (!vibrator.hasVibrator()) throw Absent()
        // An alarm shakes even when vibration is off for calls and touches.
        vibrator.vibrate(
            VibrationEffect.createOneShot(ms, 255),
            VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM),
        )
    }

    fun torch(on: Boolean) {
        val cameras = context.getSystemService(CameraManager::class.java)
        val withFlash = cameras.cameraIdList.firstOrNull {
            cameras.getCameraCharacteristics(it).get(CameraCharacteristics.FLASH_INFO_AVAILABLE) == true
        } ?: throw Absent()
        cameras.setTorchMode(withFlash, on)
    }
}
