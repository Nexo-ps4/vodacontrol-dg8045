package com.vodacontrol.dg8045_controller

import android.annotation.SuppressLint
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.http.SslError
import android.os.Handler
import android.os.Looper
import android.view.View
import android.view.ViewGroup
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.SslErrorHandler
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.Socket
import java.net.URL
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HostnameVerifier
import javax.net.ssl.HttpsURLConnection
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocket
import javax.net.ssl.SSLSocketFactory
import javax.net.ssl.TrustManager
import javax.net.ssl.X509TrustManager

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.vodacontrol.dg8045/http"
    }

    private val executor = Executors.newCachedThreadPool()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "request" -> {
                        val urlStr = call.argument<String>("url") ?: ""
                        val method = call.argument<String>("method") ?: "GET"
                        val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
                        val body = call.argument<ByteArray>("body")
                        val timeoutMs = call.argument<Int>("timeoutMs") ?: 15000

                        executor.execute {
                            try {
                                val response = performRequest(urlStr, method, headers, body, timeoutMs)
                                mainHandler.post { result.success(response) }
                            } catch (t: Throwable) {
                                val detail = "${t.javaClass.simpleName}: ${t.message ?: t.toString()}"
                                mainHandler.post { result.error("HTTP_ERROR", detail, null) }
                            }
                        }
                    }

                    "webViewLogin" -> {
                        val baseUrl = call.argument<String>("baseUrl") ?: "https://192.168.1.1"
                        val username = call.argument<String>("username") ?: "vodafone"
                        val password = call.argument<String>("password") ?: ""
                        val timeoutMs = call.argument<Int>("timeoutMs") ?: 22000
                        mainHandler.post {
                            performWebViewLogin(baseUrl, username, password, timeoutMs, result)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Runs a hidden 1x1 WebView to execute the router's own JavaScript login form
     * (handles any ISP-customized Huawei DG8045 password hashing), then extracts
     * the authenticated session cookie and fresh CSRF tokens for fast native API calls.
     */
    @SuppressLint("SetJavaScriptEnabled")
    private fun performWebViewLogin(
        baseUrl: String,
        username: String,
        password: String,
        timeoutMs: Int,
        result: MethodChannel.Result,
    ) {
        val finished = AtomicBoolean(false)
        val cm = CookieManager.getInstance()
        cm.setAcceptCookie(true)
        cm.removeAllCookies(null)
        cm.flush()

        val root = window?.decorView as? ViewGroup
        val webView = WebView(this)
        webView.visibility = View.INVISIBLE
        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            cacheMode = WebSettings.LOAD_NO_CACHE
            mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
            userAgentString =
                "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36"
        }
        cm.setAcceptThirdPartyCookies(webView, true)

        var timeoutRunnable: Runnable? = null

        fun cleanupAndReply(payload: Map<String, Any>) {
            if (!finished.compareAndSet(false, true)) return
            timeoutRunnable?.let { mainHandler.removeCallbacks(it) }
            try {
                cm.flush()
                val cookieUrl = webView.url ?: baseUrl
                val cookie = cm.getCookie(cookieUrl) ?: cm.getCookie(baseUrl) ?: ""
                val enriched = payload.toMutableMap()
                if ((enriched["cookie"] as? String).isNullOrEmpty() && cookie.isNotEmpty()) {
                    enriched["cookie"] = cookie
                }
                if ((enriched["finalUrl"] as? String).isNullOrEmpty()) {
                    enriched["finalUrl"] = cookieUrl
                }
                webView.stopLoading()
                webView.removeJavascriptInterface("VodaBridge")
                root?.removeView(webView)
                webView.destroy()
                result.success(enriched)
            } catch (t: Throwable) {
                try {
                    root?.removeView(webView)
                    webView.destroy()
                } catch (_: Throwable) {}
                result.success(payload)
            }
        }

        val bridge = object {
            @JavascriptInterface
            fun onResult(jsonStr: String) {
                mainHandler.post {
                    try {
                        val obj = JSONObject(jsonStr)
                        val map = mutableMapOf<String, Any>(
                            "status" to obj.optString("status", "error"),
                            "message" to obj.optString("message", ""),
                            "csrfParam" to obj.optString("csrfParam", ""),
                            "csrfToken" to obj.optString("csrfToken", ""),
                            "debug" to obj.optString("debug", ""),
                        )
                        cleanupAndReply(map)
                    } catch (e: Throwable) {
                        cleanupAndReply(
                            mapOf(
                                "status" to "error",
                                "message" to "Bridge parse error: ${e.message}",
                            ),
                        )
                    }
                }
            }
        }

        webView.addJavascriptInterface(bridge, "VodaBridge")

        val uJson = JSONObject.quote(username)
        val pJson = JSONObject.quote(password)

        val script = """
            (function() {
              if (window.__vodaLoginRunning) return;
              window.__vodaLoginRunning = true;
              var username = $uJson;
              var password = $pJson;
              var submitted = false;
              var ticks = 0;

              function readCsrf() {
                var p = '', t = '';
                try {
                  if (typeof utilGetCsrf === 'function') {
                    var c = utilGetCsrf();
                    if (c && c.csrf_param && c.csrf_token) return { p: c.csrf_param, t: c.csrf_token };
                  }
                } catch(_) {}
                try {
                  var mp = document.querySelector('meta[name="csrf_param"]');
                  var mt = document.querySelector('meta[name="csrf_token"]');
                  if (mp) p = mp.getAttribute('content') || '';
                  if (mt) t = mt.getAttribute('content') || '';
                } catch(_) {}
                return { p: p, t: t };
              }

              function setVal(el, val) {
                if (!el) return;
                try { el.focus(); } catch(_) {}
                el.value = val;
                try { el.dispatchEvent(new Event('input', { bubbles: true })); } catch(_) {}
                try { el.dispatchEvent(new Event('change', { bubbles: true })); } catch(_) {}
                try { el.dispatchEvent(new Event('keyup', { bubbles: true })); } catch(_) {}
                try {
                  if (window.jQuery) {
                    window.jQuery(el).val(val).trigger('input').trigger('change').trigger('keyup');
                  }
                } catch(_) {}
              }

              function send(status, message, debug) {
                clearInterval(timer);
                var c = readCsrf();
                VodaBridge.onResult(JSON.stringify({
                  status: status,
                  message: message || '',
                  csrfParam: c.p,
                  csrfToken: c.t,
                  debug: debug || (location.href + ' | ' + document.title)
                }));
              }

              var timer = setInterval(function() {
                ticks++;
                try {
                  var loginWin = document.getElementById('login_window');
                  var userEl = document.getElementById('index_username')
                    || document.querySelector('input[id*="user" i], input[name*="user" i], input[type="text"]');
                  var passEl = document.getElementById('password')
                    || document.querySelector('input[type="password"]');
                  var btnEl = document.getElementById('loginbtn')
                    || document.querySelector('button[type="submit"], input[type="submit"], input[id*="login" i], button[id*="login" i], a[id*="login" i]');
                  var forceBtn = document.getElementById('setfirstbutton');
                  var errEl = document.getElementById('errorCategory')
                    || document.querySelector('.error_message, .login_error, [id*="error" i]');
                  var errText = errEl ? (errEl.innerText || errEl.textContent || '').trim() : '';

                  var loggedInDom = (!loginWin && !passEl && (
                    document.getElementById('wizard_wifi_title')
                    || location.href.indexOf('home.html') !== -1
                    || location.href.indexOf('advance.html') !== -1
                    || location.href.indexOf('content.html') !== -1
                    || document.querySelector('[id*="logout" i], .logout, #home_main, #main_page')
                    || (submitted && ticks > 2)
                  ));

                  if (loggedInDom) {
                    send('ok', 'Logged in via router WebView');
                    return;
                  }

                  if (forceBtn && forceBtn.offsetParent !== null) {
                    forceBtn.click();
                    return;
                  }

                  if (submitted && errText.length > 0) {
                    var low = errText.toLowerCase();
                    if (low.indexOf('minute') !== -1 || low.indexOf('lock') !== -1 || low.indexOf('wait') !== -1) {
                      send('locked', errText);
                      return;
                    }
                    if (low.indexOf('already') !== -1 || low.indexOf('another') !== -1 || low.indexOf('logged in') !== -1) {
                      send('session_busy', errText);
                      return;
                    }
                    if (low.indexOf('incorrect') !== -1 || low.indexOf('wrong') !== -1 || low.indexOf('invalid') !== -1 || low.indexOf('error') !== -1 || low.indexOf('fail') !== -1 || errText.length > 2) {
                      send('bad_credentials', errText);
                      return;
                    }
                  }

                  if (!submitted && userEl && passEl && btnEl) {
                    setVal(userEl, username);
                    setVal(passEl, password);
                    submitted = true;
                    setTimeout(function() {
                      try { btnEl.click(); } catch(_) {}
                    }, 180);
                    return;
                  }
                } catch(e) {
                  // keep polling until timeout
                }
              }, 450);
            })();
        """.trimIndent()

        webView.webViewClient = object : WebViewClient() {
            @SuppressLint("WebViewClientOnReceivedSslError")
            override fun onReceivedSslError(
                view: WebView?,
                handler: SslErrorHandler?,
                error: SslError?,
            ) {
                // Local router self-signed / legacy certificate
                handler?.proceed()
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                if (finished.get()) return
                val u = url ?: ""
                if (u.contains("home.html") || u.contains("advance.html") || u.contains("content.html")) {
                    view?.evaluateJavascript(
                        """(function(){
                            var mp = document.querySelector('meta[name="csrf_param"]');
                            var mt = document.querySelector('meta[name="csrf_token"]');
                            VodaBridge.onResult(JSON.stringify({
                              status: 'ok',
                              message: 'Navigated to ' + location.href,
                              csrfParam: mp ? (mp.getAttribute('content') || '') : '',
                              csrfToken: mt ? (mt.getAttribute('content') || '') : '',
                              debug: location.href
                            }));
                        })();""",
                        null,
                    )
                    return
                }
                view?.evaluateJavascript(script, null)
            }
        }

        timeoutRunnable = Runnable {
            cleanupAndReply(
                mapOf(
                    "status" to "timeout",
                    "message" to "WebView login timed out (${timeoutMs}ms)",
                    "debug" to (webView.url ?: baseUrl),
                ),
            )
        }
        mainHandler.postDelayed(timeoutRunnable!!, timeoutMs.toLong())

        root?.addView(webView, ViewGroup.LayoutParams(1, 1))
        webView.loadUrl(baseUrl)
    }

    private fun findWifiNetwork(): Network? {
        return try {
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return null
            @Suppress("DEPRECATION")
            cm.allNetworks.firstOrNull { net ->
                val caps = cm.getNetworkCapabilities(net)
                caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun buildLegacySslSocketFactory(): SSLSocketFactory {
        val trustAll = arrayOf<TrustManager>(object : X509TrustManager {
            override fun checkClientTrusted(chain: Array<out X509Certificate>?, authType: String?) {}
            override fun checkServerTrusted(chain: Array<out X509Certificate>?, authType: String?) {}
            override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
        })
        val ctx = SSLContext.getInstance("TLS")
        ctx.init(null, trustAll, SecureRandom())
        return LegacyTlsSocketFactory(ctx.socketFactory)
    }

    private fun performRequest(
        urlStr: String,
        method: String,
        headers: Map<String, String>,
        body: ByteArray?,
        timeoutMs: Int,
    ): Map<String, Any> {
        val url = URL(urlStr)
        val isLoopback = url.host == "127.0.0.1" || url.host == "localhost"
        val wifiNet = if (!isLoopback) findWifiNetwork() else null

        val conn = (if (wifiNet != null) {
            try {
                wifiNet.openConnection(url)
            } catch (_: Throwable) {
                url.openConnection()
            }
        } else {
            url.openConnection()
        }) as HttpURLConnection

        try {
            conn.requestMethod = method
            conn.connectTimeout = timeoutMs
            conn.readTimeout = timeoutMs
            conn.instanceFollowRedirects = false
            conn.useCaches = false

            if (conn is HttpsURLConnection) {
                conn.sslSocketFactory = buildLegacySslSocketFactory()
                conn.hostnameVerifier = HostnameVerifier { _, _ -> true }
            }

            for ((k, v) in headers) {
                conn.setRequestProperty(k, v)
            }
            conn.setRequestProperty("Connection", "close")

            if (body != null && (method == "POST" || method == "PUT")) {
                conn.doOutput = true
                conn.setFixedLengthStreamingMode(body.size)
                conn.outputStream.use { os ->
                    os.write(body)
                    os.flush()
                }
            }

            val status = conn.responseCode
            val stream: InputStream? = try {
                if (status >= 400) conn.errorStream ?: conn.inputStream else conn.inputStream
            } catch (_: Throwable) {
                conn.errorStream
            }

            val out = ByteArrayOutputStream()
            stream?.use { input ->
                val buf = ByteArray(8192)
                while (true) {
                    val read = input.read(buf)
                    if (read <= 0) break
                    out.write(buf, 0, read)
                }
            }

            val setCookies = mutableListOf<String>()
            var location = ""
            var headerCsrfParam = ""
            var headerCsrfToken = ""
            for ((key, values) in conn.headerFields) {
                if (key == null || values == null || values.isEmpty()) continue
                when {
                    key.equals("Set-Cookie", ignoreCase = true) -> setCookies.addAll(values)
                    key.equals("Location", ignoreCase = true) -> location = values.first()
                    key.equals("csrf_param", ignoreCase = true) -> headerCsrfParam = values.first()
                    key.equals("csrf_token", ignoreCase = true) -> headerCsrfToken = values.first()
                }
            }

            return mapOf(
                "statusCode" to status,
                "body" to out.toByteArray(),
                "setCookies" to setCookies,
                "location" to location,
                "csrfParam" to headerCsrfParam,
                "csrfToken" to headerCsrfToken,
            )
        } finally {
            conn.disconnect()
        }
    }

    private class LegacyTlsSocketFactory(
        private val delegate: SSLSocketFactory,
    ) : SSLSocketFactory() {
        override fun getDefaultCipherSuites(): Array<String> = delegate.supportedCipherSuites
        override fun getSupportedCipherSuites(): Array<String> = delegate.supportedCipherSuites

        private fun enableLegacy(socket: Socket): Socket {
            if (socket is SSLSocket) {
                try {
                    socket.enabledProtocols = socket.supportedProtocols
                } catch (_: Throwable) {}
                try {
                    socket.enabledCipherSuites = socket.supportedCipherSuites
                } catch (_: Throwable) {}
            }
            return socket
        }

        override fun createSocket(s: Socket, host: String, port: Int, autoClose: Boolean): Socket =
            enableLegacy(delegate.createSocket(s, host, port, autoClose))

        override fun createSocket(host: String, port: Int): Socket =
            enableLegacy(delegate.createSocket(host, port))

        override fun createSocket(
            host: String,
            port: Int,
            localHost: InetAddress,
            localPort: Int,
        ): Socket = enableLegacy(delegate.createSocket(host, port, localHost, localPort))

        override fun createSocket(host: InetAddress, port: Int): Socket =
            enableLegacy(delegate.createSocket(host, port))

        override fun createSocket(
            address: InetAddress,
            port: Int,
            localAddress: InetAddress,
            localPort: Int,
        ): Socket = enableLegacy(delegate.createSocket(address, port, localAddress, localPort))
    }
}
