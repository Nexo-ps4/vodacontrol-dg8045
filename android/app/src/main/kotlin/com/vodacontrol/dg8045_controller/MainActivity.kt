package com.vodacontrol.dg8045_controller

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.HttpURLConnection
import java.net.InetAddress
import java.net.Socket
import java.net.URL
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.util.concurrent.Executors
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
                if (call.method == "request") {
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
                } else {
                    result.notImplemented()
                }
            }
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
