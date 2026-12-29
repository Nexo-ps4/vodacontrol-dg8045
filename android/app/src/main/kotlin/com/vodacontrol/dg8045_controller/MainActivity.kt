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
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.math.BigInteger
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.Socket
import java.net.URL
import java.security.KeyFactory
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.security.spec.RSAPublicKeySpec
import java.security.spec.X509EncodedKeySpec
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec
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

        private const val DEFAULT_ZTE_RSA_PUBKEY_PEM =
            "-----BEGIN PUBLIC KEY-----\n" +
                "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAodPTerkUVCYmv28SOfRV\n" +
                "7UKHVujx/HjCUTAWy9l0L5H0JV0LfDudTdMNPEKloZsNam3YrtEnq6jqMLJV4ASb\n" +
                "1d6axmIgJ636wyTUS99gj4BKs6bQSTUSE8h/QkUYv4gEIt3saMS0pZpd90y6+B/9\n" +
                "hZxZE/RKU8e+zgRqp1/762TB7vcjtjOwXRDEL0w71Jk9i8VUQ59MR1Uj5E8X3WIc\n" +
                "fYSK5RWBkMhfaTRM6ozS9Bqhi40xlSOb3GBxCmliCifOJNLoO9kFoWgAIw5hkSIb\n" +
                "GH+4Csop9Uy8VvmmB+B3ubFLN35qIa5OG5+SDXn4L7FeAA5lRiGxRi8tsWrtew8w\n" +
                "nwIDAQAB\n" +
                "-----END PUBLIC KEY-----"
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

                    "zteAesDecrypt" -> {
                        val ciphertext = call.argument<String>("ciphertext") ?: ""
                        val token = call.argument<String>("token") ?: ""
                        try {
                            result.success(zteAesDecrypt(ciphertext, token))
                        } catch (t: Throwable) {
                            result.error("CRYPTO_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "zteAesEncryptAndWrap" -> {
                        val plaintext = call.argument<String>("plaintext") ?: ""
                        val pem = call.argument<String>("rsaPubKeyPem")
                        try {
                            result.success(zteAesEncryptAndWrap(plaintext, pem))
                        } catch (t: Throwable) {
                            result.error("CRYPTO_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "zteAesEncryptBatch" -> {
                        @Suppress("UNCHECKED_CAST")
                        val fields = call.argument<Map<String, String>>("fields") ?: emptyMap()
                        val pem = call.argument<String>("rsaPubKeyPem")
                        try {
                            result.success(zteAesEncryptBatch(fields, pem))
                        } catch (t: Throwable) {
                            result.error("CRYPTO_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "zteRsaEncrypt" -> {
                        val plaintext = call.argument<String>("plaintext") ?: ""
                        val pem = call.argument<String>("rsaPubKeyPem")
                        try {
                            result.success(zteRsaEncrypt(plaintext, pem))
                        } catch (t: Throwable) {
                            result.error("CRYPTO_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "tpLinkRsaEncrypt" -> {
                        val plaintext = call.argument<String>("plaintext") ?: ""
                        val modulusHex = call.argument<String>("modulusHex") ?: ""
                        val exponentHex = call.argument<String>("exponentHex") ?: "10001"
                        val oaep = call.argument<Boolean>("oaep") ?: false
                        try {
                            result.success(tpLinkRsaEncrypt(plaintext, modulusHex, exponentHex, oaep))
                        } catch (t: Throwable) {
                            result.error("CRYPTO_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "tpLinkAesEncrypt" -> {
                        val plaintext = call.argument<String>("plaintext") ?: ""
                        val key = call.argument<String>("key") ?: ""
                        val iv = call.argument<String>("iv") ?: ""
                        try {
                            result.success(tpLinkAesEncrypt(plaintext, key, iv))
                        } catch (t: Throwable) {
                            result.error("CRYPTO_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "tpLinkAesDecrypt" -> {
                        val ciphertext = call.argument<String>("ciphertext") ?: ""
                        val key = call.argument<String>("key") ?: ""
                        val iv = call.argument<String>("iv") ?: ""
                        try {
                            result.success(tpLinkAesDecrypt(ciphertext, key, iv))
                        } catch (t: Throwable) {
                            result.error("CRYPTO_ERROR", t.message ?: t.toString(), null)
                        }
                    }

                    "playAlarm" -> {
                        mainHandler.post {
                            try {
                                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                                val ringtone = if (uri != null) {
                                    RingtoneManager.getRingtone(applicationContext, uri)
                                } else {
                                    null
                                }
                                if (ringtone != null) {
                                    ringtone.play()
                                } else {
                                    val tg = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 90)
                                    tg.startTone(ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 450)
                                }
                            } catch (_: Throwable) {
                                try {
                                    val tg = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 90)
                                    tg.startTone(ToneGenerator.TONE_PROP_BEEP2, 350)
                                } catch (_: Throwable) {}
                            }
                            result.success(true)
                        }
                    }

                    "openRouterWebPanel" -> {
                        val url = call.argument<String>("url") ?: "http://192.168.1.1"
                        val title = call.argument<String>("title") ?: "Router Wizard"
                        mainHandler.post {
                            try {
                                showRouterWebPanelDialog(url, title)
                                result.success(true)
                            } catch (e: Throwable) {
                                result.error("WEB_PANEL_ERR", e.message, null)
                            }
                        }
                    }

                    "getMaterialYouPalette" -> {
                        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.S) {
                            try {
                                val a1 = resources.getColor(android.R.color.system_accent1_500, theme)
                                val a2 = resources.getColor(android.R.color.system_accent2_500, theme)
                                val a3 = resources.getColor(android.R.color.system_accent3_500, theme)
                                result.success(
                                    mapOf(
                                        "supported" to true,
                                        "accent1" to a1,
                                        "accent2" to a2,
                                        "accent3" to a3,
                                    ),
                                )
                            } catch (_: Throwable) {
                                result.success(mapOf("supported" to false))
                            }
                        } else {
                            result.success(mapOf("supported" to false))
                        }
                    }

                    "openExternalUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        mainHandler.post {
                            try {
                                val intent = android.content.Intent(
                                    android.content.Intent.ACTION_VIEW,
                                    android.net.Uri.parse(url),
                                )
                                intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(intent)
                                result.success(true)
                            } catch (_: Throwable) {
                                result.success(false)
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun showRouterWebPanelDialog(url: String, title: String) {
        val dialog = android.app.Dialog(this, android.R.style.Theme_Black_NoTitleBar_Fullscreen)
        val layout = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            )
        }
        val webView = WebView(this)
        val bar = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.HORIZONTAL
            setBackgroundColor(android.graphics.Color.parseColor("#131528"))
            setPadding(24, 24, 24, 24)
            gravity = android.view.Gravity.CENTER_VERTICAL
        }
        val titleView = android.widget.TextView(this).apply {
            text = title
            setTextColor(android.graphics.Color.WHITE)
            textSize = 15f
            layoutParams = android.widget.LinearLayout.LayoutParams(
                0,
                ViewGroup.LayoutParams.WRAP_CONTENT,
                1f,
            )
        }
        val refreshBtn = android.widget.Button(this).apply {
            text = "↻"
            setOnClickListener { webView.reload() }
        }
        val closeBtn = android.widget.Button(this).apply {
            text = "✕"
            setOnClickListener { dialog.dismiss() }
        }
        bar.addView(titleView)
        bar.addView(refreshBtn)
        bar.addView(closeBtn)

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            builtInZoomControls = true
            displayZoomControls = false
            useWideViewPort = true
            loadWithOverviewMode = true
            mixedContentMode = WebSettings.MIXED_CONTENT_ALWAYS_ALLOW
        }
        CookieManager.getInstance().setAcceptCookie(true)
        CookieManager.getInstance().setAcceptThirdPartyCookies(webView, true)
        webView.webViewClient = object : WebViewClient() {
            @SuppressLint("WebViewClientOnReceivedSslError")
            override fun onReceivedSslError(
                view: WebView?,
                handler: SslErrorHandler?,
                error: SslError?,
            ) {
                handler?.proceed()
            }
        }
        webView.layoutParams = android.widget.LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            0,
            1f,
        )
        layout.addView(bar)
        layout.addView(webView)
        dialog.setContentView(layout)
        dialog.setOnDismissListener {
            try {
                webView.stopLoading()
                webView.destroy()
            } catch (_: Throwable) {}
        }
        dialog.show()
        webView.loadUrl(url)
    }

    private fun sha256Bytes(input: String): ByteArray {
        val md = MessageDigest.getInstance("SHA-256")
        return md.digest(input.toByteArray(Charsets.UTF_8))
    }

    private fun zteAesDecrypt(ciphertextBase64: String, sessionTmpToken: String): String {
        val raw = Base64.decode(ciphertextBase64.trim(), Base64.DEFAULT)
        if (raw.isEmpty() || raw.size % 16 != 0) return ciphertextBase64
        val keyBytes = sha256Bytes(sessionTmpToken)
        val ivBytes = sha256Bytes(sessionTmpToken.reversed()).copyOfRange(0, 16)
        val cipher = Cipher.getInstance("AES/CBC/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(keyBytes, "AES"), IvParameterSpec(ivBytes))
        val plain = cipher.doFinal(raw)
        var end = plain.size
        while (end > 0 && plain[end - 1].toInt() == 0) {
            end--
        }
        return String(plain, 0, end, Charsets.UTF_8)
    }

    private fun zteRsaEncrypt(plaintext: String, rsaPubKeyPem: String?): String {
        val pem = if (rsaPubKeyPem.isNullOrBlank()) DEFAULT_ZTE_RSA_PUBKEY_PEM else rsaPubKeyPem
        val cleaned = pem
            .replace("-----BEGIN PUBLIC KEY-----", "")
            .replace("-----END PUBLIC KEY-----", "")
            .replace("\\s+".toRegex(), "")
        val keyBytes = Base64.decode(cleaned, Base64.DEFAULT)
        val pubKey = KeyFactory.getInstance("RSA").generatePublic(X509EncodedKeySpec(keyBytes))
        val cipher = Cipher.getInstance("RSA/ECB/PKCS1Padding")
        cipher.init(Cipher.ENCRYPT_MODE, pubKey)
        val enc = cipher.doFinal(plaintext.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(enc, Base64.NO_WRAP)
    }

    private fun zteAesEncryptAndWrap(plaintext: String, rsaPubKeyPem: String?): Map<String, String> {
        val rng = SecureRandom()
        fun randomDigits(len: Int): String =
            (0 until len).map { ('0'.code + rng.nextInt(10)).toChar() }.joinToString("")

        val cryptoKey = randomDigits(16)
        val cryptoIv = randomDigits(16)
        val keyBytes = sha256Bytes(cryptoKey)
        val ivBytes = sha256Bytes(cryptoIv).copyOfRange(0, 16)

        val src = plaintext.toByteArray(Charsets.UTF_8)
        val paddedLen = if (src.isEmpty()) 16 else ((src.size + 15) / 16) * 16
        val padded = ByteArray(paddedLen)
        System.arraycopy(src, 0, padded, 0, src.size)

        val cipher = Cipher.getInstance("AES/CBC/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(keyBytes, "AES"), IvParameterSpec(ivBytes))
        val encBytes = cipher.doFinal(padded)
        val encBase64 = Base64.encodeToString(encBytes, Base64.NO_WRAP)
        val wrappedKey = zteRsaEncrypt("$cryptoKey+$cryptoIv", rsaPubKeyPem)
        return mapOf(
            "ciphertext" to encBase64,
            "encode" to wrappedKey,
        )
    }

    private fun zteAesEncryptBatch(
        fields: Map<String, String>,
        rsaPubKeyPem: String?,
    ): Map<String, Any> {
        val rng = SecureRandom()
        fun randomDigits(len: Int): String =
            (0 until len).map { ('0'.code + rng.nextInt(10)).toChar() }.joinToString("")

        val cryptoKey = randomDigits(16)
        val cryptoIv = randomDigits(16)
        val keyBytes = sha256Bytes(cryptoKey)
        val ivBytes = sha256Bytes(cryptoIv).copyOfRange(0, 16)

        val encrypted = mutableMapOf<String, String>()
        for ((k, v) in fields) {
            val src = v.toByteArray(Charsets.UTF_8)
            val paddedLen = if (src.isEmpty()) 16 else ((src.size + 15) / 16) * 16
            val padded = ByteArray(paddedLen)
            System.arraycopy(src, 0, padded, 0, src.size)
            val cipher = Cipher.getInstance("AES/CBC/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(keyBytes, "AES"), IvParameterSpec(ivBytes))
            encrypted[k] = Base64.encodeToString(cipher.doFinal(padded), Base64.NO_WRAP)
        }
        val wrappedKey = zteRsaEncrypt("$cryptoKey+$cryptoIv", rsaPubKeyPem)
        return mapOf(
            "fields" to encrypted,
            "encode" to wrappedKey,
        )
    }

    /**
     * TP-Link Archer AX / LuCI RSA encryption using raw hex modulus `nn` and exponent `ee`.
     * Supports both PKCS#1 v1.5 (passwords & classic LuCI signatures) and OAEP-SHA1
     * (Archer AX72 & SG CLS L1 / CE RED login signatures).
     */
    private fun tpLinkRsaEncrypt(
        plaintext: String,
        modulusHex: String,
        exponentHex: String,
        oaep: Boolean,
    ): String {
        val cleanMod = modulusHex.trim()
        val n = BigInteger(cleanMod, 16)
        val e = BigInteger(exponentHex.trim(), 16)
        val pubKey = KeyFactory.getInstance("RSA").generatePublic(RSAPublicKeySpec(n, e))
        val transformation = if (oaep) {
            "RSA/ECB/OAEPWithSHA-1AndMGF1Padding"
        } else {
            "RSA/ECB/PKCS1Padding"
        }
        val cipher = Cipher.getInstance(transformation)
        cipher.init(Cipher.ENCRYPT_MODE, pubKey)
        val encrypted = cipher.doFinal(plaintext.toByteArray(Charsets.UTF_8))
        val hex = encrypted.joinToString("") { "%02x".format(it) }
        return if (hex.length < cleanMod.length) {
            hex.padStart(cleanMod.length, '0')
        } else {
            hex
        }
    }

    /**
     * TP-Link Archer AX / LuCI AES-128-CBC (PKCS5/PKCS7 padding) encryption -> Base64.
     */
    private fun tpLinkAesEncrypt(plaintext: String, key: String, iv: String): String {
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(
            Cipher.ENCRYPT_MODE,
            SecretKeySpec(key.toByteArray(Charsets.UTF_8), "AES"),
            IvParameterSpec(iv.toByteArray(Charsets.UTF_8)),
        )
        val out = cipher.doFinal(plaintext.toByteArray(Charsets.UTF_8))
        return Base64.encodeToString(out, Base64.NO_WRAP)
    }

    /**
     * TP-Link Archer AX / LuCI AES-128-CBC (PKCS5/PKCS7 padding) decryption from Base64.
     */
    private fun tpLinkAesDecrypt(ciphertext: String, key: String, iv: String): String {
        val raw = Base64.decode(ciphertext.trim(), Base64.DEFAULT)
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(
            Cipher.DECRYPT_MODE,
            SecretKeySpec(key.toByteArray(Charsets.UTF_8), "AES"),
            IvParameterSpec(iv.toByteArray(Charsets.UTF_8)),
        )
        return String(cipher.doFinal(raw), Charsets.UTF_8)
    }

    /**
     * Runs a hidden 1x1 WebView to execute the router's own JavaScript login form
     * (handles both Huawei DG8045 and ZTE ZXHN H1601P ISP-customized login flows),
     * then extracts authenticated session cookies and CSRF/ZTE session tokens.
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
        webView.alpha = 0f
        webView.translationX = -10000f
        webView.isFocusable = false
        webView.isClickable = false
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
                val c1 = cm.getCookie(cookieUrl) ?: ""
                val c2 = cm.getCookie(baseUrl) ?: ""
                val mergedMap = linkedMapOf<String, String>()
                for (raw in listOf(c2, c1)) {
                    for (part in raw.split(";")) {
                        val idx = part.indexOf("=")
                        if (idx > 0) {
                            val k = part.substring(0, idx).trim()
                            val v = part.substring(idx + 1).trim()
                            if (k.isNotEmpty() && v.isNotEmpty()) mergedMap[k] = v
                        }
                    }
                }
                val cookie = mergedMap.entries.joinToString("; ") { "${it.key}=${it.value}" }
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
                            "sessionToken" to obj.optString("sessionToken", ""),
                            "sessionTmpToken" to obj.optString("sessionTmpToken", ""),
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
              var submitTick = 0;
              var ticks = 0;

              function unescapeHex(str) {
                if (!str) return '';
                return String(str).replace(/\\x([0-9a-fA-F]{2})/g, function(_, hex) {
                  return String.fromCharCode(parseInt(hex, 16));
                });
              }

              function readTokens() {
                var p = '', t = '', st = '', stmp = '';
                try {
                  if (typeof utilGetCsrf === 'function') {
                    var c = utilGetCsrf();
                    if (c && c.csrf_param && c.csrf_token) { p = c.csrf_param; t = c.csrf_token; }
                  }
                } catch(_) {}
                try {
                  var mp = document.querySelector('meta[name="csrf_param"]');
                  var mt = document.querySelector('meta[name="csrf_token"]');
                  if (!p && mp) p = mp.getAttribute('content') || '';
                  if (!t && mt) t = mt.getAttribute('content') || '';
                } catch(_) {}
                try {
                  if (typeof _sessionTOKEN !== 'undefined' && _sessionTOKEN) st = unescapeHex(_sessionTOKEN);
                  if (typeof _sessionTmpToken !== 'undefined' && _sessionTmpToken) stmp = unescapeHex(_sessionTmpToken);
                } catch(_) {}
                try {
                  var html = document.documentElement ? document.documentElement.innerHTML : '';
                  if (!st) {
                    var m1 = html.match(/_sessionTOKEN\s*[:=]\s*['"]([^'"]+)['"]/);
                    if (m1) st = unescapeHex(m1[1]);
                  }
                  if (!stmp) {
                    var m2 = html.match(/_sessionTmpToken\s*[:=]\s*['"]([^'"]+)['"]/);
                    if (m2) stmp = unescapeHex(m2[1]);
                  }
                  if (!st) {
                    var inp = document.querySelector('input[name="_sessionTOKEN"]');
                    if (inp && inp.value) st = unescapeHex(inp.value);
                  }
                } catch(_) {}
                return { p: p, t: t, st: st, stmp: stmp };
              }

              function setVal(el, val) {
                if (!el) return;
                try { el.focus(); } catch(_) {}
                try {
                  var proto = Object.getPrototypeOf(el);
                  var desc = Object.getOwnPropertyDescriptor(proto, 'value');
                  if (desc && desc.set) desc.set.call(el, val); else el.value = val;
                } catch(_) { el.value = val; }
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
                var tk = readTokens();
                VodaBridge.onResult(JSON.stringify({
                  status: status,
                  message: message || '',
                  csrfParam: tk.p,
                  csrfToken: tk.t,
                  sessionToken: tk.st,
                  sessionTmpToken: tk.stmp,
                  debug: debug || (location.href + ' | ' + document.title)
                }));
              }

              var timer = setInterval(function() {
                ticks++;
                try {
                  var loginWin = document.getElementById('login_window')
                    || document.getElementById('loginWrapper')
                    || document.getElementById('loginArea');
                  var userEl = document.getElementById('index_username')
                    || document.getElementById('Frm_Username')
                    || document.querySelector('input[id*="user" i], input[name*="user" i], input[type="text"]');
                  var passEl = document.getElementById('password')
                    || document.getElementById('Frm_Password')
                    || document.querySelector('input[type="password"]');
                  var btnEl = document.getElementById('loginbtn')
                    || document.getElementById('LoginId')
                    || document.getElementById('Btn_Login')
                    || document.getElementById('Frm_Login')
                    || document.querySelector('.loginBtn input[type="submit"], .loginBtn input[type="button"], .loginBtn button, button[type="submit"], input[type="submit"], input[id*="login" i], button[id*="login" i], a[id*="login" i], input[value*="Login" i]');
                  var forceBtn = document.getElementById('setfirstbutton');
                  var errEl = document.getElementById('errorCategory')
                    || document.getElementById('login_error_hint')
                    || document.getElementById('errmsg')
                    || document.querySelector('.error_message, .login_error, #login_error, [id*="error" i]');
                  var errText = errEl && errEl.offsetParent !== null
                    ? (errEl.innerText || errEl.textContent || '').trim()
                    : '';

                  function isVis(el) {
                    if (!el) return false;
                    var cur = el;
                    for (var d = 0; d < 6 && cur && cur.nodeType === 1; d++) {
                      try {
                        var st = window.getComputedStyle(cur);
                        if (st && (st.display === 'none' || st.visibility === 'hidden')) return false;
                      } catch(_) {}
                      cur = cur.parentElement;
                    }
                    return true;
                  }

                  // Handle ZTE preempt session page (login_preempt_t.lp)
                  var preemptRadio = document.querySelector('input[name="preempt_sessid"]');
                  var applyGateBtn = document.getElementById('Btn_apply');
                  if (preemptRadio && applyGateBtn && isVis(applyGateBtn)) {
                    if (!preemptRadio.checked) preemptRadio.checked = true;
                    applyGateBtn.click();
                    return;
                  }

                  // Handle ZTE first-login default password change gate (login_chpwd_t.lp)
                  var newPwdEl = document.getElementById('NewPassword');
                  if (newPwdEl && isVis(newPwdEl)) {
                    var cancelGateBtn = document.getElementById('Btn_cancel');
                    if (cancelGateBtn && isVis(cancelGateBtn)) {
                      cancelGateBtn.click();
                      return;
                    } else if (ticks > 3) {
                      send('chpwd_required', 'Router requires changing the default password first');
                      return;
                    }
                  }

                  var passVisible = isVis(passEl);

                  var zteLoggedIn = !passVisible && !!(
                    isVis(document.getElementById('mmHome'))
                    || isVis(document.getElementById('mmInternet'))
                    || isVis(document.getElementById('mmLocalnet'))
                    || isVis(document.getElementById('mmManager'))
                    || isVis(document.getElementById('LogOffLnk'))
                    || isVis(document.getElementById('logout'))
                    || isVis(document.getElementById('top_main_menu'))
                    || isVis(document.getElementById('mn_home'))
                    || isVis(document.getElementById('mn_internet'))
                    || isVis(document.getElementById('mn_localnet'))
                    || document.getElementById('mainFrame')
                    || document.getElementById('topFrame')
                    || isVis(document.getElementById('menu_div'))
                    || document.querySelector('frameset')
                  );

                  var huaweiLoggedIn = !passVisible && !!(
                    document.getElementById('wizard_wifi_title')
                    || location.href.indexOf('home.html') !== -1
                    || location.href.indexOf('advance.html') !== -1
                    || location.href.indexOf('content.html') !== -1
                    || isVis(document.querySelector('[id*="logout" i], .logout, #home_main, #main_page'))
                  );

                  var tkNow = readTokens();
                  var hasSessionEvidence = !!(
                    (document.cookie && (
                      document.cookie.indexOf('SID=') !== -1
                      || document.cookie.indexOf('SID_HTTPS_=') !== -1
                      || document.cookie.indexOf('SessionID') !== -1
                    ))
                    || tkNow.st
                    || tkNow.stmp
                    || tkNow.t
                  );

                  var loggedInDom = zteLoggedIn || (!passVisible && !isVis(loginWin) && (
                    huaweiLoggedIn || (submitted && (ticks - submitTick) > 6 && hasSessionEvidence)
                  ));

                  if (loggedInDom) {
                    var menuNames = [];
                    try {
                      if (typeof menuTreeObj !== 'undefined' && menuTreeObj) {
                        var walk = function(o, depth) {
                          if (!o || typeof o !== 'object' || depth > 4 || menuNames.length > 40) return;
                          for (var k in o) {
                            if (!Object.prototype.hasOwnProperty.call(o, k)) continue;
                            if (/^[a-zA-Z][a-zA-Z0-9_]{3,32}$/.test(k) && menuNames.indexOf(k) === -1) {
                              menuNames.push(k);
                            }
                            if (typeof o[k] === 'object') walk(o[k], depth + 1);
                          }
                        };
                        walk(menuTreeObj, 0);
                      }
                    } catch(_) {}
                    send('ok', 'Logged in via router WebView', 'sub=' + submitted + ' | menus=' + menuNames.slice(0, 20).join(','));
                    return;
                  }

                  if (forceBtn && isVis(forceBtn)) {
                    forceBtn.click();
                    return;
                  }

                  if (submitted && errText.length > 0) {
                    var low = errText.toLowerCase();
                    if (low.indexOf('minute') !== -1 || low.indexOf('lock') !== -1 || low.indexOf('wait') !== -1 || low.indexOf('second') !== -1) {
                      send('locked', errText);
                      return;
                    }
                    if (low.indexOf('already') !== -1 || low.indexOf('another') !== -1 || low.indexOf('logged in') !== -1 || low.indexOf('maximum') !== -1) {
                      send('session_busy', errText);
                      return;
                    }
                    if (low.indexOf('incorrect') !== -1 || low.indexOf('wrong') !== -1 || low.indexOf('invalid') !== -1 || low.indexOf('error') !== -1 || low.indexOf('fail') !== -1 || errText.length > 2) {
                      send('bad_credentials', errText);
                      return;
                    }
                  }

                  if (!submitted && userEl && passEl && btnEl && passVisible) {
                    setVal(userEl, username);
                    setVal(passEl, password);
                    submitted = true;
                    submitTick = ticks;
                    setTimeout(function() {
                      try { btnEl.click(); } catch(_) {}
                    }, 200);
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

            override fun onReceivedError(
                view: WebView?,
                request: android.webkit.WebResourceRequest?,
                error: android.webkit.WebResourceError?,
            ) {
                super.onReceivedError(view, request, error)
                if (request?.isForMainFrame == true && !finished.get()) {
                    cleanupAndReply(
                        mapOf(
                            "status" to "error",
                            "message" to "WebView network error: ${error?.description ?: "unreachable"}",
                            "debug" to (request.url?.toString() ?: baseUrl),
                        ),
                    )
                }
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
            val fallbackReply = Runnable {
                cleanupAndReply(
                    mapOf(
                        "status" to "timeout",
                        "message" to "WebView login timed out (${timeoutMs}ms)",
                        "debug" to (webView.url ?: baseUrl),
                    ),
                )
            }
            mainHandler.postDelayed(fallbackReply, 450L)
            try {
                webView.evaluateJavascript(
                    """(function(){
                        try {
                          var ids = [];
                          var all = document.querySelectorAll('[id]');
                          for (var i = 0; i < all.length && ids.length < 12; i++) {
                            if (all[i].id) ids.push(all[i].id);
                          }
                          var inps = [];
                          var inpEls = document.querySelectorAll('input,button');
                          for (var j = 0; j < inpEls.length && inps.length < 8; j++) {
                            inps.push((inpEls[j].id || inpEls[j].name || inpEls[j].type || inpEls[j].tagName));
                          }
                          var txt = (document.body && document.body.innerText ? document.body.innerText : '').replace(/\s+/g, ' ').trim().slice(0, 140);
                          return location.href + ' | title=' + document.title + ' | inps=' + inps.join(',') + ' | ids=' + ids.join(',') + ' | text=' + txt;
                        } catch(e) { return location.href; }
                    })();""",
                ) { rawSnap ->
                    mainHandler.removeCallbacks(fallbackReply)
                    val cleaned = rawSnap
                        ?.trim()
                        ?.removeSurrounding("\"")
                        ?.replace("\\\"", "\"")
                        ?.replace("\\n", " ")
                        ?.takeIf { it.isNotEmpty() && it != "null" }
                        ?: (webView.url ?: baseUrl)
                    cleanupAndReply(
                        mapOf(
                            "status" to "timeout",
                            "message" to "WebView login timed out (${timeoutMs}ms)",
                            "debug" to cleaned,
                        ),
                    )
                }
            } catch (_: Throwable) {
                mainHandler.removeCallbacks(fallbackReply)
                cleanupAndReply(
                    mapOf(
                        "status" to "timeout",
                        "message" to "WebView login timed out (${timeoutMs}ms)",
                        "debug" to (webView.url ?: baseUrl),
                    ),
                )
            }
        }
        mainHandler.postDelayed(timeoutRunnable!!, timeoutMs.toLong())

        root?.addView(webView, ViewGroup.LayoutParams(800, 1200))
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
            var idx = 0
            while (true) {
                val key = conn.getHeaderFieldKey(idx)
                val value = conn.getHeaderField(idx)
                if (key == null && value == null) {
                    if (idx == 0) {
                        idx++
                        continue
                    }
                    break
                }
                if (key != null && value != null) {
                    when {
                        key.equals("Set-Cookie", ignoreCase = true) -> setCookies.add(value)
                        key.equals("Location", ignoreCase = true) -> location = value
                        key.equals("csrf_param", ignoreCase = true) -> headerCsrfParam = value
                        key.equals("csrf_token", ignoreCase = true) -> headerCsrfToken = value
                    }
                }
                idx++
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
