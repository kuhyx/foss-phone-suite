package com.kuhy.phone

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager

/** Hands the answers to permission and activity requests back to who asked. */
class ActivityResults(private val activity: Activity) {
    private var next = 100
    private val activities = mutableMapOf<Int, (Boolean, Intent?) -> Unit>()
    private val permissions = mutableMapOf<Int, (Boolean) -> Unit>()
    private val asked = mutableMapOf<Int, List<String>>()

    fun hasPermissions(names: List<String>) = names.all {
        activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    fun requestPermissions(names: List<String>, done: (Boolean) -> Unit) {
        if (hasPermissions(names)) return done(true)
        val code = next++
        permissions[code] = done
        asked[code] = names
        activity.requestPermissions(names.toTypedArray(), code)
    }

    fun onPermissions(code: Int) {
        val names = asked.remove(code) ?: return
        permissions.remove(code)?.invoke(hasPermissions(names))
    }

    fun start(intent: Intent, done: (Boolean, Intent?) -> Unit) {
        val code = next++
        activity.startActivityForResult(intent, code)
        activities[code] = done
    }

    fun onActivityResult(code: Int, resultCode: Int, data: Intent?) {
        activities.remove(code)?.invoke(resultCode == Activity.RESULT_OK, data)
    }
}
