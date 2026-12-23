package com.kuhy.phone.sms

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Parcelable

/** Turns the intents that concern messages into what Dart opens. */
object Launches {
    private val schemes = setOf("sms", "smsto", "mms", "mmsto")

    fun describe(intent: Intent, own: String): Map<String, Any?>? {
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString().orEmpty()
        return when (intent.action) {
            Notifier.ACTION_OPEN -> launch(threadId = intent.getLongExtra(Notifier.EXTRA_THREAD, -1))
            Intent.ACTION_SENDTO, Intent.ACTION_VIEW ->
                if (intent.data?.scheme?.lowercase() !in schemes) null
                else launch(link = intent.dataString.orEmpty(), text = intent.getStringExtra("sms_body") ?: text)
            Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE -> launch(text = text, files = files(intent, own))
            else -> null
        }
    }

    private fun launch(link: String = "", text: String = "", files: List<String> = emptyList(), threadId: Long? = null) =
        mapOf("link" to link, "text" to text, "files" to files, "threadId" to threadId)

    @Suppress("DEPRECATION") // The typed getters start with Android 13.
    private fun files(intent: Intent, own: String): List<String> = when {
        intent.action == Intent.ACTION_SEND_MULTIPLE ->
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)
            }
        else -> listOfNotNull(intent.getParcelableExtra<Parcelable>(Intent.EXTRA_STREAM) as? Uri)
    }.orEmpty()
        // Another app must not make this one send its own private files. Android also takes "0@authority".
        .filter { it.scheme == "content" && !it.authority.orEmpty().substringAfterLast('@').startsWith(own) }
        .map(Uri::toString)
}
