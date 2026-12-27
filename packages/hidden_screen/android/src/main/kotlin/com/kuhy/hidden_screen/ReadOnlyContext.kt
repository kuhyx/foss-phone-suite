package com.kuhy.hidden_screen

import android.content.ComponentName
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.SharedPreferences
import android.os.Bundle

/** Why an app on the hidden screen does not do what a tap asks for. */
class Refused : IllegalStateException("The hidden screen only looks.")

/** What an app and its plugins get for a context: kuhy's real settings, but no way to change them or to open a thing. */
internal class ReadOnlyContext(base: Context) : ContextWrapper(base) {
    override fun getApplicationContext(): Context = this

    override fun createDeviceProtectedStorageContext(): Context =
        ReadOnlyContext(super.createDeviceProtectedStorageContext())

    /** Read again each time: the app itself changes them in another process. */
    @Suppress("DEPRECATION")
    override fun getSharedPreferences(name: String, mode: Int): SharedPreferences =
        ReadOnlySettings(super.getSharedPreferences(name, mode or MODE_MULTI_PROCESS))

    override fun startActivity(intent: Intent): Unit = throw Refused()

    override fun startActivity(intent: Intent, options: Bundle?): Unit = throw Refused()

    override fun startService(service: Intent): ComponentName = throw Refused()

    override fun startForegroundService(service: Intent): ComponentName = throw Refused()

    override fun sendBroadcast(intent: Intent): Unit = throw Refused()

    private class ReadOnlySettings(real: SharedPreferences) : SharedPreferences by real {
        override fun edit(): SharedPreferences.Editor = throw Refused()
    }
}
