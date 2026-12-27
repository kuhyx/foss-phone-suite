package com.kuhy.clock

import android.app.Activity
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/** All that a screen shows, as Dart reads it. */
internal fun stateOf(store: ClockStore): String = JSONObject()
    .put("alarms", store.alarms.toJsonArray { it.toJson() })
    .put("timers", store.timers.toJsonArray { it.toJson() })
    .put("ringing", JSONArray(RingService.ringing.map { it.toJson() }))
    .toString()

internal fun canCoverLockScreen(context: Context) = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
    context.getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

/** Joins a Flutter screen to the alarms and timers: it gets all of them after every change. */
class ClockChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val store = ClockStore(activity)
    private val methods = MethodChannel(messenger, "kuhy_clock/clock")
    private val events = EventChannel(messenger, "kuhy_clock/events")
    private var listener: (() -> Unit)? = null
    private var picking: MethodChannel.Result? = null

    init {
        methods.setMethodCallHandler(::handle)
        events.setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    onCancel(null)
                    listener = { sink.success(stateOf(store)) }.also {
                        ClockStore.listeners += it
                        it()
                    }
                }

                override fun onCancel(arguments: Any?) {
                    listener?.let { ClockStore.listeners -= it }
                    listener = null
                }
            },
        )
    }

    fun close() {
        listener?.let { ClockStore.listeners -= it }
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
    }

    /** Tells the open app to show the page called [name]. */
    fun show(name: String) = methods.invokeMethod("show", name)

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        fun id() = call.argument<Int>("id")!!
        val answer: Any? = when (call.method) {
            "saveAlarm" -> store.save(alarmOf(JSONObject(call.argument<String>("alarm")!!))).nextAt
            "deleteAlarm" -> store.deleteAlarm(id())
            "switchAlarm" -> store.switchAlarm(id(), call.argument<Boolean>("on")!!)
            "skipAlarm" -> store.skipAlarm(id())
            "startTimer" -> store.startTimer(call.argument<Number>("lengthMs")!!.toLong(), call.argument<String>("label")!!)
            "pauseTimer" -> store.changeTimer(id()) { paused(it) }
            "resumeTimer" -> store.changeTimer(id()) { started(it) }
            "extendTimer" -> store.changeTimer(id()) { extended(it) }
            "resetTimer" -> store.changeTimer(id()) { reset() }
            "deleteTimer" -> store.deleteTimer(id())
            "later" -> activity.startService(RingService.intent(activity, RingService.LATER))
            "stop" -> activity.startService(RingService.intent(activity, RingService.STOP))
            "canCoverLockScreen" -> canCoverLockScreen(activity)
            "coverLockScreenSettings" -> activity.startActivity(
                Intent(
                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                    Uri.fromParts("package", activity.packageName, null),
                ),
            )
            "pickSound" -> return pickSound(call.argument<String>("sound"), result)
            else -> return result.notImplemented()
        }
        result.success(answer.takeUnless { it is Unit || it is ComponentName })
    }

    private fun pickSound(current: String?, result: MethodChannel.Result) {
        val chosen = when (current) {
            null -> Settings.System.DEFAULT_ALARM_ALERT_URI
            Alarm.SILENT -> null
            else -> Uri.parse(current)
        }
        picking = result
        activity.startActivityForResult(
            Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALARM)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_DEFAULT_URI, Settings.System.DEFAULT_ALARM_ALERT_URI)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_EXISTING_URI, chosen),
            PICK_SOUND,
        )
    }

    /** Answers a waiting pickSound with {sound, name}, or null when nothing was chosen. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_SOUND) return
        val result = picking ?: return
        picking = null
        if (resultCode != Activity.RESULT_OK || data == null) return result.success(null)
        // The typed variant only exists from Android 13 on.
        @Suppress("DEPRECATION")
        val uri = data.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
        result.success(
            when (uri) {
                null -> mapOf("sound" to Alarm.SILENT, "name" to "")
                Settings.System.DEFAULT_ALARM_ALERT_URI -> mapOf("sound" to null, "name" to "")
                else -> mapOf(
                    "sound" to uri.toString(),
                    "name" to RingtoneManager.getRingtone(activity, uri)?.getTitle(activity),
                )
            },
        )
    }

    private companion object {
        const val PICK_SOUND = 71
    }
}
