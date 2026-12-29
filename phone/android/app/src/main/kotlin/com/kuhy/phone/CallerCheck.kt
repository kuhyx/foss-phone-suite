package com.kuhy.phone

import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor.DartEntrypoint
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

/** Runs `callerMain` of `main.dart` without a window while a stranger rings, until it tells what speaks against him. */
class CallerCheck private constructor(private val context: Context, private val number: String) {
    private val main = Handler(Looper.getMainLooper())
    private val engine = FlutterEngine(context, null, false)
    private val giveUp = Runnable { engine.destroy() }

    init {
        val phone = PhoneState(context)
        val provider = Provider(context.contentResolver)
        answer(engine, "suite_phone/android") { call ->
            when (call.method) {
                "hasPermissions" -> call.arguments<List<String>>()!!.all {
                    context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
                }
                "isDefaultDialer" -> phone.isDefaultDialer()
                "getList" -> phone.list(call.arguments as String)
                "setList" -> phone.setList(call)
                "query" -> provider.query(call)
                "fetch" -> fetch(call.arguments as String)
                "warnOfCaller" -> {
                    val warning = call.argument<String>("warning")
                    main.post { finish(warning) }
                }
                else -> error("${call.method} needs a window.")
            }
        }
        val bundle = FlutterInjector.instance().flutterLoader().findAppBundlePath()
        engine.dartExecutor.executeDartEntrypoint(DartEntrypoint(bundle, "callerMain"), listOf(number))
        main.postDelayed(giveUp, LONGEST_MILLIS)
    }

    private fun finish(warning: String?) {
        Calls.warn(context, number, warning)
        main.removeCallbacks(giveUp)
        engine.destroy()
    }

    companion object {
        private const val LONGEST_MILLIS = 60_000L

        /** Posted, because the engine takes a moment to start and the phone has to ring first. */
        fun start(context: Context, number: String) {
            Handler(Looper.getMainLooper()).post { CallerCheck(context.applicationContext, number) }
        }
    }
}

/** Answers a channel of an engine without a window; [work] runs in the background. */
fun answer(engine: FlutterEngine, name: String, work: (MethodCall) -> Any?) {
    val main = Handler(Looper.getMainLooper())
    val worker = Executors.newCachedThreadPool()
    MethodChannel(engine.dartExecutor.binaryMessenger, name).setMethodCallHandler { call, result ->
        val reply = Reply(result)
        worker.execute {
            val outcome = runCatching { work(call) }
            main.post { outcome.fold(reply::success, reply::failure) }
        }
    }
}

/** The text of a web page, also of one that says there is no such page. */
fun fetch(url: String): String {
    val connection = URL(url).openConnection() as HttpURLConnection
    connection.connectTimeout = PATIENCE_MILLIS
    connection.readTimeout = PATIENCE_MILLIS
    connection.setRequestProperty("User-Agent", "Phone (foss-phone-suite)")
    try {
        val missing = connection.responseCode == HttpURLConnection.HTTP_NOT_FOUND
        val body = (if (missing) connection.errorStream else connection.inputStream)
            ?: throw IOException("The page is empty.")
        return body.use { it.readBytes().decodeToString() }
    } finally {
        connection.disconnect()
    }
}

private const val PATIENCE_MILLIS = 10_000
