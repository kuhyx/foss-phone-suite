package com.kuhy.phone.sms

import android.annotation.SuppressLint
import android.app.Activity
import android.graphics.Bitmap
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.ViewGroup.LayoutParams
import android.view.WindowInsetsController
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.LinearLayout
import android.widget.TextView
import com.kuhy.phone.relay.Relay
import org.json.JSONObject
import org.json.JSONTokener

/**
 * Google's own sign-in page. Once the user is through, this window takes the login (the cookies) and Google's proof of
 * a real browser, hands both over in [login], and leaves nothing of them in the browser part of this app.
 */
class SignInActivity : Activity() {
    /** What the page gave. It is only ever passed on in memory. */
    class Login(val cookies: String, val token: String)

    private val main = Handler(Looper.getMainLooper())
    private lateinit var web: WebView
    private lateinit var address: TextView
    private var until = 0L

    @SuppressLint("SetJavaScriptEnabled") // Google's page needs it, and it has no way into this app.
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        login = null
        address = TextView(this).apply {
            val space = (12 * resources.displayMetrics.density).toInt()
            setPadding(space, space, space, space)
        }
        web = WebView(this).apply {
            settings.javaScriptEnabled = true
            settings.domStorageEnabled = true
            settings.allowFileAccess = false
            settings.allowContentAccess = false
            webViewClient = Pages()
        }
        val whole = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            fitsSystemWindows = true
            addView(address, LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
            addView(web, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, 0, 1f))
        }
        setContentView(whole)
        // Dark icons on the light bar: Android leaves them white here.
        val dark = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS
        val wanted = if (resources.configuration.isNightModeActive) 0 else dark
        window.insetsController?.setSystemBarsAppearance(wanted, dark)
        // A login that an earlier try left behind would skip the choice of the account.
        CookieManager.getInstance().removeAllCookies { if (!isDestroyed) web.loadUrl(START) }
    }

    override fun onDestroy() {
        main.removeCallbacksAndMessages(null)
        web.destroy()
        CookieManager.getInstance().run {
            removeAllCookies(null)
            flush()
        }
        WebStorage.getInstance().deleteAllData()
        super.onDestroy()
    }

    private inner class Pages : WebViewClient() {
        /** Other apps are not opened from here. */
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest) =
            request.url.scheme != "https"

        /** The user sees who asks for the password. */
        override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
            address.text = Uri.parse(url).host
        }

        override fun onPageFinished(view: WebView, url: String) {
            if (!url.startsWith(END) || until != 0L) return
            until = SystemClock.elapsedRealtime() + PATIENCE
            view.evaluateJavascript("(${Relay.script()}).then((r) => { window.suiteToken = r.botguard_token })", null)
            look()
        }
    }

    /** Waits for the token; without one Google still decides, so it is worth a try. */
    private fun look() = web.evaluateJavascript("window.suiteToken || ''") { answer ->
        val token = JSONTokener(answer).nextValue() as? String ?: ""
        val late = SystemClock.elapsedRealtime() > until
        if (token.isEmpty() && !late) {
            main.postDelayed(::look, 300)
        } else {
            login = Login(cookies(), token)
            setResult(RESULT_OK)
            finish()
        }
    }

    private fun cookies(): String {
        val found = CookieManager.getInstance().getCookie(END).orEmpty().split("; ").filter { "=" in it }
        return JSONObject(found.associate { it.substringBefore("=") to it.substringAfter("=") }).toString()
    }

    companion object {
        /** It is there after RESULT_OK; whoever reads it takes it away. */
        var login: Login? = null
            get() = field.also { field = null }

        private const val END = "https://messages.google.com/web/config"
        private const val START = "https://accounts.google.com/AccountChooser?continue=$END"
        private const val PATIENCE = 30_000L
    }
}
