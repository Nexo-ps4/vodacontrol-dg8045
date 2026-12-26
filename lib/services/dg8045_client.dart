import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../models/router_models.dart';
import 'router_client.dart';

/// Real HTTP/HTTPS API client for Huawei Home Gateway VDSL routers:
/// Huawei DG8045 (Vodafone Egypt / WE), HG630 V2, and HG633.
/// Supports both Huawei SCRAM-SHA-256 (`/api/system/user_login_nonce` +
/// `/api/system/user_login_proof`) and legacy SHA-256+Base64 (`/api/system/user_login`).
class Dg8045Client implements RouterClient {
  static const MethodChannel _nativeChannel =
      MethodChannel('com.vodacontrol.dg8045/http');

  static const String _adminPage = '/html/advance.html';
  static const String _macFilterPath = '/api/ntwk/macfilter';
  static const String _rulePrefix = 'vc-';
  static const List<int> _csrfErrorCodes = [1, 1001, 9007];
  static const List<String> _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const Map<String, String> _cipherField = {
    'None': '',
    'WPA': 'WpaEncryptionMode',
    '11i': 'IEEEiEncryptionMode',
    'WPAand11i': 'MixedEncryptionModes',
  };

  final HttpClient _http;
  final bool preferNativeAndroid;
  final Map<String, String> _cookies = {};
  final List<ApiLogEntry> _logs = [];

  String _baseUrl = 'http://192.168.1.1';
  String _csrfParam = '';
  String _csrfToken = '';
  RouterCredentials? _credentials;

  Dg8045Client({HttpClient? httpClient, this.preferNativeAndroid = true})
      : _http = httpClient ?? _createHttpClient();

  static HttpClient _createHttpClient() {
    final client = HttpClient();
    client.connectionTimeout = const Duration(seconds: 12);
    // Huawei routers often serve HTTPS on 192.168.1.1 with a self-signed cert.
    client.badCertificateCallback =
        (X509Certificate cert, String host, int port) => true;
    return client;
  }

  @override
  bool get isDemo => false;

  @override
  String get activeBaseUrl => _baseUrl;

  @override
  List<ApiLogEntry> get logs => List.unmodifiable(_logs);

  @override
  void clearLogs() => _logs.clear();

  @override
  void dispose() {
    _http.close(force: true);
  }

  void _log(
    String method,
    String path,
    String summary, {
    int? statusCode,
    bool isError = false,
  }) {
    _logs.insert(
      0,
      ApiLogEntry(
        timestamp: DateTime.now(),
        method: method,
        path: path,
        statusCode: statusCode,
        summary: summary,
        isError: isError,
      ),
    );
    if (_logs.length > 80) {
      _logs.removeLast();
    }
  }

  // ---- Pure crypto & parsing helpers (public static for unit testing)

  /// Legacy Huawei login hash (Variant A):
  /// sha256(username + base64(utf8(sha256_hex(password))) + csrf_param + csrf_token)
  static String computeLoginHash({
    required String username,
    required String password,
    required String csrfParam,
    required String csrfToken,
  }) {
    final innerHex = sha256.convert(utf8.encode(password)).toString();
    final encoded = base64Encode(utf8.encode(innerHex));
    final combined = '$username$encoded$csrfParam$csrfToken';
    return sha256.convert(utf8.encode(combined)).toString();
  }

  /// Legacy Huawei login hash (Variant B — raw SHA-256 bytes base64-encoded):
  /// sha256(username + base64(sha256_bytes(password)) + csrf_param + csrf_token)
  static String computeLoginHashRawBytes({
    required String username,
    required String password,
    required String csrfParam,
    required String csrfToken,
  }) {
    final innerBytes = sha256.convert(utf8.encode(password)).bytes;
    final encoded = base64Encode(innerBytes);
    final combined = '$username$encoded$csrfParam$csrfToken';
    return sha256.convert(utf8.encode(combined)).toString();
  }

  static Uint8List hexDecode(String hex) {
    final clean = hex.trim();
    if (clean.length.isOdd || !RegExp(r'^[0-9a-fA-F]+$').hasMatch(clean)) {
      return Uint8List.fromList(utf8.encode(clean));
    }
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  static String hexEncode(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static String _randomHexNonce(int byteLen) {
    final rng = Random.secure();
    final bytes = List<int>.generate(byteLen, (_) => rng.nextInt(256));
    return hexEncode(bytes);
  }

  /// Derives a 32-byte key using PBKDF2-HMAC-SHA256.
  static Uint8List pbkdf2Sha256(
    List<int> password,
    List<int> salt,
    int iterations,
  ) {
    final iters = iterations > 0 ? iterations : 100;
    final hmac = Hmac(sha256, password);
    final initial = <int>[...salt, 0, 0, 0, 1];
    var u = hmac.convert(initial).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iters; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  /// Computes Huawei's SCRAM-SHA-256 client proof (with Huawei's swapped HMAC key/data order).
  static String computeScramProof({
    required String password,
    required String saltHex,
    required int iterations,
    required String firstNonce,
    required String serverNonce,
  }) {
    final salt = hexDecode(saltHex);
    final salted = pbkdf2Sha256(utf8.encode(password), salt, iterations);

    // Huawei variant: HMAC-SHA256(key="Client Key", data=saltedPassword)
    final clientKey =
        Hmac(sha256, utf8.encode('Client Key')).convert(salted).bytes;
    final storedKey = sha256.convert(clientKey).bytes;

    final authMsg = '$firstNonce,$serverNonce,$serverNonce';
    // Huawei variant: HMAC-SHA256(key=authMsg, data=storedKey)
    final clientSig =
        Hmac(sha256, utf8.encode(authMsg)).convert(storedKey).bytes;

    final proof = Uint8List(clientKey.length);
    for (var i = 0; i < clientKey.length; i++) {
      proof[i] = clientKey[i] ^ clientSig[i];
    }
    return hexEncode(proof);
  }

  /// Unwraps Huawei's anti-JSON-hijacking prefix: `while(1); /*{...}*/`
  static dynamic unwrapJson(String rawText) {
    final trimmed = rawText.trim().replaceFirst('\uFEFF', '');
    if (trimmed.isEmpty) return <String, dynamic>{};
    String body = trimmed;
    if (body.startsWith('while(1);')) {
      final start = body.indexOf('/*');
      final end = body.lastIndexOf('*/');
      if (start != -1 && end > start + 2) {
        body = body.substring(start + 2, end).trim();
      }
    }
    return jsonDecode(body);
  }

  /// Extracts `<meta name="csrf_param" ...>` and `<meta name="csrf_token" ...>` from HTML.
  static ({String param, String token})? extractCsrfFromHtml(String html) {
    String? findMeta(String name) {
      final r1 = RegExp(
        '<meta[^>]+name=["\']$name["\'][^>]+content=["\']([^"\']+)["\']',
        caseSensitive: false,
      );
      final m1 = r1.firstMatch(html);
      if (m1 != null) return m1.group(1);

      final r2 = RegExp(
        '<meta[^>]+content=["\']([^"\']+)["\'][^>]+name=["\']$name["\']',
        caseSensitive: false,
      );
      return r2.firstMatch(html)?.group(1);
    }

    final param = findMeta('csrf_param');
    final token = findMeta('csrf_token');
    if (param == null || token == null || param.isEmpty || token.isEmpty) {
      return null;
    }
    return (param: param, token: token);
  }

  static String normalizeMac(String raw) {
    final hex = raw.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
    if (hex.length != 12) return raw.trim().toUpperCase();
    return List.generate(6, (i) => hex.substring(i * 2, i * 2 + 2)).join(':');
  }

  void _storeSetCookies(Iterable<String> rawSetCookies) {
    for (final header in rawSetCookies) {
      final firstPart = header.split(';').first.trim();
      final eq = firstPart.indexOf('=');
      if (eq > 0) {
        final k = firstPart.substring(0, eq).trim();
        final v = firstPart.substring(eq + 1).trim();
        if (v.isNotEmpty) _cookies[k] = v;
      }
    }
  }

  // ---- Low-level HTTP transport (Android Native Legacy-TLS + Dart fallback)

  Future<_TransportResult> _sendViaNativeOrDart({
    required Uri uri,
    required String method,
    required Map<String, String> headers,
    Uint8List? bodyBytes,
    required Duration timeout,
  }) async {
    if (preferNativeAndroid && Platform.isAndroid) {
      try {
        final raw = await _nativeChannel.invokeMethod<Map<dynamic, dynamic>>(
          'request',
          {
            'url': uri.toString(),
            'method': method,
            'headers': headers,
            'body': ?bodyBytes,
            'timeoutMs': timeout.inMilliseconds,
          },
        ).timeout(timeout + const Duration(seconds: 2));
        if (raw != null) {
          final status = (raw['statusCode'] as int?) ?? 0;
          final bytes = (raw['body'] as Uint8List?) ?? Uint8List(0);
          final cookies = (raw['setCookies'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const <String>[];
          final location = (raw['location'] as String?) ?? '';
          final hParam = (raw['csrfParam'] as String?) ?? '';
          final hToken = (raw['csrfToken'] as String?) ?? '';
          return _TransportResult(
            statusCode: status,
            bodyBytes: bytes,
            setCookies: cookies,
            location: location,
            csrfParam: hParam,
            csrfToken: hToken,
          );
        }
      } on MissingPluginException {
        // Fallback to dart:io HttpClient in tests / non-Android hosts
      } on PlatformException catch (e) {
        throw HttpException(e.message ?? e.code, uri: uri);
      }
    }

    final req = await _http.openUrl(method, uri).timeout(timeout);
    req.followRedirects = false;
    headers.forEach((k, v) => req.headers.set(k, v));
    req.headers.set(HttpHeaders.connectionHeader, 'close');
    if (bodyBytes != null) {
      req.contentLength = bodyBytes.length;
      req.add(bodyBytes);
    }

    final res = await req.close().timeout(timeout);
    final collected = <int>[];
    await for (final chunk in res.timeout(timeout)) {
      collected.addAll(chunk);
    }
    final rawSetCookies = <String>[
      ...?res.headers[HttpHeaders.setCookieHeader],
      ...res.cookies.map((c) => '${c.name}=${c.value}'),
    ];
    return _TransportResult(
      statusCode: res.statusCode,
      bodyBytes: Uint8List.fromList(collected),
      setCookies: rawSetCookies,
      location: res.headers.value(HttpHeaders.locationHeader) ?? '',
      csrfParam: res.headers.value('csrf_param') ?? '',
      csrfToken: res.headers.value('csrf_token') ?? '',
    );
  }

  Future<_HttpReply> _rawRequest(
    String method,
    String path, {
    String? body,
    String? contentType,
    Duration timeout = const Duration(seconds: 20),
    int redirectDepth = 0,
  }) async {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$_baseUrl$normalizedPath');
    final isApi = normalizedPath.startsWith('/api/');
    final isLoginApi = normalizedPath.startsWith('/api/system/user_login');

    final headers = <String, String>{
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      'Accept': isApi
          ? 'application/json, text/javascript, */*; q=0.01'
          : 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    };
    if (isApi) {
      headers['X-Requested-With'] = 'XMLHttpRequest';
      headers['_ResponseFormat'] = 'JSON';
      headers['Origin'] = _baseUrl;
      headers['Referer'] =
          isLoginApi ? '$_baseUrl/html/index.html' : '$_baseUrl$_adminPage';
    }
    if (_cookies.isNotEmpty) {
      headers['Cookie'] =
          _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
    }
    Uint8List? bodyBytes;
    if (body != null) {
      headers['Content-Type'] =
          contentType ?? 'application/json; charset=UTF-8';
      bodyBytes = Uint8List.fromList(utf8.encode(body));
    }

    try {
      final res = await _sendViaNativeOrDart(
        uri: uri,
        method: method,
        headers: headers,
        bodyBytes: bodyBytes,
        timeout: timeout,
      );
      _storeSetCookies(res.setCookies);
      if (res.csrfParam.isNotEmpty && res.csrfToken.isNotEmpty) {
        _csrfParam = res.csrfParam;
        _csrfToken = res.csrfToken;
      }
      final text = utf8.decode(res.bodyBytes, allowMalformed: true);

      // Follow HTTP 301/302/303/307 redirects on HTML pages (e.g. HTTP->HTTPS or / -> /html/index.html)
      if ((res.statusCode == 301 ||
              res.statusCode == 302 ||
              res.statusCode == 303 ||
              res.statusCode == 307) &&
          redirectDepth < 4 &&
          !isApi &&
          res.location.isNotEmpty) {
        final target = uri.resolve(res.location);
        _baseUrl =
            '${target.scheme}://${target.host}${target.hasPort ? ':${target.port}' : ''}';
        final nextPath = target.path.isEmpty
            ? '/'
            : '${target.path}${target.hasQuery ? '?${target.query}' : ''}';
        _log(method, normalizedPath, 'Redirect -> $target',
            statusCode: res.statusCode);
        return await _rawRequest(
          'GET',
          nextPath,
          timeout: timeout,
          redirectDepth: redirectDepth + 1,
        );
      }

      final preview = text.replaceAll(RegExp(r'\s+'), ' ').trim();
      _log(
        method,
        '$_baseUrl$normalizedPath',
        preview.length > 220 ? '${preview.substring(0, 220)}...' : preview,
        statusCode: res.statusCode,
        isError: res.statusCode >= 400,
      );
      return _HttpReply(statusCode: res.statusCode, text: text);
    } on SocketException catch (e) {
      _log(method, '$_baseUrl$normalizedPath', 'SocketException: ${e.message}',
          isError: true);
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn:
            'Cannot reach $_baseUrl (${e.message}). Make sure you are connected to router Wi-Fi.',
        messageAr:
            'تعذر الوصول للراوتر على $_baseUrl (${e.message}). تأكد من اتصالك بشبكة واي فاي الراوتر.',
      );
    } on TimeoutException {
      _log(method, '$_baseUrl$normalizedPath', 'Timeout', isError: true);
      throw const RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Router took too long to respond. Please try again.',
        messageAr: 'الراوتر لم يستجب في الوقت المحدد. حاول مرة أخرى.',
      );
    } on IOException catch (e) {
      _log(method, '$_baseUrl$normalizedPath', 'IOException: $e',
          isError: true);
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Connection error to $_baseUrl: $e',
        messageAr: 'خطأ في الاتصال بالراوتر ($_baseUrl): $e',
      );
    }
  }

  Future<void> _loadCsrf(
    String path, {
    Duration timeout = const Duration(seconds: 20),
  }) async {
    final pathsToTry = <String>[
      path,
      if (path != '/html/index.html') '/html/index.html',
      if (path != '/index.html') '/index.html',
    ];
    String lastSnippet = '';
    for (final p in pathsToTry) {
      final reply = await _rawRequest('GET', p, timeout: timeout);
      final extracted = extractCsrfFromHtml(reply.text);
      if (extracted != null) {
        _csrfParam = extracted.param;
        _csrfToken = extracted.token;
        return;
      }
      // Follow HTML meta-refresh or JS redirect if root page is a stub
      final metaRedirect = RegExp(
        r'''url\s*=\s*['"]?([^'">\s]+)''',
        caseSensitive: false,
      ).firstMatch(reply.text);
      if (metaRedirect != null) {
        final next = metaRedirect.group(1)!;
        if (next != p) {
          final r2 = await _rawRequest('GET', next, timeout: timeout);
          final ex2 = extractCsrfFromHtml(r2.text);
          if (ex2 != null) {
            _csrfParam = ex2.param;
            _csrfToken = ex2.token;
            return;
          }
        }
      }
      if (lastSnippet.isEmpty && reply.text.trim().isNotEmpty) {
        final cleaned = reply.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        lastSnippet = cleaned.length > 90 ? cleaned.substring(0, 90) : cleaned;
      }
    }
    throw RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          'Could not find Huawei DG8045 CSRF token at $_baseUrl. Response: $lastSnippet',
      messageAr:
          'تم الوصول للراوتر على $_baseUrl لكن لم يُعثر على رمز الأمان (CSRF). اضغط "تفاصيل التشخيص" لمراجعة الرد.',
    );
  }

  Future<({_HttpReply reply, Map<String, dynamic> json})> _exchange(
    String path,
    Map<String, dynamic> payload, {
    String? contentType,
  }) async {
    final bodyMap = <String, dynamic>{
      'csrf': {'csrf_param': _csrfParam, 'csrf_token': _csrfToken},
      ...payload,
    };
    final r = await _rawRequest(
      'POST',
      path,
      body: jsonEncode(bodyMap),
      contentType: contentType,
      timeout: const Duration(seconds: 30),
    );
    if (r.statusCode >= 400 || r.statusCode == 302) {
      return (reply: r, json: <String, dynamic>{});
    }
    Map<String, dynamic> map = <String, dynamic>{};
    try {
      final decoded = unwrapJson(r.text);
      if (decoded is Map<String, dynamic>) {
        map = decoded;
      }
    } catch (_) {}
    final p = _str(map['csrf_param']);
    final t = _str(map['csrf_token']);
    if (p.isNotEmpty && t.isNotEmpty) {
      _csrfParam = p;
      _csrfToken = t;
    }
    return (reply: r, json: map);
  }

  Future<_HttpReply> _withSession(
    String path,
    Future<_HttpReply> Function() send,
  ) async {
    if (_credentials == null) {
      throw const RouterException(
        code: RouterErrorCode.expired,
        messageEn: 'Not signed in to the router.',
        messageAr: 'أنت غير مسجل الدخول للراوتر.',
      );
    }
    bool isGone(_HttpReply r) =>
        r.statusCode == 302 ||
        r.statusCode == 401 ||
        r.statusCode == 403 ||
        r.statusCode == 404;

    var res = await send();
    if (isGone(res)) {
      final probe = await _rawRequest('GET', '/api/system/HostInfo');
      if (isGone(probe)) {
        await login(_credentials!);
        res = await send();
      }
    }
    if (res.statusCode >= 300) {
      throw RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'Router endpoint $path is not available (HTTP ${res.statusCode}).',
        messageAr: 'هذه الميزة غير مدعومة في إصدار السوفت وير الحالي ($path).',
      );
    }
    return res;
  }

  Future<dynamic> _getJson(String path) async {
    final r = await _withSession(path, () => _rawRequest('GET', path));
    try {
      return unwrapJson(r.text);
    } catch (_) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Unexpected response format from the router.',
        messageAr: 'استجابة غير متوقعة من الراوتر.',
      );
    }
  }

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> body, {
    String? contentType,
  }) async {
    Map<String, dynamic> lastJson = {};
    Future<_HttpReply> send() async {
      final ex = await _exchange(path, body, contentType: contentType);
      lastJson = ex.json;
      return ex.reply;
    }

    await _withSession(path, send);
    final errCode = _intVal(lastJson['errcode']) ?? 0;
    if (_csrfErrorCodes.contains(errCode)) {
      await _loadCsrf(_adminPage);
      await _withSession(path, send);
    }
    final finalCode = _intVal(lastJson['errcode']) ?? 0;
    if (finalCode != 0) {
      if (finalCode == 9004) {
        throw RouterException(
          code: RouterErrorCode.limitReached,
          messageEn:
              'Router rule limit reached. Remove a blocked device before adding another.',
          messageAr:
              'تم الوصول للحد الأقصى لقواعد الحظر في الراوتر. قم بفك حظر جهاز أولاً.',
          rawErrorCode: finalCode,
        );
      }
      throw RouterException(
        code: RouterErrorCode.rejected,
        messageEn: 'The router rejected this change (code $finalCode).',
        messageAr: 'رفض الراوتر حفظ هذا التعديل (كود $finalCode).',
        rawErrorCode: finalCode,
      );
    }
    return lastJson;
  }

  // ---- Authentication (Auto-detects Huawei SCRAM-SHA-256 and Legacy SHA-256+Base64)

  void _throwLoginRejection(Map<String, dynamic> reply) {
    final category = _str(reply['errorCategory']);
    final err = _intVal(reply['err']) ?? _intVal(reply['errcode']) ?? 0;
    final retrySec = _intVal(reply['retryTime']) ?? 0;

    if (category.startsWith('Three_time_err') ||
        category.toLowerCase().contains('lock') ||
        retrySec > 0 ||
        err == 3) {
      final mins = _intVal(reply['waitTime']) ??
          (retrySec > 0 ? ((retrySec + 59) ~/ 60) : 1);
      throw RouterException(
        code: RouterErrorCode.locked,
        messageEn:
            'Too many wrong login attempts. Router is locked for $mins minute(s).',
        messageAr:
            'تم إدخال كلمة المرور خطأ عدة مرات. الراوتر مقفول مؤقتاً لمدة $mins دقيقة.',
        waitSeconds: retrySec > 0 ? retrySec : mins * 60,
      );
    }
    if (category == 'Duplicate_login' ||
        category == 'Too_Many_user' ||
        category == 'Two_user') {
      throw const RouterException(
        code: RouterErrorCode.sessionBusy,
        messageEn:
            'Another admin session is currently active on the router. Log out from the browser or wait 1 minute.',
        messageAr:
            'يوجد مستخدم آخر مسجل الدخول حالياً على صفحة الراوتر. أغلق الصفحة من المتصفح أو انتظر دقيقة.',
      );
    }
    throw RouterException(
      code: RouterErrorCode.badCredentials,
      messageEn:
          'Wrong username or password (code=${category.isNotEmpty ? category : err}). Check credentials & diagnostics.',
      messageAr:
          'اسم المستخدم أو كلمة المرور غير صحيحة (${category.isNotEmpty ? category : "err=$err"}). راجع البيانات أو تفاصيل التشخيص.',
    );
  }

  /// Attempts Huawei SCRAM-SHA-256 login. Returns true if logged in,
  /// false if this firmware does not support `/api/system/user_login_nonce`.
  Future<bool> _tryScramLogin(RouterCredentials credentials) async {
    final firstNonce = _randomHexNonce(32);
    final nonceEx = await _exchange('/api/system/user_login_nonce', {
      'data': {
        'username': credentials.username,
        'firstnonce': firstNonce,
      },
    });
    if (nonceEx.reply.statusCode != 200) return false;

    final nr = nonceEx.json;
    final serverNonce = _str(nr['servernonce']);
    final salt = _str(nr['salt']);
    if (serverNonce.isEmpty || salt.isEmpty) {
      // Check if router explicitly rejected (e.g. locked / duplicate)
      final cat = _str(nr['errorCategory']);
      if (cat.isNotEmpty && cat != 'ok') {
        _throwLoginRejection(nr);
      }
      return false;
    }

    final iterations = _intVal(nr['iterations']) ?? 100;
    final proof = computeScramProof(
      password: credentials.password,
      saltHex: salt,
      iterations: iterations,
      firstNonce: firstNonce,
      serverNonce: serverNonce,
    );

    final proofEx = await _exchange('/api/system/user_login_proof', {
      'data': {
        'clientproof': proof,
        'finalnonce': serverNonce,
      },
    });
    final pr = proofEx.json;
    final err = _intVal(pr['err']) ?? _intVal(pr['errcode']) ?? 0;
    final cat = _str(pr['errorCategory']);
    final ok = proofEx.reply.statusCode == 200 &&
        err == 0 &&
        (cat.isEmpty || cat == 'ok');
    if (!ok) {
      _throwLoginRejection(pr);
    }
    return true;
  }

  Future<bool> _tryWebViewLogin(RouterCredentials credentials) async {
    if (!preferNativeAndroid || !Platform.isAndroid) return false;
    try {
      final raw = await _nativeChannel.invokeMethod<Map<dynamic, dynamic>>(
        'webViewLogin',
        {
          'baseUrl': _baseUrl,
          'username': credentials.username,
          'password': credentials.password,
          'timeoutMs': 20000,
        },
      );
      if (raw == null) return false;
      final status = _str(raw['status']);
      final msg = _str(raw['message']);
      final cookieStr = _str(raw['cookie']);
      final param = _str(raw['csrfParam']);
      final token = _str(raw['csrfToken']);
      final debug = _str(raw['debug']);

      _log(
        'WEBVIEW',
        _baseUrl,
        'status=$status msg=$msg cookieLen=${cookieStr.length} csrf=${param.isNotEmpty} debug=$debug',
        statusCode: status == 'ok' ? 200 : 400,
        isError: status != 'ok',
      );

      if (status == 'ok') {
        if (cookieStr.isNotEmpty) {
          for (final pair in cookieStr.split(';')) {
            final trimmed = pair.trim();
            final eq = trimmed.indexOf('=');
            if (eq > 0) {
              _cookies[trimmed.substring(0, eq).trim()] =
                  trimmed.substring(eq + 1).trim();
            }
          }
        }
        if (param.isNotEmpty && token.isNotEmpty) {
          _csrfParam = param;
          _csrfToken = token;
        }
        return _cookies.isNotEmpty;
      }

      if (status == 'locked') {
        throw RouterException(
          code: RouterErrorCode.locked,
          messageEn: msg.isNotEmpty
              ? msg
              : 'Router login is temporarily locked. Wait 1 minute.',
          messageAr:
              'الراوتر مقفول مؤقتاً بسبب محاولات دخول سابقة. انتظر دقيقة وحاول مجدداً ($msg).',
        );
      }
      if (status == 'session_busy') {
        throw const RouterException(
          code: RouterErrorCode.sessionBusy,
          messageEn:
              'Another admin session is currently active on the router. Log out from the browser or wait 1 minute.',
          messageAr:
              'يوجد مستخدم آخر مسجل الدخول حالياً على صفحة الراوتر. أغلق الصفحة من المتصفح أو انتظر دقيقة.',
        );
      }
      if (status == 'bad_credentials') {
        throw RouterException(
          code: RouterErrorCode.badCredentials,
          messageEn: 'Router rejected login: $msg',
          messageAr: 'رفض الراوتر بيانات الدخول: $msg',
        );
      }
      return false;
    } on MissingPluginException {
      return false;
    } on RouterException {
      rethrow;
    } catch (e) {
      _log('WEBVIEW', _baseUrl, 'Fallback due to: $e', isError: true);
      return false;
    }
  }

  @override
  Future<void> login(RouterCredentials credentials) async {
    _credentials = null;
    _cookies.clear();

    final clean = credentials.cleanHost;
    // Try HTTPS first (Vodafone DG8045 listens on 443 and drops port 80), then HTTP.
    final candidates = clean.startsWith('http://') || clean.startsWith('https://')
        ? [clean]
        : ['https://$clean', 'http://$clean'];

    Object? lastErr;
    for (final base in candidates) {
      _baseUrl = base;
      try {
        await _loadCsrf('/', timeout: const Duration(seconds: 6));
        lastErr = null;
        break;
      } catch (e) {
        lastErr = e;
      }
    }
    if (lastErr != null) {
      if (lastErr is RouterException) throw lastErr;
      _log('LOGIN', _baseUrl, 'Unexpected error: $lastErr', isError: true);
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Unable to reach router at $_baseUrl: $lastErr',
        messageAr: 'تعذر الاتصال بالراوتر على $_baseUrl ($lastErr).',
      );
    }

    // 1. On Android, execute the router's own JS login via hidden WebView
    //    (100% compatible with any Vodafone Egypt DG8045 password hash variant).
    final webViewOk = await _tryWebViewLogin(credentials);
    if (webViewOk) {
      _credentials = credentials;
      try {
        await _loadCsrf(_adminPage);
      } catch (_) {}
      return;
    }

    // 2. Fallback: Huawei SCRAM-SHA-256 (newer non-Atp firmwares)
    final scramLoggedIn = await _tryScramLogin(credentials);
    if (scramLoggedIn) {
      _credentials = credentials;
      try {
        await _loadCsrf(_adminPage);
      } catch (_) {}
      return;
    }

    // 3. Fallback: Legacy Huawei SHA-256 + Base64 (/api/system/user_login)
    await _loadCsrf('/');
    final hashBuilders = [computeLoginHash, computeLoginHashRawBytes];
    Map<String, dynamic> reply = {};
    bool loggedIn = false;

    for (var v = 0; v < hashBuilders.length; v++) {
      for (var attempt = 0; attempt < 2; attempt++) {
        final hash = hashBuilders[v](
          username: credentials.username,
          password: credentials.password,
          csrfParam: _csrfParam,
          csrfToken: _csrfToken,
        );
        final ex = await _exchange('/api/system/user_login', {
          'data': {
            'UserName': credentials.username,
            'Password': hash,
          },
        });
        reply = ex.json;
        final category = _str(reply['errorCategory']);
        final errCode = _intVal(reply['errcode']) ?? 0;
        if (category == 'ok' ||
            (ex.reply.statusCode == 200 &&
                category.isEmpty &&
                errCode == 0 &&
                reply.isNotEmpty)) {
          loggedIn = true;
          break;
        }
        if (category.isNotEmpty || !_csrfErrorCodes.contains(errCode)) {
          break;
        }
        await _loadCsrf('/');
      }
      if (loggedIn) break;
      final cat = _str(reply['errorCategory']);
      // Only try Variant B if Variant A specifically reported wrong password
      if (cat != 'user_pass_err') break;
      if (v + 1 < hashBuilders.length) {
        await _loadCsrf('/');
      }
    }

    if (!loggedIn) {
      _throwLoginRejection(reply);
    }

    _credentials = credentials;
    // Refresh admin page CSRF token if available (non-fatal if login token suffices)
    try {
      await _loadCsrf(_adminPage);
    } catch (_) {}
  }

  @override
  Future<void> logout() async {
    if (_credentials == null) return;
    _credentials = null;
    try {
      await _exchange('/api/system/user_logout', {});
    } catch (_) {}
    _cookies.clear();
  }

  // ---- Data Fetchers

  @override
  Future<RouterSnapshot> fetchAll() async {
    final info = await _fetchDeviceInfo();
    final dsl = await _fetchDslStats();
    final wan = await _fetchWanInfo();
    final devices = await _fetchDevices();
    final wifi = await _fetchWifiNetworks();
    final dns = await _fetchDnsConfig();

    final has5g = wifi.any((w) => w.band == '5');
    var r24 = wifi
        .where((w) => w.band != '5')
        .map((w) => w.radioEnabled)
        .firstOrNull ??
        true;
    var r5 = wifi
        .where((w) => w.band == '5')
        .map((w) => w.radioEnabled)
        .firstOrNull ??
        false;

    try {
      final radioList = _asList(await _getJson('/api/ntwk/wlanradio'));
      if (radioList.isNotEmpty) {
        final r = radioList.first;
        if (r.containsKey('Enable2G')) r24 = _boolVal(r['Enable2G']);
        if (r.containsKey('Enable5G')) r5 = _boolVal(r['Enable5G']);
      }
    } catch (_) {}

    final parentalRules = <ParentalRule>[];
    List<AccessRule> rules = const [];
    try {
      rules = await _fetchRules();
    } catch (_) {}
    for (final r in rules) {
      if (r.macs.isEmpty) continue;
      final fromParts = r.dailyFrom.split(':');
      final toParts = r.dailyTo.split(':');
      parentalRules.add(ParentalRule(
        id: r.id,
        name: r.name.isEmpty ? 'Schedule' : r.name,
        mac: r.macs.first,
        enabled: r.enabled,
        mode: ParentalFilterMode.blockInternet,
        weekMask: 127,
        startHour: int.tryParse(fromParts.first) ?? 0,
        startMin: fromParts.length > 1 ? (int.tryParse(fromParts[1]) ?? 0) : 0,
        endHour: int.tryParse(toParts.first) ?? 23,
        endMin: toParts.length > 1 ? (int.tryParse(toParts[1]) ?? 59) : 59,
      ));
    }

    return RouterSnapshot(
      info: info,
      dsl: dsl,
      wan: wan,
      devices: devices,
      wifiNetworks: wifi,
      dns: dns,
      parentalControls: ParentalControlsState(
        rules: parentalRules,
        supported: true,
      ),
      has5Ghz: has5g,
      radio24Enabled: r24,
      radio5Enabled: r5,
      fetchedAt: DateTime.now(),
    );
  }

  Future<RouterInfo> _fetchDeviceInfo() async {
    final list = _asList(await _getJson('/api/system/deviceinfo'));
    final d = list.isNotEmpty ? list.first : <String, dynamic>{};

    int? memPct;
    try {
      final procList = _asList(await _getJson('/api/system/process'));
      if (procList.isNotEmpty) {
        final total = _doubleVal(procList.first['Memtotal']);
        final used = _doubleVal(procList.first['Memused']);
        if (total != null && total > 0 && used != null) {
          memPct = ((used / total) * 100).round().clamp(0, 100);
        }
      }
    } catch (_) {}

    double? tempC;
    try {
      final temps = _asList(await _getJson('/api/system/temperature'));
      if (temps.isNotEmpty) {
        final cpu = temps.firstWhere(
          (t) => _str(t['TempName']).toUpperCase() == 'CPU',
          orElse: () => temps.first,
        );
        tempC = _doubleVal(cpu['Temperature']);
      }
    } catch (_) {}

    return RouterInfo(
      model: _str(d['DeviceName']).isNotEmpty
          ? _str(d['DeviceName'])
          : 'Huawei DG8045',
      serialNumber: _str(d['SerialNumber']),
      softwareVersion: _str(d['SoftwareVersion']),
      hardwareVersion: _str(d['HardwareVersion']),
      uptimeSeconds: _intVal(d['UpTime']) ?? 0,
      memoryPercent: memPct,
      cpuTempC: tempC,
    );
  }

  Future<DslStats> _fetchDslStats() async {
    try {
      final list = _asList(await _getJson('/api/ntwk/dslinfo'));
      final d = list.isNotEmpty ? list.first : <String, dynamic>{};
      final status = _str(d['Status']);
      return DslStats(
        isUp: status.toLowerCase() == 'up',
        status: status.isEmpty ? 'Down' : status,
        modulation: _str(d['Modulation']),
        downCurrKbps: _doubleVal(d['DownCurrRate']) ?? 0,
        upCurrKbps: _doubleVal(d['UpCurrRate']) ?? 0,
        downMaxKbps: _doubleVal(d['DownstreamMaxBitRate']) ?? 0,
        upMaxKbps: _doubleVal(d['UpstreamMaxBitRate']) ?? 0,
        downSnrDb: _doubleVal(d['DownMargin']),
        upSnrDb: _doubleVal(d['UpMargin']),
        downAttenuationDb: _doubleVal(d['DownAttenuation']),
        upAttenuationDb: _doubleVal(d['UpAttenuation']),
      );
    } catch (_) {
      return const DslStats();
    }
  }

  Future<Map<String, dynamic>?> _fetchBestWanRaw() async {
    try {
      final all = _asList(await _getJson('/api/ntwk/wan'))
          .where((w) => _str(w['ID']).isNotEmpty)
          .toList();
      if (all.isEmpty) return null;
      int score(Map<String, dynamic> w) =>
          (_str(w['ConnectionStatus']) == 'Connected' ? 4 : 0) +
          (_str(w['ServiceList']).toUpperCase().contains('INTERNET') ? 2 : 0) +
          (_boolVal(w['IsDefault']) ? 1 : 0);
      all.sort((a, b) => score(b).compareTo(score(a)));
      return all.first;
    } catch (_) {
      return null;
    }
  }

  Future<WanInfo> _fetchWanInfo() async {
    final w = await _fetchBestWanRaw();
    if (w == null) return const WanInfo();
    final dnsStr = _str(w['IPv4DnsServers']);
    return WanInfo(
      id: _str(w['ID']),
      connected: _str(w['ConnectionStatus']) == 'Connected',
      connectionType: _str(w['ConnectionType']),
      ipv4Address: _str(w['IPv4Addr']),
      gateway: _str(w['IPv4Gateway']),
      dnsServers: dnsStr
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList(),
      username: _str(w['Username']),
    );
  }

  Future<List<AccessRule>> _fetchRules() async {
    try {
      final raw = _asList(await _getJson(_macFilterPath));
      return raw
          .where((r) => _str(r['ID']).isNotEmpty)
          .map((r) => AccessRule(
                id: _str(r['ID']),
                name: _str(r['RuleName']),
                enabled: _boolVal(r['Enable']),
                macs: _asList(r['Devices'])
                    .map((d) => normalizeMac(_str(d['MACAddress'])))
                    .where((m) => m.isNotEmpty)
                    .toList(),
                dailyFrom: _str(r['DailyFrom']).isNotEmpty
                    ? _str(r['DailyFrom'])
                    : '04:00',
                dailyTo: _str(r['DailyTo']).isNotEmpty
                    ? _str(r['DailyTo'])
                    : '04:01',
              ))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<ConnectedDevice>> _fetchDevices() async {
    final hosts = _asList(await _getJson('/api/system/HostInfo'));
    final rules = await _fetchRules();
    final blockedMap = <String, AccessRule>{};
    for (final r in rules) {
      if (r.enabled) {
        for (final m in r.macs) {
          blockedMap[m] = r;
        }
      }
    }

    final map = <String, ConnectedDevice>{};
    for (final h in hosts) {
      final rawMac = _str(h['MACAddress']);
      if (rawMac.isEmpty) continue;
      final mac = normalizeMac(rawMac);
      final existing = map[mac];
      final online = _boolVal(h['Active46'] ?? h['Active']);
      if (existing != null && existing.online && !online) continue;

      final iface = _str(h['Layer2Interface']);
      String band = 'unknown';
      if (iface.toUpperCase().startsWith('LAN') ||
          iface.toLowerCase().contains('eth')) {
        band = 'lan';
      } else {
        final ssidMatch = RegExp(r'^SSID(\d+)', caseSensitive: false)
            .firstMatch(iface);
        if (ssidMatch != null) {
          final n = int.tryParse(ssidMatch.group(1)!) ?? 1;
          band = n >= 5 ? '5' : '2.4';
        } else if (iface.toLowerCase().contains('wlan') ||
            iface.toLowerCase().contains('wifi')) {
          band = '2.4';
        }
      }

      final rule = blockedMap[mac];
      final schedule = rule != null && !rule.isFullBlock
          ? '${rule.dailyFrom} - ${rule.dailyTo}'
          : null;

      final actualName = _str(h['ActualName']);
      final hostName = _str(h['HostName']);
      final rssi = _intVal(h['Rssi']);

      map[mac] = ConnectedDevice(
        mac: mac,
        ip: _str(h['IPAddress']),
        hostname: actualName.isNotEmpty ? actualName : hostName,
        online: online,
        blocked: rule != null,
        band: band,
        rssiDbm: (online && rssi != null && rssi != 0) ? rssi : null,
        blockSchedule: schedule,
      );
    }

    // Also include manually blocked MACs not currently in HostInfo
    for (final entry in blockedMap.entries) {
      if (!map.containsKey(entry.key)) {
        final rule = entry.value;
        map[entry.key] = ConnectedDevice(
          mac: entry.key,
          ip: '-',
          hostname: rule.name.replaceFirst(_rulePrefix, ''),
          online: false,
          blocked: true,
          band: 'unknown',
          blockSchedule:
              rule.isFullBlock ? null : '${rule.dailyFrom} - ${rule.dailyTo}',
        );
      }
    }

    final result = map.values.toList();
    result.sort((a, b) {
      if (a.online != b.online) return a.online ? -1 : 1;
      if (a.blocked != b.blocked) return a.blocked ? -1 : 1;
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });
    return result;
  }

  Future<List<Map<String, dynamic>>> _fetchWlanRaw() async {
    return _asList(await _getJson('/api/ntwk/WlanBasic'))
        .where((w) => _str(w['ID']).isNotEmpty)
        .toList();
  }

  Future<List<WifiSsidConfig>> _fetchWifiNetworks() async {
    final all = await _fetchWlanRaw();
    return all.map((w) {
      final is5g = _str(w['FrequencyBand']) == '5GHz';
      final key = _str(w['WpaPreSharedKey']);
      final masked = RegExp(r'^\*+$').hasMatch(key);
      final beacon = _str(w['BeaconType']);
      return WifiSsidConfig(
        id: _str(w['ID']),
        band: is5g ? '5' : '2.4',
        ssid: _str(w['WifiSsid']).isNotEmpty
            ? _str(w['WifiSsid'])
            : _str(w['SSID']),
        radioEnabled: w.containsKey('WifiEnable')
            ? _boolVal(w['WifiEnable'])
            : true,
        ssidEnabled: w.containsKey('WifiSsidEnable')
            ? _boolVal(w['WifiSsidEnable'])
            : _boolVal(w['Enable'] ?? true),
        hidden: _boolVal(w['WifiHideBroadcast']),
        password: masked ? '' : key,
        passwordMasked: masked,
        security: beacon.isEmpty ? 'WPAand11i' : beacon,
        isolate: _boolVal(w['X_WlanIsolateControl']),
        channel: _intVal(w['Channel']) ?? 0,
        width: _str(w['X_Wlan11NBWControl']).isNotEmpty
            ? _str(w['X_Wlan11NBWControl'])
            : '20_40',
        powerPct: _intVal(w['TransmitPower']) ?? 100,
        standard: _str(w['WlanStandard']).isNotEmpty
            ? _str(w['WlanStandard'])
            : 'b/g/n',
        maxBitRate: _str(w['MaxBitRate']),
        country: _str(w['RegulatoryDomain']).isEmpty ||
                _str(w['RegulatoryDomain']) == 'Other'
            ? 'EG'
            : _str(w['RegulatoryDomain']),
        wmm: w.containsKey('WMMEnable') ? _boolVal(w['WMMEnable']) : true,
        maxClients: _intVal(w['MaxAssociateNum'] ?? w['X_AssociateDeviceNum']),
        raw: w,
      );
    }).toList();
  }

  Future<DnsConfig> _fetchDnsConfig() async {
    try {
      final raw = _asList(await _getJson('/api/ntwk/lan_server'));
      if (raw.isNotEmpty) {
        final d = raw.first;
        return DnsConfig(
          primaryDns: _str(d['DNSServerone']),
          secondaryDns: _str(d['DNSServertwo']),
          dhcpEnabled:
              d.containsKey('ServerEnable') ? _boolVal(d['ServerEnable']) : true,
          startIp: _str(d['MinAddress']).isNotEmpty
              ? _str(d['MinAddress'])
              : '192.168.1.2',
          endIp: _str(d['MaxAddress']).isNotEmpty
              ? _str(d['MaxAddress'])
              : '192.168.1.254',
          routerLanIp: _str(d['IPAddress']).isNotEmpty
              ? _str(d['IPAddress'])
              : '192.168.1.1',
          raw: d,
          endpointUsed: '/api/ntwk/lan_server',
        );
      }
    } catch (_) {}

    try {
      final raw = _asList(await _getJson('/api/ntwk/lan_host'));
      if (raw.isNotEmpty) {
        final d = raw.first;
        final parts = _str(d['DNSServers'])
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        return DnsConfig(
          primaryDns: parts.isNotEmpty ? parts[0] : '',
          secondaryDns: parts.length > 1 ? parts[1] : '',
          dhcpEnabled: true,
          raw: d,
          endpointUsed: '/api/ntwk/lan_host',
        );
      }
    } catch (_) {}

    return const DnsConfig();
  }

  // ---- Control Actions

  @override
  Future<void> setDeviceBlocked(
    String rawMac,
    bool blocked, {
    String allowedFrom = '04:00',
    String allowedTo = '04:01',
  }) async {
    final mac = normalizeMac(rawMac);
    final rules = await _fetchRules();
    final matching = rules.where((r) => r.macs.contains(mac)).toList();

    if (blocked) {
      final existing = matching.isNotEmpty ? matching.first : null;
      final data = <String, dynamic>{
        'ID': existing?.id ?? '',
        'RuleName': existing != null && existing.name.isNotEmpty
            ? existing.name
            : '$_rulePrefix${mac.replaceAll(':', '')}',
        'Enable': 1,
        'TimeMode': '1',
        'DailyFrom': allowedFrom,
        'DailyTo': allowedTo,
        'Devices': [
          {'MACAddress': mac}
        ],
      };
      for (final day in _days) {
        data['${day}From'] = allowedFrom;
        data['${day}To'] = allowedTo;
        data['${day}enable'] = true;
      }
      await _postJson(_macFilterPath, {
        'action': existing != null ? 'update' : 'create',
        'data': data,
      });
    } else {
      for (final r in matching) {
        await _postJson(_macFilterPath, {
          'action': 'delete',
          'data': {'ID': r.id},
        });
      }
    }
  }

  @override
  Future<void> updateWifiSsid({
    required String id,
    required String ssid,
    required bool hidden,
    required String security,
    required bool isolate,
    String? newPassword,
    bool? ssidEnabled,
  }) async {
    if (ssid.trim().isEmpty || ssid.length > 32) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'Wi-Fi name must be 1 to 32 characters.',
        messageAr: 'اسم شبكة الواي فاي يجب أن يكون بين 1 و 32 حرفاً.',
      );
    }
    if (security != 'None' &&
        newPassword != null &&
        newPassword.isNotEmpty &&
        (newPassword.length < 8 || newPassword.length > 63)) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'Wi-Fi password must be 8 to 63 characters.',
        messageAr: 'كلمة مرور الواي فاي يجب أن تكون بين 8 و 63 حرفاً.',
      );
    }

    final all = await _fetchWlanRaw();
    final targetIndex = all.indexWhere((x) => _str(x['ID']) == id);
    if (targetIndex == -1) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'Selected Wi-Fi network was not found.',
        messageAr: 'لم يتم العثور على شبكة الواي فاي المحددة.',
      );
    }

    // Huawei DG8045 saves all SSIDs together in a single AllSsidSettings payload.
    final payloadList = all.map((x) {
      final isMine = _str(x['ID']) == id;
      final beacon = isMine ? security : _str(x['BeaconType']);
      final isOpen = beacon == 'None' || beacon == 'Basic';
      final cipherKey = _cipherField[beacon] ?? 'MixedEncryptionModes';
      final existingEnc = x[cipherKey] ?? 'TKIPandAESEncryption';
      final isHidden = isMine ? hidden : _boolVal(x['WifiHideBroadcast']);

      final entry = <String, dynamic>{
        'ID': x['ID'],
        'ssid': isMine ? ssid : x['WifiSsid'],
        'ssidenable': isMine && ssidEnabled != null
            ? ssidEnabled
            : x['WifiSsidEnable'],
        'isolate': isMine ? isolate : x['X_WlanIsolateControl'],
        'advertisement': isHidden ? 0 : 1,
        'beacontype': isOpen ? 'Basic' : beacon,
        'wpakey': (isMine && newPassword != null && newPassword.isNotEmpty)
            ? newPassword
            : x['WpaPreSharedKey'],
      };
      if (isOpen) {
        entry['basicencmode'] = 'None';
      } else {
        entry['wpaencmode'] = existingEnc;
      }
      return entry;
    }).toList();

    await _postJson('/api/ntwk/WlanBasic', {
      'action': 'AllSsidSettings',
      'data': payloadList,
    });
  }

  @override
  Future<void> updateWifiRadioAndSpeed({
    required String id,
    required String speedRate,
    required int channel,
    required String width,
    required int powerPct,
  }) async {
    final all = await _fetchWlanRaw();
    final w = all.firstWhere(
      (x) => _str(x['ID']) == id,
      orElse: () => all.isNotEmpty ? all.first : <String, dynamic>{},
    );
    if (w.isEmpty) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Wi-Fi configuration not found.',
        messageAr: 'لم يتم العثور على إعدادات الواي فاي.',
      );
    }

    final is5g = _str(w['FrequencyBand']) == '5GHz';
    final countryRaw = _str(w['RegulatoryDomain']);
    final country =
        (countryRaw.isEmpty || countryRaw == 'Other') ? 'EG' : countryRaw;
    final wmm = w.containsKey('WMMEnable') ? _boolVal(w['WMMEnable']) : true;

    if (is5g) {
      final config5g = {
        'ID': w['ID'],
        'country': country,
        'power': powerPct,
        'mode': _str(w['WlanStandard']).isNotEmpty
            ? _str(w['WlanStandard'])
            : 'a/n/ac',
        'channel': channel,
        'wmm': wmm,
        'nbw': width,
      };
      try {
        await _postJson('/api/ntwk/WlanBasic', {
          'action': 'SendSettings',
          'data': {'config5g': config5g},
        });
      } on RouterException catch (e) {
        if (e.code != RouterErrorCode.unreachable) rethrow;
      }
      return;
    }

    final isDefault = speedRate == 'default' || speedRate == '0';
    final isBOnly = ['1', '2', '5.5', '11'].contains(speedRate);

    final Map<String, dynamic> config2g = isDefault
        ? {
            'ID': w['ID'],
            'country': country,
            'power': powerPct,
            'mode': 'b/g/n',
            'channel': channel,
            'wmm': wmm,
            'nmcs': w['X_Wlan11NHtMcs'] ?? 33,
            'nbw': width,
            'ngi': w['X_Wlan11NGIControl'] ?? 'Auto',
          }
        : {
            'ID': w['ID'],
            'country': country,
            'power': powerPct,
            'mode': isBOnly ? 'b' : 'b/g',
            'channel': channel,
            'wmm': wmm,
            'rate': speedRate,
          };

    try {
      await _postJson('/api/ntwk/WlanBasic', {
        'action': 'SendSettings',
        'data': {'config2g': config2g},
      });
    } on RouterException catch (e) {
      // Changing Wi-Fi rate/channel temporarily drops the Wi-Fi connection before reply finishes.
      if (e.code == RouterErrorCode.unreachable) return;
      // Some Vodafone DG8045 firmwares reject explicit `rate` and accept `mode: "b"` directly.
      if (!isDefault && e.code == RouterErrorCode.rejected) {
        final fallbackCfg = {
          'ID': w['ID'],
          'country': country,
          'power': powerPct,
          'mode': isBOnly ? 'b' : 'g',
          'channel': channel,
          'wmm': wmm,
        };
        try {
          await _postJson('/api/ntwk/WlanBasic', {
            'action': 'SendSettings',
            'data': {'config2g': fallbackCfg},
          });
          return;
        } on RouterException catch (e2) {
          if (e2.code == RouterErrorCode.unreachable) return;
          rethrow;
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> setWifiRadioEnabled(bool enabled) async {
    try {
      await _postJson('/api/ntwk/wlanradio', {
        'data': {'Enable2G': enabled},
      });
    } on RouterException catch (e) {
      if (!enabled && e.code == RouterErrorCode.unreachable) return;
      rethrow;
    }
  }

  @override
  Future<void> setWifiBands({
    required bool enable24,
    required bool enable5,
  }) async {
    final all = await _fetchWlanRaw();
    final has5g = all.any((w) => _str(w['FrequencyBand']) == '5GHz');
    if (enable5 && !has5g) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'Your Huawei DG8045 is Single-Band (2.4 GHz hardware only) and does not have a 5 GHz radio.',
        messageAr:
            'راوتر DG8045 الحالي أحادي التردد (يدعم 2.4GHz فقط من الهاردوير ولا يحتوي على شريحة 5GHz).',
      );
    }
    final payload = <String, dynamic>{
      'Enable2G': enable24,
      if (has5g) 'Enable5G': enable5,
    };
    try {
      await _postJson('/api/ntwk/wlanradio', {'data': payload});
    } on RouterException catch (e) {
      if (e.code != RouterErrorCode.unreachable) rethrow;
    }
  }

  @override
  Future<void> updateDns({
    required String primaryDns,
    required String secondaryDns,
    required bool useIspDefault,
  }) async {
    final current = await _fetchDnsConfig();
    if (current.endpointUsed == '/api/ntwk/lan_server' &&
        current.raw.isNotEmpty) {
      final updated = Map<String, dynamic>.from(current.raw);
      updated['DNSServerone'] = useIspDefault ? '' : primaryDns.trim();
      updated['DNSServertwo'] = useIspDefault ? '' : secondaryDns.trim();
      if (updated.containsKey('dnsmode')) {
        updated['dnsmode'] = useIspDefault ? 'true' : 'false';
      }
      if (updated.containsKey('DnsRelayEnable')) {
        updated['DnsRelayEnable'] = useIspDefault;
      }
      await _postJson('/api/ntwk/lan_server', {
        'action': 'update',
        'data': updated,
      });
    } else {
      final dnsJoined = useIspDefault
          ? ''
          : [primaryDns.trim(), secondaryDns.trim()]
              .where((s) => s.isNotEmpty)
              .join(',');
      await _postJson('/api/ntwk/lan_host', {
        'data': {
          'DNSServers': dnsJoined,
          'DnsRelayEnable': useIspDefault,
        },
      });
    }
  }

  @override
  Future<void> reconnectPppoe() async {
    final w = await _fetchBestWanRaw();
    if (w == null || !_str(w['ConnectionType']).toUpperCase().contains('PPP')) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'No active PPPoE WAN connection found to reconnect.',
        messageAr: 'لا يوجد اتصال PPPoE نشط لإعادة الاتصال به.',
      );
    }
    await _postJson('/api/ntwk/wan', {
      'action': 'pppreset',
      'data': {'ID': w['ID']},
    });
  }

  @override
  Future<void> changeAdminPassword(
      String oldPassword, String newPassword) async {
    if (newPassword.length < 6) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'New admin password must be at least 6 characters.',
        messageAr: 'كلمة مرور الأدمن الجديدة يجب أن لا تقل عن 6 أحرف.',
      );
    }
    final users = _asList(await _getJson('/api/system/useraccount'));
    final currentUser = _credentials?.username ?? 'vodafone';
    final me = users.firstWhere(
      (u) =>
          _str(u['username']).toLowerCase() == currentUser.toLowerCase() ||
          _str(u['Username']).toLowerCase() == currentUser.toLowerCase(),
      orElse: () => users.isNotEmpty ? users.first : <String, dynamic>{},
    );
    if (me.isEmpty) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Router did not expose account management.',
        messageAr: 'الراوتر لا يسمح بتغيير كلمة المرور عبر هذه الواجهة.',
      );
    }
    final uname = _str(me['username']).isNotEmpty
        ? _str(me['username'])
        : _str(me['Username']);
    await _postJson('/api/system/useraccount', {
      'action': 'set',
      'data': {
        'ID': me['ID'],
        'Username': uname,
        'Password': newPassword,
        'OldPassword': oldPassword,
      },
    });
    if (_credentials != null) {
      _credentials = RouterCredentials(
        host: _credentials!.host,
        username: uname,
        password: newPassword,
      );
    }
  }

  @override
  Future<void> reboot() async {
    await _loadCsrf(_adminPage);
    try {
      await _postJson(
        '/api/service/reboot.cgi',
        {},
        contentType: 'application/x-www-form-urlencoded; charset=UTF-8',
      );
    } on RouterException catch (e) {
      if (e.code != RouterErrorCode.unreachable) rethrow;
    } finally {
      _credentials = null;
      _cookies.clear();
    }
  }

  // ---- Parsing utilities

  static List<Map<String, dynamic>> _asList(dynamic v) {
    if (v is List) {
      return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (v is Map) {
      return [Map<String, dynamic>.from(v)];
    }
    return [];
  }

  static String _str(dynamic v) => v == null ? '' : v.toString().trim();

  static bool _boolVal(dynamic v) =>
      v == true || v == 1 || v == '1' || v.toString().toLowerCase() == 'true';

  static int? _intVal(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is double) return v.round();
    return int.tryParse(v.toString().trim());
  }

  static double? _doubleVal(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim());
  }

  @override
  Future<void> setDeviceBandPreference(
    String mac,
    DeviceBandPreference preference, {
    String? hostname,
  }) async {
    throw const RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          'Per-device 2.4 GHz / 5 GHz band lock requires a Dual-Band router (such as ZTE ZXHN H1601P). Huawei DG8045 is 2.4 GHz only.',
      messageAr:
          'تخصيص تردد 2.4 أو 5 GHz لكل جهاز يتطلب راوتر ثنائي التردد مثل ZTE ZXHN H1601P، بينما DG8045 يعمل على 2.4 GHz فقط.',
    );
  }

  @override
  Future<void> setQosEnabled(bool enabled) async {
    throw const RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          'Advanced QoS queues are supported on ZTE ZXHN H1601P. On Huawei DG8045, use Global Network Speed Limit and Gaming DNS.',
      messageAr:
          'إعدادات QoS المتقدمة متاحة لراوتر ZTE ZXHN H1601P. على Huawei DG8045 يمكنك استخدام تحديد السرعة القصوى للشبكة و DNS الألعاب.',
    );
  }

  @override
  Future<void> setGlobalSpeedCap(double? maxMbps) async {
    final nets = await _fetchWifiNetworks();
    if (nets.isEmpty) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Could not read Wi-Fi settings on DG8045.',
        messageAr: 'تعذر قراءة إعدادات الواي فاي على DG8045.',
      );
    }
    final primary = nets.first;
    String rate = 'default';
    if (maxMbps != null && maxMbps > 0) {
      if (maxMbps <= 1.5) {
        rate = '1';
      } else if (maxMbps <= 3.0) {
        rate = '2';
      } else if (maxMbps <= 6.0) {
        rate = '5.5';
      } else if (maxMbps <= 12.0) {
        rate = '11';
      } else if (maxMbps <= 20.0) {
        rate = '18';
      } else if (maxMbps <= 30.0) {
        rate = '24';
      } else {
        rate = '54';
      }
    }
    await updateWifiRadioAndSpeed(
      id: primary.id,
      speedRate: rate,
      channel: primary.channel,
      width: primary.width,
      powerPct: primary.powerPct,
    );
  }

  @override
  Future<void> applyQosPresetMode(
    QosPresetMode mode, {
    String? priorityMac,
    double? totalLineMbps,
    List<String> onlineDeviceMacs = const [],
  }) async {
    throw const RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          'QoS preset modes (Gaming/Streaming/Fair Share) require ZTE ZXHN H1601P QoS engine.',
      messageAr:
          'أوضاع QoS (الألعاب / البث / التوزيع العادل) تتطلب محرك QoS المدمج في راوتر ZTE ZXHN H1601P.',
    );
  }

  @override
  Future<void> setDeviceQos({
    required String mac,
    double? downloadMbps,
    double? uploadMbps,
    required DevicePriority priority,
    String? hostname,
  }) async {
    throw const RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          'Per-device Download/Upload speed caps & priority require ZTE ZXHN H1601P QoS firmware.',
      messageAr:
          'تحديد سرعة Download/Upload والأولوية لكل جهاز يتطلب راوتر ZTE ZXHN H1601P.',
    );
  }

  @override
  Future<void> saveParentalRule(ParentalRule rule) async {
    if (rule.mode != ParentalFilterMode.blockInternet) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'Per-device website/URL filtering is supported on ZTE ZXHN H1601P. On Huawei DG8045, use Time Schedules + Family Safe DNS Shield.',
        messageAr:
            'حظر مواقع محددة لكل جهاز مدعوم على ZTE ZXHN H1601P. على Huawei DG8045 استخدم جدولة الوقت + درع حماية العائلة (DNS).',
      );
    }
    final mac = normalizeMac(rule.mac);
    String pad(int n) => n.toString().padLeft(2, '0');
    final fromStr = '${pad(rule.startHour)}:${pad(rule.startMin)}';
    final toStr = '${pad(rule.endHour)}:${pad(rule.endMin)}';

    final data = <String, dynamic>{
      'ID': rule.id,
      'RuleName': rule.name.trim().isEmpty
          ? '$_rulePrefix${mac.replaceAll(':', '')}'
          : rule.name.trim(),
      'Enable': rule.enabled ? 1 : 0,
      'TimeMode': '1',
      'DailyFrom': fromStr,
      'DailyTo': toStr,
      'Devices': [
        {'MACAddress': mac}
      ],
    };
    for (var i = 0; i < _days.length; i++) {
      final day = _days[i];
      data['${day}From'] = fromStr;
      data['${day}To'] = toStr;
      data['${day}enable'] = rule.isDayEnabled(i);
    }
    await _postJson(_macFilterPath, {
      'action': rule.id.isNotEmpty ? 'update' : 'create',
      'data': data,
    });
  }

  @override
  Future<void> deleteParentalRule(String ruleId) async {
    if (ruleId.trim().isEmpty) return;
    await _postJson(_macFilterPath, {
      'action': 'delete',
      'data': {'ID': ruleId.trim()},
    });
  }

  @override
  Future<void> addGlobalBlockedUrl({
    required String name,
    required String url,
  }) async {
    throw const RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          'Global URL Filter is supported on ZTE ZXHN H1601P. On Huawei DG8045, enable Family Safe Shield (AdGuard/Cloudflare Family DNS).',
      messageAr:
          'حظر المواقع المباشر مدعوم على ZTE ZXHN H1601P. على Huawei DG8045 فعّل درع حماية العائلة (AdGuard/Cloudflare Family).',
    );
  }

  @override
  Future<void> deleteGlobalBlockedUrl(String ruleId) async {
    throw const RouterException(
      code: RouterErrorCode.unsupported,
      messageEn: 'Global URL Filter is supported on ZTE ZXHN H1601P.',
      messageAr: 'حظر المواقع المباشر مدعوم على ZTE ZXHN H1601P.',
    );
  }
}

class _TransportResult {
  final int statusCode;
  final Uint8List bodyBytes;
  final List<String> setCookies;
  final String location;
  final String csrfParam;
  final String csrfToken;

  const _TransportResult({
    required this.statusCode,
    required this.bodyBytes,
    required this.setCookies,
    required this.location,
    this.csrfParam = '',
    this.csrfToken = '',
  });
}

class _HttpReply {
  final int statusCode;
  final String text;
  const _HttpReply({required this.statusCode, required this.text});
}
