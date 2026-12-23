package com.kuhy.camera

import android.annotation.SuppressLint
import android.content.Context
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager

/** The latest position, kept only while the user wants photos tagged. */
class LocationSource(context: Context) {
    private val manager = context.getSystemService(LocationManager::class.java)
    private val listener = LocationListener { latest = it }
    private var latest: Location? = null
    private var listening = false

    var enabled = false
        set(value) {
            field = value
            if (value) start() else stop()
            if (!value) latest = null
        }

    val current: Location? get() = if (enabled) latest else null

    @SuppressLint("MissingPermission")
    fun start() {
        if (!enabled || listening) return
        listening = true
        for (provider in manager.getProviders(true)) {
            runCatching {
                manager.getLastKnownLocation(provider)?.let { last ->
                    if (last.time > (latest?.time ?: 0)) latest = last
                }
                manager.requestLocationUpdates(provider, 5000L, 5f, listener)
            }
        }
    }

    fun stop() {
        listening = false
        manager.removeUpdates(listener)
    }
}
