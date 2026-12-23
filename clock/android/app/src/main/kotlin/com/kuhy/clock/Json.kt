package com.kuhy.clock

import org.json.JSONArray
import org.json.JSONObject

// One shape for the disk, the ringing service and the Flutter side.

fun Alarm.toJson(): JSONObject = JSONObject()
    .put("id", id)
    .put("hour", hour)
    .put("minute", minute)
    .put("days", days)
    .put("enabled", enabled)
    .put("label", label)
    .put("sound", sound)
    .put("soundName", soundName)
    .put("vibrate", vibrate)
    .put("snoozeMinutes", snoozeMinutes)
    .put("snoozedUntil", snoozedUntil)
    .put("skipUntil", skipUntil)
    .put("nextAt", nextAt)

fun alarmOf(json: JSONObject) = Alarm(
    id = json.getInt("id"),
    hour = json.getInt("hour"),
    minute = json.getInt("minute"),
    days = json.getInt("days"),
    enabled = json.getBoolean("enabled"),
    label = json.getString("label"),
    sound = json.text("sound"),
    soundName = json.getString("soundName"),
    vibrate = json.getBoolean("vibrate"),
    snoozeMinutes = json.getInt("snoozeMinutes"),
    snoozedUntil = json.optLong("snoozedUntil"),
    skipUntil = json.optLong("skipUntil"),
    nextAt = json.optLong("nextAt"),
)

fun Countdown.toJson(): JSONObject = JSONObject()
    .put("id", id)
    .put("lengthMs", lengthMs)
    .put("label", label)
    .put("leftMs", leftMs)
    .put("endsAt", endsAt)

fun countdownOf(json: JSONObject) = Countdown(
    id = json.getInt("id"),
    lengthMs = json.getLong("lengthMs"),
    label = json.getString("label"),
    leftMs = json.getLong("leftMs"),
    endsAt = json.getLong("endsAt"),
)

/** Something ringing right now: an alarm, or a timer when [snoozeMinutes] is 0. */
data class Ring(
    val id: Int,
    val label: String,
    val at: Long,
    val snoozeMinutes: Int = 0,
    val sound: String? = null,
    val vibrate: Boolean = true,
) {
    val isTimer get() = snoozeMinutes == 0
}

fun Ring.toJson(): JSONObject = JSONObject()
    .put("id", id)
    .put("label", label)
    .put("at", at)
    .put("snoozeMinutes", snoozeMinutes)
    .put("sound", sound)
    .put("vibrate", vibrate)

fun ringOf(json: JSONObject) = Ring(
    id = json.getInt("id"),
    label = json.getString("label"),
    at = json.getLong("at"),
    snoozeMinutes = json.getInt("snoozeMinutes"),
    sound = json.text("sound"),
    vibrate = json.getBoolean("vibrate"),
)

/** optString turns a JSON null into the word "null". */
private fun JSONObject.text(name: String): String? = if (isNull(name)) null else getString(name)

fun <T> List<T>.toJsonArray(write: (T) -> JSONObject): JSONArray = JSONArray(map(write))

fun <T> listOfJson(text: String?, read: (JSONObject) -> T): List<T> {
    val array = JSONArray(text ?: "[]")
    return List(array.length()) { read(array.getJSONObject(it)) }
}
