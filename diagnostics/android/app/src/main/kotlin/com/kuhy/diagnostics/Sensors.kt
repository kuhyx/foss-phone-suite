package com.kuhy.diagnostics

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper

/** 200 readings a second: the most Android gives without a permission of its own. */
private const val PERIOD_US = 5_000

class Sensors(context: Context) {
    private val manager = context.getSystemService(SensorManager::class.java)
    private val main = Handler(Looper.getMainLooper())

    private val types = mapOf(
        "accelerometer" to Sensor.TYPE_ACCELEROMETER,
        "gyroscope" to Sensor.TYPE_GYROSCOPE,
        "compass" to Sensor.TYPE_MAGNETIC_FIELD,
        "barometer" to Sensor.TYPE_PRESSURE,
        "light" to Sensor.TYPE_LIGHT,
        "proximity" to Sensor.TYPE_PROXIMITY,
    )

    /** Every reading within [ms] milliseconds, or null when the phone has no such sensor. */
    fun samples(name: String, ms: Long, done: (List<List<Double>>?) -> Unit) {
        val sensor = manager.getDefaultSensor(types.getValue(name)) ?: return done(null)
        // Android fills up to three numbers even where only the first means something.
        val size = if (sensor.type in setOf(Sensor.TYPE_PRESSURE, Sensor.TYPE_LIGHT, Sensor.TYPE_PROXIMITY)) 1 else 3
        val readings = mutableListOf<List<Double>>()
        val listener = object : SensorEventListener {
            override fun onSensorChanged(event: SensorEvent) {
                readings += event.values.take(size).map { it.toDouble() }
            }

            override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) = Unit
        }
        manager.registerListener(listener, sensor, PERIOD_US, main)
        main.postDelayed({
            manager.unregisterListener(listener)
            done(readings)
        }, ms)
    }
}
