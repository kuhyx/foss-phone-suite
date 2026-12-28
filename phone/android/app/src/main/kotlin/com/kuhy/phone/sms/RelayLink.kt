package com.kuhy.phone.sms

import android.content.Context
import android.util.AtomicFile
import com.kuhy.phone.relay.Listener
import com.kuhy.phone.relay.Relay
import com.kuhy.phone.relay.Relay_
import java.io.File
import java.util.concurrent.CopyOnWriteArraySet

/**
 * The one link to Google Messages, shared by the app's windows. It is connected while a window is on screen and used,
 * and until the last request is done.
 */
object RelayLink : Listener {
    /** They hear `paired`, `unpaired`, `silent` and `back`, on any thread. */
    val listeners = CopyOnWriteArraySet<(String) -> Unit>()
    private lateinit var file: AtomicFile
    private var relay: Relay_? = null
    private var windows = 0
    private var busy = 0

    /** The keys of the link stay on this phone: Android never backs this folder up. */
    @Synchronized
    private fun open(context: Context): Relay_ {
        file = AtomicFile(File(context.noBackupFilesDir, "google_messages_link.json"))
        return relay ?: Relay.open(if (file.baseFile.exists()) file.readFully().decodeToString() else "", this)
            .also { relay = it }
    }

    fun isPaired(context: Context): Boolean = open(context).paired()

    /** Runs [work]. Errors of the relay read "code: sentence". */
    fun <T> use(context: Context, work: (Relay_) -> T): T {
        val relay = open(context)
        synchronized(this) { busy++ }
        try {
            return work(relay)
        } catch (e: SmsError) {
            throw e
        } catch (e: Exception) {
            val (code, text) = e.message.orEmpty().split(": ", limit = 2).takeIf { it.size == 2 } ?: throw e
            throw SmsError(code, text)
        } finally {
            synchronized(this) { busy-- }
            rest()
        }
    }

    @Synchronized
    fun shown() {
        windows++
    }

    @Synchronized
    fun hidden() {
        windows--
    }

    /** Lets go of the connection when nobody needs it. Not on the main thread. */
    fun rest() {
        val idle = synchronized(this) { relay.takeIf { windows <= 0 && busy == 0 } }
        idle?.disconnect()
    }

    /** "" when the link has ended; the next one starts with new keys. */
    @Synchronized
    override fun onSession(session: String) {
        if (session.isEmpty()) {
            file.delete()
            relay = null
        } else {
            val out = file.startWrite()
            out.write(session.toByteArray())
            file.finishWrite(out)
        }
    }

    override fun onState(state: String) = listeners.forEach { it(state) }
}
