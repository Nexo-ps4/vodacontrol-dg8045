import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../models/router_catalog.dart';
import '../models/router_models.dart';
import 'router_client.dart';

enum _TpLinkScheme {
  ax72Oaep,
  sgHmac,
  classicLuci,
  plainHttps,
}

/// Full native HTTP/HTTPS LuCI (`stok`) driver for **TP-Link Archer AX72**
/// (Wi-Fi 6 AX5400 Dual-Band Gigabit Router) and compatible TP-Link Archer AX
/// routers.
///
/// Supports all three known Archer AX72 firmware crypto variants automatically:
/// 1. **AX72 Nested RSA-OAEP + SHA-256 + AES-128-CBC** (512-bit auth key)
/// 2. **SG CLS L1 / EU CE RED** (RSA-OAEP + HMAC-SHA256 + AES-128-CBC)
/// 3. **GDPR HTTPS Plain-Form** (Archer AX72 v1.0 1.4.5+ over HTTPS)
/// 4. **Classic LuCI** (MD5 + RSA-PKCS1v15 + AES-128-CBC)
class TpLinkArcherClient implements RouterClient {
  static const MethodChannel _nativeHttp =
      MethodChannel('com.vodacontrol.dg8045/http');

  final RouterModelSpec spec;
  final Duration timeout;
  final bool useNativeTransport;
  final String? preferredBaseUrl;
  final HttpClient _http;

  String _baseUrl = 'http://192.168.0.1';
  RouterCredentials? _creds;
  final Map<String, String> _cookies = {};
  final List<ApiLogEntry> _logs = [];

  String _stok = '';
  String _aesKey = '';
  String _aesIv = '';
  String _authNN = '';
  String _authEE = '';
  String _pwdNN = '';
  String _pwdEE = '';
  int _seq = 0;
  String _authHash = '';
  _TpLinkScheme _scheme = _TpLinkScheme.ax72Oaep;
  bool _loggedIn = false;

  // Cached raw Wi-Fi / DHCP / Access-Control state for safe updates
  Map<String, dynamic> _lastWifi2g = {};
  Map<String, dynamic> _lastWifi5g = {};
  Map<String, dynamic> _lastDhcp = {};
  bool _accessControlEnabled = false;
  String _accessControlMode = 'black';

  TpLinkArcherClient({
    required this.spec,
    this.timeout = const Duration(seconds: 10),
    bool? useNativeTransport,
    this.preferredBaseUrl,
  })  : useNativeTransport = useNativeTransport ?? Platform.isAndroid,
        _http = HttpClient() {
    _http.connectionTimeout = const Duration(seconds: 6);
    _http.badCertificateCallback = (cert, host, port) => true;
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

  void _recordLog(String method, String path, int? status, String summary) {
    _logs.insert(
      0,
      ApiLogEntry(
        timestamp: DateTime.now(),
        method: method,
        path: path,
        statusCode: status,
        summary: summary.length > 320 ? '${summary.substring(0, 320)}...' : summary,
      ),
    );
    if (_logs.length > 120) _logs.removeLast();
  }

  // ─────────────────────────── Auto-Detection Probe ───────────────────────────

  /// Non-destructive parallel probe to check if [rawHost] is a TP-Link Archer
  /// LuCI (`stok`) router responding to `/cgi-bin/luci/;stok=/login?form=keys`.
  static Future<({bool isTpLinkLuci, String? baseUrl})> probeHost(
    String rawHost, {
    bool? useNativeTransport,
  }) async {
    final candidates = _buildCandidates(rawHost);
    if (candidates.length == 1) {
      return _probeSingleBase(
        candidates.first,
        useNativeTransport: useNativeTransport,
      );
    }

    final completer = Completer<({bool isTpLinkLuci, String? baseUrl})>();
    var remaining = candidates.length;
    for (final base in candidates) {
      _probeSingleBase(base, useNativeTransport: useNativeTransport).then((r) {
        if (completer.isCompleted) return;
        if (r.isTpLinkLuci) {
          completer.complete(r);
          return;
        }
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete((isTpLinkLuci: false, baseUrl: null));
        }
      }).catchError((_) {
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete((isTpLinkLuci: false, baseUrl: null));
        }
      });
    }

    return completer.future.timeout(
      const Duration(seconds: 4),
      onTimeout: () => (isTpLinkLuci: false, baseUrl: null),
    );
  }

  static Future<({bool isTpLinkLuci, String? baseUrl})> _probeSingleBase(
    String base, {
    bool? useNativeTransport,
  }) async {
    final probe = TpLinkArcherClient(
      spec: RouterCatalog.byId('tplink_archer_ax72')!,
      timeout: const Duration(seconds: 3),
      useNativeTransport: useNativeTransport,
    );
    probe._baseUrl = base;
    try {
      final resp = await probe._rawRequest(
        'POST',
        '/cgi-bin/luci/;stok=/login?form=keys',
        formBody: 'operation=read',
        customTimeout: const Duration(seconds: 3),
      );
      if (resp.status == 200 && resp.body.trim().startsWith('{')) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map &&
            decoded['data'] is Map &&
            (decoded['data'] as Map)['password'] is List) {
          return (isTpLinkLuci: true, baseUrl: base);
        }
      }
      return (isTpLinkLuci: false, baseUrl: null);
    } catch (_) {
      return (isTpLinkLuci: false, baseUrl: null);
    } finally {
      probe.dispose();
    }
  }

  static List<String> _buildCandidates(String rawHost, {String? preferred}) {
    final clean = rawHost.trim().replaceAll(RegExp(r'/$'), '');
    final list = <String>[];
    if (preferred != null && preferred.trim().isNotEmpty) {
      list.add(preferred.trim().replaceAll(RegExp(r'/$'), ''));
    }
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      if (!list.contains(clean)) list.add(clean);
      return list;
    }
    for (final c in ['http://$clean', 'https://$clean']) {
      if (!list.contains(c)) list.add(c);
    }
    return list;
  }

  // ─────────────────────────── Low-Level HTTP ───────────────────────────

  String _cookieHeader() =>
      _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  void _absorbSetCookies(Iterable<String> rawHeaders) {
    for (final raw in rawHeaders) {
      final first = raw.split(';').first.trim();
      final idx = first.indexOf('=');
      if (idx <= 0) continue;
      final name = first.substring(0, idx).trim();
      final val = first.substring(idx + 1).trim();
      if (name.isEmpty) continue;
      if (val.isEmpty || val.toLowerCase() == 'deleted') {
        _cookies.remove(name);
      } else {
        _cookies[name] = val;
      }
    }
  }

  Future<({int status, String body, String location})> _rawRequest(
    String method,
    String path, {
    String? formBody,
    Duration? customTimeout,
  }) async {
    final uri = path.startsWith('http://') || path.startsWith('https://')
        ? Uri.parse(path)
        : Uri.parse('$_baseUrl$path');
    final effTimeout = customTimeout ?? timeout;

    final headers = <String, String>{
      'Accept': 'application/json, text/javascript, */*; q=0.01',
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
      'Referer': '$_baseUrl/webpages/index.html',
      'Origin': _baseUrl,
      'X-Requested-With': 'XMLHttpRequest',
    };
    final cookieStr = _cookieHeader();
    if (cookieStr.isNotEmpty) headers['Cookie'] = cookieStr;
    if (formBody != null) {
      headers['Content-Type'] =
          'application/x-www-form-urlencoded; charset=UTF-8';
    }

    if (useNativeTransport) {
      try {
        final raw = await _nativeHttp
            .invokeMethod<Map<Object?, Object?>>('request', {
          'url': uri.toString(),
          'method': method,
          'headers': headers,
          'body': formBody != null
              ? Uint8List.fromList(utf8.encode(formBody))
              : null,
          'timeoutMs': effTimeout.inMilliseconds,
        }).timeout(effTimeout + const Duration(seconds: 2));

        final status = (raw?['statusCode'] as int?) ?? 0;
        final bytes = raw?['body'] as Uint8List? ?? Uint8List(0);
        final bodyStr = utf8.decode(bytes, allowMalformed: true);
        final setCookies =
            (raw?['setCookies'] as List?)?.map((e) => e.toString()) ?? const [];
        final location = (raw?['location'] ?? '').toString();
        _absorbSetCookies(setCookies);
        _recordLog(method, path, status, bodyStr.replaceAll('\n', ' '));
        return (status: status, body: bodyStr, location: location);
      } on PlatformException catch (e) {
        final msg = e.message ?? e.code;
        _recordLog(method, path, null, msg);
        throw RouterException(
          code: RouterErrorCode.unreachable,
          messageEn: 'Cannot reach TP-Link router at $_baseUrl ($msg).',
          messageAr: 'تعذر الاتصال براوتر TP-Link على $_baseUrl ($msg).',
        );
      } on TimeoutException {
        _recordLog(method, path, null, 'Timeout');
        throw RouterException(
          code: RouterErrorCode.unreachable,
          messageEn: 'Connection to TP-Link router ($_baseUrl) timed out.',
          messageAr: 'انتهت مهلة الاتصال براوتر TP-Link ($_baseUrl).',
        );
      }
    }

    // Dart HttpClient path (unit tests & non-Android platforms)
    try {
      final req = await _http.openUrl(method, uri).timeout(effTimeout);
      req.followRedirects = false;
      headers.forEach((k, v) => req.headers.set(k, v));
      if (formBody != null) {
        final bytes = utf8.encode(formBody);
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final resp = await req.close().timeout(effTimeout);
      final bytes = await resp.fold<List<int>>([], (a, b) => a..addAll(b));
      final bodyStr = utf8.decode(bytes, allowMalformed: true);
      final setCookies = resp.headers[HttpHeaders.setCookieHeader] ?? const [];
      final location = resp.headers.value(HttpHeaders.locationHeader) ?? '';
      _absorbSetCookies(setCookies);
      _recordLog(method, path, resp.statusCode, bodyStr.replaceAll('\n', ' '));
      return (status: resp.statusCode, body: bodyStr, location: location);
    } on TimeoutException {
      _recordLog(method, path, null, 'Timeout');
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Connection to TP-Link router ($_baseUrl) timed out.',
        messageAr: 'انتهت مهلة الاتصال براوتر TP-Link ($_baseUrl).',
      );
    } on SocketException catch (e) {
      _recordLog(method, path, null, e.message);
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Cannot reach TP-Link router at $_baseUrl (${e.message}).',
        messageAr: 'تعذر الاتصال براوتر TP-Link على $_baseUrl (${e.message}).',
      );
    }
  }

  // ─────────────────────────── TP-Link Crypto ───────────────────────────

  void _generateAesSessionKey() {
    final rng = Random.secure();
    String digits(int len) =>
        List.generate(len, (_) => rng.nextInt(10).toString()).join();
    _aesKey = digits(16);
    _aesIv = digits(16);
  }

  Future<String> _rsaEncrypt(
    String plaintext,
    String modulusHex,
    String exponentHex, {
    bool oaep = false,
  }) async {
    if (useNativeTransport) {
      final res = await _nativeHttp.invokeMethod<String>('tpLinkRsaEncrypt', {
        'plaintext': plaintext,
        'modulusHex': modulusHex,
        'exponentHex': exponentHex,
        'oaep': oaep,
      });
      if (res != null && res.isNotEmpty) return res;
    }
    // Pure-Dart PKCS#1 v1.5 fallback (for Dart unit tests on non-Android)
    return _dartRsaPkcs1v15Encrypt(plaintext, modulusHex, exponentHex);
  }

  /// Pure-Dart RSA PKCS#1 v1.5 encryption (used when running unit tests off-Android).
  static String _dartRsaPkcs1v15Encrypt(
    String plaintext,
    String modulusHex,
    String exponentHex,
  ) {
    final cleanMod = modulusHex.trim();
    final n = BigInt.parse(cleanMod, radix: 16);
    final e = BigInt.parse(exponentHex.trim(), radix: 16);
    final k = (n.bitLength + 7) ~/ 8;
    final msg = utf8.encode(plaintext);
    if (msg.length > k - 11) {
      throw StateError('Plaintext too long for RSA key size ($k bytes)');
    }
    final psLen = k - msg.length - 3;
    final rng = Random.secure();
    final em = <int>[
      0x00,
      0x02,
      ...List.generate(psLen, (_) => 1 + rng.nextInt(255)),
      0x00,
      ...msg,
    ];
    final mBig = BigInt.parse(
      em.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      radix: 16,
    );
    final cBig = mBig.modPow(e, n);
    return cBig.toRadixString(16).padLeft(cleanMod.length, '0');
  }

  Future<String> _aesEncrypt(String plaintext) async {
    if (useNativeTransport) {
      final res = await _nativeHttp.invokeMethod<String>('tpLinkAesEncrypt', {
        'plaintext': plaintext,
        'key': _aesKey,
        'iv': _aesIv,
      });
      if (res != null && res.isNotEmpty) return res;
    }
    return base64Encode(utf8.encode(plaintext));
  }

  Future<String> _aesDecrypt(String ciphertext) async {
    if (useNativeTransport) {
      final res = await _nativeHttp.invokeMethod<String>('tpLinkAesDecrypt', {
        'ciphertext': ciphertext,
        'key': _aesKey,
        'iv': _aesIv,
      });
      if (res != null) return res;
    }
    return utf8.decode(base64Decode(ciphertext.trim()), allowMalformed: true);
  }

  /// Builds the Archer AX72 nested RSA-OAEP login signature (53-byte outer ->
  /// OAEP-safe inner chunking matching `TplinkRouterAX72._build_login_signature`).
  Future<String> _buildAx72NestedOaepSignature(
    int seqPlusLen,
    String hashHex,
  ) async {
    final signStr = 'k=$_aesKey&i=$_aesIv&h=$hashHex&s=$seqPlusLen';
    final modulusBytes = _authNN.length ~/ 2;
    const outerStep = 53;
    final innerStep = min(outerStep, max(1, modulusBytes - 42));
    final buf = StringBuffer();
    for (var o = 0; o < signStr.length; o += outerStep) {
      final outerPiece =
          signStr.substring(o, min(o + outerStep, signStr.length));
      for (var i = 0; i < outerPiece.length; i += innerStep) {
        final chunk =
            outerPiece.substring(i, min(i + innerStep, outerPiece.length));
        buf.write(await _rsaEncrypt(chunk, _authNN, _authEE, oaep: true));
      }
    }
    return buf.toString();
  }

  /// Builds flat RSA-OAEP login signature (SG CLS L1 / EU CE RED).
  Future<String> _buildSgFlatOaepSignature(
    int seqPlusLen,
    String hashHex,
  ) async {
    final signStr = 'k=$_aesKey&i=$_aesIv&h=$hashHex&s=$seqPlusLen';
    final modulusBytes = _authNN.length ~/ 2;
    final step = min(53, max(1, modulusBytes - 42));
    final buf = StringBuffer();
    for (var i = 0; i < signStr.length; i += step) {
      final chunk = signStr.substring(i, min(i + step, signStr.length));
      buf.write(await _rsaEncrypt(chunk, _authNN, _authEE, oaep: true));
    }
    return buf.toString();
  }

  /// Builds classic LuCI RSA-PKCS1v15 signature (53-byte chunks).
  Future<String> _buildClassicRsaSignature(
    int seqPlusLen,
    String hashHex, {
    required bool isLogin,
  }) async {
    final signStr = isLogin
        ? 'k=$_aesKey&i=$_aesIv&h=$hashHex&s=$seqPlusLen'
        : 'h=$hashHex&s=$seqPlusLen';
    final buf = StringBuffer();
    for (var i = 0; i < signStr.length; i += 53) {
      final chunk = signStr.substring(i, min(i + 53, signStr.length));
      buf.write(await _rsaEncrypt(chunk, _authNN, _authEE, oaep: false));
    }
    return buf.toString();
  }

  /// Builds SG HMAC-SHA256 signature for post-login requests.
  String _buildSgHmacSignature(int seqPlusLen, String encryptedData) {
    final keyHex = sha256.convert(utf8.encode(encryptedData)).toString();
    final msg = 'h=$keyHex&s=$seqPlusLen';
    final hmac = Hmac(sha256, utf8.encode(keyHex));
    return hmac.convert(utf8.encode(msg)).toString();
  }

  // ─────────────────────────── Authentication ───────────────────────────

  @override
  Future<void> login(RouterCredentials credentials) async {
    _creds = credentials;
    _cookies.clear();
    _stok = '';
    _loggedIn = false;

    String? pref = preferredBaseUrl;
    final clean = credentials.cleanHost;
    if (pref == null &&
        !clean.startsWith('http://') &&
        !clean.startsWith('https://')) {
      final fast = await probeHost(
        clean,
        useNativeTransport: useNativeTransport,
      );
      if (fast.baseUrl != null) pref = fast.baseUrl;
    }

    final candidates = _buildCandidates(clean, preferred: pref);
    RouterException? lastErr;

    for (final base in candidates) {
      _baseUrl = base;
      try {
        await _loginOnCurrentBase(credentials);
        _loggedIn = true;
        return;
      } on RouterException catch (e) {
        lastErr = e;
        if (e.code == RouterErrorCode.badCredentials ||
            e.code == RouterErrorCode.locked ||
            e.code == RouterErrorCode.sessionBusy) {
          rethrow;
        }
      }
    }

    throw lastErr ??
        RouterException(
          code: RouterErrorCode.unreachable,
          messageEn:
              'Cannot connect to ${spec.fullName} at ${credentials.cleanHost}.',
          messageAr:
              'تعذر الاتصال براوتر ${spec.fullName} على ${credentials.cleanHost}.',
        );
  }

  Future<void> _loginOnCurrentBase(RouterCredentials creds) async {
    final user = creds.username.trim().isEmpty ? 'admin' : creds.username.trim();
    final pass = creds.password;

    // 1. Fetch RSA password key (`login?form=keys`)
    final keysResp = await _rawRequest(
      'POST',
      '/cgi-bin/luci/;stok=/login?form=keys',
      formBody: 'operation=read',
    );
    if (keysResp.status >= 300 &&
        keysResp.status < 400 &&
        keysResp.location.startsWith('http')) {
      final redir = Uri.tryParse(keysResp.location);
      if (redir != null) {
        _baseUrl = '${redir.scheme}://${redir.authority}';
        return _loginOnCurrentBase(creds);
      }
    }
    if (keysResp.status != 200 || !keysResp.body.trim().startsWith('{')) {
      throw RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'Router at $_baseUrl did not answer TP-Link Archer LuCI login?form=keys.',
        messageAr:
            'الراوتر على $_baseUrl لم يستجب ببروتوكول TP-Link Archer LuCI المتوقع.',
      );
    }

    final keysJson = jsonDecode(keysResp.body) as Map<String, dynamic>;
    final pwdArr = (keysJson['data'] is Map)
        ? (keysJson['data'] as Map)['password']
        : null;
    if (pwdArr is! List || pwdArr.length < 2) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Could not read TP-Link RSA password key.',
        messageAr: 'تعذر قراءة مفتاح التشفير (RSA) من راوتر TP-Link.',
      );
    }
    _pwdNN = pwdArr[0].toString().trim();
    _pwdEE = pwdArr[1].toString().trim();

    // 2. Fetch auth RSA key & sequence number (`login?form=auth`)
    final authResp = await _rawRequest(
      'POST',
      '/cgi-bin/luci/;stok=/login?form=auth',
      formBody: 'operation=read',
    );
    if (authResp.status == 200 && authResp.body.trim().startsWith('{')) {
      final authJson = jsonDecode(authResp.body) as Map<String, dynamic>;
      final d = authJson['data'];
      if (d is Map) {
        final keyArr = d['key'];
        if (keyArr is List && keyArr.length >= 2) {
          _authNN = keyArr[0].toString().trim();
          _authEE = keyArr[1].toString().trim();
        }
        _seq = int.tryParse('${d['seq'] ?? 0}') ?? 0;
      }
    }

    // 3. Encrypt password using RSA PKCS#1 v1.5
    final cryptedPwd = await _rsaEncrypt(pass, _pwdNN, _pwdEE, oaep: false);

    // 4. Determine preferred auth scheme order:
    //    - 512-bit auth key (128 hex chars) -> AX72 nested OAEP first, then SG HMAC, then Plain HTTPS (GDPR 1.4.5+), then Classic LuCI
    //    - Larger key -> Classic LuCI first, then SG HMAC, then Plain HTTPS
    //    - No auth key (plain GDPR) -> Plain HTTPS directly
    final schemesToTry = <_TpLinkScheme>[
      if (_authNN.isEmpty)
        _TpLinkScheme.plainHttps
      else if (_authNN.length == 128) ...[
        _TpLinkScheme.ax72Oaep,
        _TpLinkScheme.sgHmac,
        if (_baseUrl.startsWith('https://')) _TpLinkScheme.plainHttps,
        _TpLinkScheme.classicLuci,
      ] else ...[
        _TpLinkScheme.classicLuci,
        _TpLinkScheme.sgHmac,
        _TpLinkScheme.ax72Oaep,
        if (_baseUrl.startsWith('https://')) _TpLinkScheme.plainHttps,
      ],
    ];

    RouterException? lastAuthErr;
    for (final scheme in schemesToTry) {
      _scheme = scheme;
      try {
        await _attemptSchemeLogin(scheme, user, pass, cryptedPwd);
        _recordLog(
          'DISCOVER',
          'tplink_auth',
          200,
          'Authenticated ${spec.fullName} via ${scheme.name} (stokLen=${_stok.length})',
        );
        return;
      } on RouterException catch (e) {
        lastAuthErr = e;
        if (e.code == RouterErrorCode.badCredentials ||
            e.code == RouterErrorCode.locked ||
            e.code == RouterErrorCode.sessionBusy) {
          rethrow;
        }
        // Refresh seq on scheme mismatch before trying next scheme
        if (scheme != schemesToTry.last && _authNN.isNotEmpty) {
          try {
            final retryAuth = await _rawRequest(
              'POST',
              '/cgi-bin/luci/;stok=/login?form=auth',
              formBody: 'operation=read',
            );
            if (retryAuth.status == 200 &&
                retryAuth.body.trim().startsWith('{')) {
              final j = jsonDecode(retryAuth.body) as Map<String, dynamic>;
              if (j['data'] is Map) {
                _seq = int.tryParse('${(j['data'] as Map)['seq'] ?? _seq}') ??
                    _seq;
              }
            }
          } catch (_) {}
        }
      }
    }

    throw lastAuthErr ??
        const RouterException(
          code: RouterErrorCode.badCredentials,
          messageEn:
              'Login failed on TP-Link Archer router. Verify your admin password.',
          messageAr:
              'فشل تسجيل الدخول على راوتر TP-Link Archer. تأكد من كلمة مرور المدير.',
        );
  }

  Future<void> _attemptSchemeLogin(
    _TpLinkScheme scheme,
    String user,
    String pass,
    String cryptedPwd,
  ) async {
    String formBody;
    if (scheme == _TpLinkScheme.plainHttps) {
      formBody = 'operation=login&password=${Uri.encodeQueryComponent(cryptedPwd)}';
    } else {
      _generateAesSessionKey();
      final rawLogin = scheme == _TpLinkScheme.classicLuci
          ? 'operation=login&password=$cryptedPwd&confirm=true'
          : 'operation=login&password=$cryptedPwd';
      final encData = await _aesEncrypt(rawLogin);
      final seqPlusLen = _seq + encData.length;
      final String sign;
      if (scheme == _TpLinkScheme.ax72Oaep) {
        _authHash = sha256.convert(utf8.encode('$user$pass')).toString();
        sign = await _buildAx72NestedOaepSignature(seqPlusLen, _authHash);
      } else if (scheme == _TpLinkScheme.sgHmac) {
        _authHash = sha256.convert(utf8.encode('$user$pass')).toString();
        sign = await _buildSgFlatOaepSignature(seqPlusLen, _authHash);
      } else {
        _authHash = md5.convert(utf8.encode('$user$pass')).toString();
        sign = await _buildClassicRsaSignature(seqPlusLen, _authHash, isLogin: true);
      }
      formBody =
          'sign=${Uri.encodeQueryComponent(sign)}&data=${Uri.encodeQueryComponent(encData)}';
    }

    final resp = await _rawRequest(
      'POST',
      '/cgi-bin/luci/;stok=/login?form=login',
      formBody: formBody,
    );

    if (resp.status == 403) {
      throw const RouterException(
        code: RouterErrorCode.rejected,
        messageEn: 'TP-Link rejected login signature scheme (HTTP 403).',
        messageAr: 'رفض راوتر TP-Link صيغة توقيع الدخول (403).',
      );
    }

    final parsed = _decodeEnvelope(resp.body, expectEncrypted: scheme != _TpLinkScheme.plainHttps);
    Map<String, dynamic> payload = parsed;

    if (scheme != _TpLinkScheme.plainHttps &&
        parsed['data'] is String &&
        (parsed['data'] as String).isNotEmpty) {
      try {
        final dec = await _aesDecrypt(parsed['data'] as String);
        final decJson = jsonDecode(dec);
        if (decJson is Map<String, dynamic>) payload = decJson;
      } catch (_) {}
    }

    // Check GDPR HTTPS "no such callback" hint so we immediately fall through to plainHttps
    final rawLow = resp.body.toLowerCase();
    if (rawLow.contains('no such callback')) {
      throw const RouterException(
        code: RouterErrorCode.rejected,
        messageEn: 'Firmware requested plain HTTPS form body (no such callback).',
        messageAr: 'الراوتر يطلب إرسال النموذج عبر HTTPS مباشرة.',
      );
    }

    final success = payload['success'] == true;
    final dataObj = payload['data'] is Map
        ? Map<String, dynamic>.from(payload['data'] as Map)
        : <String, dynamic>{};

    if (success && (dataObj['stok'] ?? '').toString().isNotEmpty) {
      _stok = dataObj['stok'].toString().trim();
      return;
    }

    final errCode =
        (payload['errorcode'] ?? dataObj['errorcode'] ?? '').toString().toLowerCase();
    final attempts = int.tryParse('${dataObj['attemptsAllowed'] ?? ''}');
    final failureCount = int.tryParse('${dataObj['failureCount'] ?? ''}');

    if (errCode.contains('exceeded') ||
        errCode.contains('lock') ||
        (attempts != null && attempts <= 0)) {
      throw const RouterException(
        code: RouterErrorCode.locked,
        waitSeconds: 120,
        messageEn:
            'TP-Link login temporarily locked due to too many failed attempts. Wait 2 minutes.',
        messageAr:
            'تم قفل الدخول مؤقتاً على راوتر TP-Link بسبب محاولات خاطئة متكررة. انتظر دقيقتين.',
      );
    }
    if (errCode.contains('conflict') ||
        errCode.contains('user') ||
        errCode.contains('already') ||
        errCode.contains('max')) {
      throw const RouterException(
        code: RouterErrorCode.sessionBusy,
        messageEn:
            'Another device is currently logged in to your TP-Link router. Close other browser tabs and retry.',
        messageAr:
            'يوجد جهاز آخر مسجل دخول حالياً على راوتر TP-Link. أغلق أي متصفح مفتوح على الراوتر وأعد المحاولة.',
      );
    }
    if (errCode.contains('login_failed') ||
        errCode.contains('password') ||
        errCode.contains('auth') ||
        failureCount != null ||
        attempts != null) {
      final left = attempts != null ? ' ($attempts attempts left)' : '';
      final leftAr = attempts != null ? ' (متبقي $attempts محاولات)' : '';
      throw RouterException(
        code: RouterErrorCode.badCredentials,
        messageEn: 'Incorrect TP-Link admin password$left.',
        messageAr: 'كلمة مرور راوتر TP-Link غير صحيحة$leftAr.',
      );
    }

    throw RouterException(
      code: RouterErrorCode.rejected,
      messageEn: 'TP-Link login rejected ($errCode).',
      messageAr: 'رفض راوتر TP-Link محاولة الدخول ($errCode).',
    );
  }

  Map<String, dynamic> _decodeEnvelope(
    String rawBody, {
    required bool expectEncrypted,
  }) {
    final trimmed = rawBody.trim();
    if (!trimmed.startsWith('{')) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    return <String, dynamic>{};
  }

  // ─────────────────────────── Authenticated LuCI RPC ───────────────────────────

  Future<dynamic> _luciRequest(
    String adminPath,
    String formData, {
    bool ignoreResponse = false,
    bool allowEmpty = false,
    bool retry = true,
  }) async {
    if (!_loggedIn || _stok.isEmpty) {
      if (_creds != null) {
        await login(_creds!);
      } else {
        throw const RouterException(
          code: RouterErrorCode.expired,
          messageEn: 'Session expired. Please reconnect.',
          messageAr: 'انتهت الجلسة. يرجى إعادة الاتصال.',
        );
      }
    }

    final urlPath = '/cgi-bin/luci/;stok=$_stok/$adminPath';
    String wireBody;
    if (_scheme == _TpLinkScheme.plainHttps) {
      wireBody = formData;
    } else {
      final encData = await _aesEncrypt(formData);
      final seqPlusLen = _seq + encData.length;
      final String sign;
      if (_scheme == _TpLinkScheme.sgHmac) {
        sign = _buildSgHmacSignature(seqPlusLen, encData);
      } else {
        sign = await _buildClassicRsaSignature(
          seqPlusLen,
          _authHash,
          isLogin: false,
        );
      }
      wireBody =
          'sign=${Uri.encodeQueryComponent(sign)}&data=${Uri.encodeQueryComponent(encData)}';
    }

    final resp = await _rawRequest('POST', urlPath, formBody: wireBody);
    if (ignoreResponse) return null;

    if (resp.status == 403 && retry && _creds != null) {
      await login(_creds!);
      return _luciRequest(
        adminPath,
        formData,
        ignoreResponse: ignoreResponse,
        allowEmpty: allowEmpty,
        retry: false,
      );
    }

    final outer = _decodeEnvelope(
      resp.body,
      expectEncrypted: _scheme != _TpLinkScheme.plainHttps,
    );
    Map<String, dynamic> payload = outer;

    if (_scheme != _TpLinkScheme.plainHttps &&
        outer['data'] is String &&
        (outer['data'] as String).isNotEmpty) {
      try {
        final decStr = await _aesDecrypt(outer['data'] as String);
        final decJson = jsonDecode(decStr);
        if (decJson is Map<String, dynamic>) payload = decJson;
      } catch (_) {}
    }

    final errCode = (payload['errorcode'] ?? outer['errorcode'] ?? '')
        .toString()
        .toLowerCase();
    if (errCode == 'timeout' && retry && _creds != null) {
      await login(_creds!);
      return _luciRequest(
        adminPath,
        formData,
        ignoreResponse: ignoreResponse,
        allowEmpty: allowEmpty,
        retry: false,
      );
    }

    if (payload['success'] == true) {
      return payload['data'];
    }
    if (allowEmpty) return null;

    throw RouterException(
      code: RouterErrorCode.rejected,
      messageEn: 'TP-Link router rejected request ($adminPath: $errCode).',
      messageAr: 'رفض راوتر TP-Link تنفيذ الأمر ($errCode).',
    );
  }

  Future<dynamic> _safeLuci(String adminPath, [String body = 'operation=read']) async {
    try {
      return await _luciRequest(adminPath, body, allowEmpty: true);
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────── Snapshot Fetch ───────────────────────────

  @override
  Future<RouterSnapshot> fetchAll() async {
    final fwRaw = await _safeLuci('admin/firmware?form=upgrade');
    final statusRaw = await _safeLuci('admin/status?form=all');
    final perfRaw = await _safeLuci('admin/status?form=perf');
    final wifi2gRaw = await _safeLuci('admin/wireless?form=wireless_2g');
    final wifi5gRaw = await _safeLuci('admin/wireless?form=wireless_5g');
    final dhcpRaw = await _safeLuci('admin/dhcps?form=setting');
    final smartRaw = await _safeLuci(
      'admin/smart_network?form=game_accelerator',
      'operation=loadDevice',
    );
    final aclEnRaw = await _safeLuci('admin/access_control?form=enable');
    final aclModeRaw = await _safeLuci('admin/access_control?form=mode');
    final blacklistRaw = await _safeLuci(
      'admin/access_control?form=black_list',
      'operation=load',
    );

    final fw = fwRaw is Map ? Map<String, dynamic>.from(fwRaw) : <String, dynamic>{};
    final st = statusRaw is Map ? Map<String, dynamic>.from(statusRaw) : <String, dynamic>{};
    final perf = perfRaw is Map ? Map<String, dynamic>.from(perfRaw) : <String, dynamic>{};
    _lastWifi2g = wifi2gRaw is Map ? Map<String, dynamic>.from(wifi2gRaw) : {};
    _lastWifi5g = wifi5gRaw is Map ? Map<String, dynamic>.from(wifi5gRaw) : {};
    _lastDhcp = dhcpRaw is Map ? Map<String, dynamic>.from(dhcpRaw) : {};

    if (aclEnRaw is Map) {
      _accessControlEnabled = _isOn(aclEnRaw['enable']);
    }
    if (aclModeRaw is Map && (aclModeRaw['access_mode'] ?? '').toString().isNotEmpty) {
      _accessControlMode = aclModeRaw['access_mode'].toString();
    }

    // 1. Router Info
    final rawModel = (fw['model'] ?? '').toString().trim();
    final modelName = rawModel.isEmpty
        ? spec.fullName
        : (rawModel.toUpperCase().startsWith('TP-LINK')
            ? rawModel
            : 'TP-Link $rawModel');
    final uptime = int.tryParse('${st['wan_ipv4_uptime'] ?? 0}') ?? 0;
    final memVal = _parsePercent(perf['mem_usage'] ?? st['mem_usage']);
    final info = RouterInfo(
      model: modelName,
      serialNumber: (st['lan_macaddr'] ?? '').toString(),
      softwareVersion: (fw['firmware_version'] ?? '').toString(),
      hardwareVersion: (fw['hardware_version'] ?? '').toString(),
      uptimeSeconds: uptime,
      memoryPercent: memVal,
    );

    // 2. WAN Info (Archer AX72 is an Ethernet Gigabit WAN router)
    final wanIp = (st['wan_ipv4_ipaddr'] ?? '').toString().trim();
    final wanGw = (st['wan_ipv4_gateway'] ?? '').toString().trim();
    final connType = (st['conn_type'] ?? st['wan_ipv4_conntype'] ?? 'Ethernet WAN')
        .toString()
        .trim();
    final wanConnected =
        wanIp.isNotEmpty && wanIp != '0.0.0.0' && wanIp != '0.0.0.0/0';
    final wanDns = <String>[
      if (_validIp(st['wan_ipv4_pridns'])) st['wan_ipv4_pridns'].toString().trim(),
      if (_validIp(st['wan_ipv4_snddns'])) st['wan_ipv4_snddns'].toString().trim(),
    ];
    final wan = WanInfo(
      id: 'wan_ipv4',
      connected: wanConnected,
      connectionType: connType.isEmpty ? 'Ethernet WAN' : connType,
      ipv4Address: wanConnected ? wanIp : '',
      gateway: _validIp(wanGw) ? wanGw : '',
      dnsServers: wanDns,
    );

    final dsl = DslStats(
      isUp: wanConnected,
      status: wanConnected ? 'Connected (Gigabit WAN)' : 'Disconnected',
      modulation: 'Ethernet WAN • Wi-Fi 6',
    );

    // 3. Dual-Band Wi-Fi 6 (2.4 GHz & 5 GHz)
    final wifiNetworks = <WifiSsidConfig>[];
    final radio24On = _isOn(_wifiField(_lastWifi2g, 'wireless_2g', 'enable') ??
        st['wireless_2g_enable'] ??
        'on');
    final radio5On = _isOn(_wifiField(_lastWifi5g, 'wireless_5g', 'enable') ??
        st['wireless_5g_enable'] ??
        'on');

    if (_lastWifi2g.isNotEmpty || st.containsKey('wireless_2g_ssid')) {
      wifiNetworks.add(_buildWifiConfig(
        id: 'wireless_2g',
        band: '2.4',
        raw: _lastWifi2g,
        statusFallback: st,
        radioOn: radio24On,
      ));
    }
    if (_lastWifi5g.isNotEmpty || st.containsKey('wireless_5g_ssid')) {
      wifiNetworks.add(_buildWifiConfig(
        id: 'wireless_5g',
        band: '5',
        raw: _lastWifi5g,
        statusFallback: st,
        radioOn: radio5On,
      ));
    }

    // 4. Blacklisted MACs
    final blockedMacs = <String>{};
    if (blacklistRaw is List) {
      for (final item in blacklistRaw) {
        if (item is Map) {
          final m = _normMac((item['mac'] ?? '').toString());
          if (m.isNotEmpty) blockedMacs.add(m);
        }
      }
    }

    // 5. Connected Devices (Wired + 2.4G + 5G + Guest + Smart Network speeds)
    final byMac = <String, ConnectedDevice>{};

    void addClientList(dynamic rawList, String defaultBand) {
      if (rawList is! List) return;
      for (final item in rawList) {
        if (item is! Map) continue;
        final mac = _normMac((item['macaddr'] ?? item['mac'] ?? '').toString());
        if (mac.isEmpty) continue;
        final ip = (item['ipaddr'] ?? item['ip'] ?? '').toString().trim();
        final name = (item['hostname'] ?? item['name'] ?? item['deviceName'] ?? '')
            .toString()
            .trim();
        final band = _parseBand(item['wire_type'] ?? item['deviceTag'], defaultBand);
        byMac[mac] = ConnectedDevice(
          mac: mac,
          ip: ip,
          hostname: name.isEmpty ? mac : name,
          online: true,
          blocked: blockedMacs.contains(mac),
          band: band,
        );
      }
    }

    addClientList(st['access_devices_wired'], 'LAN');
    addClientList(st['access_devices_wireless_host'], '2.4');
    addClientList(st['access_devices_wireless_guest'], '2.4');

    if (smartRaw is List) {
      for (final item in smartRaw) {
        if (item is! Map) continue;
        final mac = _normMac((item['mac'] ?? '').toString());
        if (mac.isEmpty) continue;
        final onlineTime = int.tryParse('${item['onlineTime'] ?? item['online_time'] ?? 1}') ?? 1;
        if (onlineTime == 0 && !byMac.containsKey(mac)) continue;

        final prev = byMac[mac];
        final downBps = double.tryParse('${item['downloadSpeed'] ?? item['downSpeed'] ?? 0}') ?? 0;
        final upBps = double.tryParse('${item['uploadSpeed'] ?? item['upSpeed'] ?? 0}') ?? 0;
        final liveKbps = (downBps + upBps) / 1024.0;
        final rssi = int.tryParse('${item['signal'] ?? ''}');
        final bytes = int.tryParse('${item['trafficUsage'] ?? item['trafficUsed'] ?? 0}') ?? 0;

        byMac[mac] = ConnectedDevice(
          mac: mac,
          ip: (prev?.ip.isNotEmpty == true)
              ? prev!.ip
              : (item['ip'] ?? '').toString().trim(),
          hostname: (prev?.hostname.isNotEmpty == true && prev!.hostname != mac)
              ? prev.hostname
              : ((item['deviceName'] ?? '').toString().trim().isNotEmpty
                  ? item['deviceName'].toString().trim()
                  : mac),
          online: onlineTime > 0,
          blocked: blockedMacs.contains(mac),
          band: prev?.band ?? _parseBand(item['deviceTag'], '2.4'),
          rssiDbm: rssi ?? prev?.rssiDbm,
          liveKbps: liveKbps > 0 ? liveKbps : (prev?.liveKbps ?? 0),
          downloadBytes: bytes > 0 ? bytes : prev?.downloadBytes,
        );
      }
    }

    // Ensure blocked devices not currently online still appear so user can unblock them
    for (final bMac in blockedMacs) {
      byMac.putIfAbsent(
        bMac,
        () => ConnectedDevice(
          mac: bMac,
          ip: '',
          hostname: bMac,
          online: false,
          blocked: true,
          band: '2.4',
        ),
      );
    }

    // 6. DNS Config
    final dhcpPri = (_lastDhcp['pri_dns'] ?? '').toString().trim();
    final dhcpSec = (_lastDhcp['snd_dns'] ?? '').toString().trim();
    final hasCustomDns = _validIp(dhcpPri);
    final dns = DnsConfig(
      primaryDns: hasCustomDns ? dhcpPri : (wanDns.isNotEmpty ? wanDns.first : ''),
      secondaryDns: _validIp(dhcpSec)
          ? dhcpSec
          : (wanDns.length > 1 ? wanDns[1] : ''),
      routerLanIp: (st['lan_ipv4_ipaddr'] ?? '192.168.0.1').toString(),
      dhcpEnabled: _isOn(_lastDhcp['enable'] ?? st['lan_ipv4_dhcp_enable'] ?? 'on'),
      startIp: (_lastDhcp['ipaddr_start'] ?? '').toString(),
      endIp: (_lastDhcp['ipaddr_end'] ?? '').toString(),
      endpointUsed: '/cgi-bin/luci/admin/dhcps?form=setting',
    );

    return RouterSnapshot(
      info: info,
      dsl: dsl,
      wan: wan,
      devices: byMac.values.toList(),
      wifiNetworks: wifiNetworks,
      dns: dns,
      qos: const QosConfig(supported: false),
      has5Ghz: true,
      radio24Enabled: radio24On,
      radio5Enabled: radio5On,
      fetchedAt: DateTime.now(),
    );
  }

  WifiSsidConfig _buildWifiConfig({
    required String id,
    required String band,
    required Map<String, dynamic> raw,
    required Map<String, dynamic> statusFallback,
    required bool radioOn,
  }) {
    String? f(String key) =>
        _wifiField(raw, id, key) ?? statusFallback['${id}_$key']?.toString();

    final ssid = (f('ssid') ?? (band == '5' ? 'TP-Link_5G' : 'TP-Link_2.4G')).trim();
    final pass = (f('psk_key') ?? '').trim();
    final hidden = _isOn(f('hidden') ?? 'off');
    final enc = (f('encryption') ?? 'psk').toLowerCase();
    final sec = enc == 'none' ? 'None' : 'WPAand11i';
    final chanRaw = (f('channel') ?? 'auto').toLowerCase();
    final chan = chanRaw == 'auto' ? 0 : (int.tryParse(chanRaw) ?? 0);
    final htmode = (f('htmode') ?? (band == '5' ? '80' : 'auto')).toString();
    final width = htmode.toLowerCase() == 'auto'
        ? 'Auto'
        : (htmode.endsWith('MHz') ? htmode : '${htmode}MHz');
    final txPower = (f('txpower') ?? 'high').toLowerCase();
    final powerPct = txPower == 'low' ? 30 : (txPower == 'middle' ? 65 : 100);

    return WifiSsidConfig(
      id: id,
      band: band,
      ssid: ssid,
      radioEnabled: radioOn,
      ssidEnabled: radioOn,
      hidden: hidden,
      password: pass,
      security: sec,
      isolate: false,
      channel: chan,
      width: width,
      powerPct: powerPct,
      standard: (f('hwmode') ?? (band == '5' ? 'a/n/ac/ax' : 'b/g/n/ax')).toString(),
    );
  }

  static String? _wifiField(
    Map<String, dynamic> raw,
    String prefix,
    String key,
  ) {
    final v = raw['${prefix}_$key'] ?? raw[key];
    return v?.toString();
  }

  static bool _isOn(dynamic v) {
    final s = (v ?? '').toString().trim().toLowerCase();
    return s == 'on' || s == '1' || s == 'true';
  }

  static bool _validIp(dynamic v) {
    final s = (v ?? '').toString().trim();
    return s.isNotEmpty && s != '0.0.0.0';
  }

  static int? _parsePercent(dynamic raw) {
    if (raw == null) return null;
    final d = double.tryParse(raw.toString().replaceAll('%', '').trim());
    if (d == null) return null;
    if (d > 0 && d <= 1.0) return (d * 100).round();
    return d.round().clamp(0, 100);
  }

  static String _normMac(String raw) {
    final clean = raw.trim().replaceAll('-', ':').toUpperCase();
    if (RegExp(r'^[0-9A-F]{12}$').hasMatch(clean)) {
      return [
        for (var i = 0; i < 12; i += 2) clean.substring(i, i + 2),
      ].join(':');
    }
    return clean;
  }

  static String _parseBand(dynamic wireType, String fallback) {
    final s = (wireType ?? '').toString().toLowerCase();
    if (s.contains('wired') || s == 'lan') return 'LAN';
    if (s.contains('5g') || s.contains('5')) return '5';
    if (s.contains('2.4') || s.contains('2g')) return '2.4';
    return fallback;
  }

  // ─────────────────────────── Mutations ───────────────────────────

  @override
  Future<void> setWifiRadioEnabled(bool enabled) async {
    await setWifiBands(enable24: enabled, enable5: enabled);
  }

  @override
  Future<void> setWifiBands({
    required bool enable24,
    required bool enable5,
  }) async {
    await _luciRequest(
      'admin/wireless?form=wireless_2g',
      'operation=write&enable=${enable24 ? "on" : "off"}',
    );
    await _luciRequest(
      'admin/wireless?form=wireless_5g',
      'operation=write&enable=${enable5 ? "on" : "off"}',
    );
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
    final formName = id == 'wireless_5g' ? 'wireless_5g' : 'wireless_2g';
    final cached = formName == 'wireless_5g' ? _lastWifi5g : _lastWifi2g;
    final en = ssidEnabled ??
        _isOn(_wifiField(cached, formName, 'enable') ?? 'on');
    final encVal = security == 'None' ? 'none' : 'psk';
    final pwd = (newPassword != null && newPassword.isNotEmpty)
        ? newPassword
        : (_wifiField(cached, formName, 'psk_key') ?? '');

    final params = <String, String>{
      'operation': 'write',
      '${formName}_enable': en ? 'on' : 'off',
      '${formName}_ssid': ssid,
      '${formName}_hidden': hidden ? 'on' : 'off',
      '${formName}_encryption': encVal,
      if (encVal == 'psk' && pwd.isNotEmpty) '${formName}_psk_key': pwd,
    };
    final body = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    await _luciRequest('admin/wireless?form=$formName', body);
  }

  @override
  Future<void> updateWifiRadioAndSpeed({
    required String id,
    required String speedRate,
    required int channel,
    required String width,
    required int powerPct,
  }) async {
    final formName = id == 'wireless_5g' ? 'wireless_5g' : 'wireless_2g';
    final htmode = width.toLowerCase().contains('auto')
        ? 'auto'
        : width.replaceAll(RegExp(r'[^0-9]'), '');
    final txpower =
        powerPct <= 40 ? 'low' : (powerPct <= 75 ? 'middle' : 'high');
    final chanStr = channel <= 0 ? 'auto' : '$channel';

    final params = <String, String>{
      'operation': 'write',
      '${formName}_channel': chanStr,
      if (htmode.isNotEmpty) '${formName}_htmode': htmode,
      '${formName}_txpower': txpower,
    };
    final body = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    await _luciRequest('admin/wireless?form=$formName', body);
  }

  @override
  Future<void> setDeviceBlocked(
    String mac,
    bool blocked, {
    String allowedFrom = '04:00',
    String allowedTo = '04:01',
  }) async {
    final norm = _normMac(mac);
    final tpMac = norm.replaceAll(':', '-');

    if (blocked) {
      // Ensure Access Control is enabled in Blacklist mode
      if (!_accessControlEnabled) {
        await _luciRequest(
          'admin/access_control?form=enable',
          'operation=write&enable=on',
        );
        _accessControlEnabled = true;
      }
      if (_accessControlMode != 'black') {
        await _luciRequest(
          'admin/access_control?form=mode',
          'operation=write&access_mode=black',
        );
        _accessControlMode = 'black';
      }
      final newObj = jsonEncode({'name': norm, 'mac': tpMac});
      await _luciRequest(
        'admin/access_control?form=black_list',
        'operation=insert&new=${Uri.encodeQueryComponent(newObj)}&index=0',
      );
      return;
    }

    // Unblock: find matching index in black_list and remove it
    final listRaw = await _luciRequest(
      'admin/access_control?form=black_list',
      'operation=load',
      allowEmpty: true,
    );
    if (listRaw is List) {
      for (var i = 0; i < listRaw.length; i++) {
        final item = listRaw[i];
        if (item is Map && _normMac((item['mac'] ?? '').toString()) == norm) {
          final key = (item['key'] ?? 'key-$i').toString();
          await _luciRequest(
            'admin/access_control?form=black_list',
            'operation=remove&key=${Uri.encodeQueryComponent(key)}&index=$i',
          );
          return;
        }
      }
    }
  }

  @override
  Future<void> updateDns({
    required String primaryDns,
    required String secondaryDns,
    required bool useIspDefault,
  }) async {
    if (_lastDhcp.isEmpty) {
      final raw = await _safeLuci('admin/dhcps?form=setting');
      if (raw is Map) _lastDhcp = Map<String, dynamic>.from(raw);
    }
    final pri = useIspDefault ? '0.0.0.0' : primaryDns.trim();
    final sec = useIspDefault
        ? '0.0.0.0'
        : (secondaryDns.trim().isEmpty ? '0.0.0.0' : secondaryDns.trim());
    final params = <String, String>{
      'operation': 'write',
      'enable': (_lastDhcp['enable'] ?? 'on').toString(),
      if ((_lastDhcp['ipaddr_start'] ?? '').toString().isNotEmpty)
        'ipaddr_start': _lastDhcp['ipaddr_start'].toString(),
      if ((_lastDhcp['ipaddr_end'] ?? '').toString().isNotEmpty)
        'ipaddr_end': _lastDhcp['ipaddr_end'].toString(),
      if ((_lastDhcp['leasetime'] ?? '').toString().isNotEmpty)
        'leasetime': _lastDhcp['leasetime'].toString(),
      'pri_dns': pri,
      'snd_dns': sec,
    };
    final body = params.entries
        .map((e) =>
            '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');
    await _luciRequest('admin/dhcps?form=setting', body);
  }

  @override
  Future<void> reboot() async {
    await _luciRequest(
      'admin/system?form=reboot',
      'operation=write',
      ignoreResponse: true,
    );
    _loggedIn = false;
  }

  @override
  Future<void> logout() async {
    if (_loggedIn && _stok.isNotEmpty) {
      try {
        await _luciRequest(
          'admin/system?form=logout',
          'operation=write',
          ignoreResponse: true,
          retry: false,
        );
      } catch (_) {}
    }
    _loggedIn = false;
    _stok = '';
    _cookies.clear();
  }

  // ─────────────────────────── Optional / Web Panel Fallback Actions ───────────────────────────

  RouterException _webPanelHint(String ar, String en) => RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            '$en is managed via the TP-Link HomeShield / Web Admin Panel on ${spec.fullName}. Tap Tools -> Open Router Web Panel.',
        messageAr:
            '$ar على راوتر ${spec.fullName} يتم عبر لوحة تحكم TP-Link. افتح «لوحة الراوتر بالمتصفح» من تبويب الأدوات.',
      );

  @override
  Future<void> setDeviceBandPreference(
    String mac,
    DeviceBandPreference preference, {
    String? hostname,
  }) async =>
      throw _webPanelHint('تخصيص تردد 2.4/5 لجهاز محدد', 'Per-device band lock');

  @override
  Future<void> setQosEnabled(bool enabled) async =>
      throw _webPanelHint('تفعيل QoS', 'QoS toggle');

  @override
  Future<void> setGlobalSpeedCap(double? maxMbps) async =>
      throw _webPanelHint('تحديد السرعة القصوى للشبكة', 'Global speed cap');

  @override
  Future<void> applyQosPresetMode(
    QosPresetMode mode, {
    String? priorityMac,
    double? totalLineMbps,
    List<String> onlineDeviceMacs = const [],
  }) async =>
      throw _webPanelHint('الأوضاع الذكية QoS', 'QoS preset modes');

  @override
  Future<void> setDeviceQos({
    required String mac,
    double? downloadMbps,
    double? uploadMbps,
    required DevicePriority priority,
    String? hostname,
  }) async =>
      throw _webPanelHint('تحديد السرعة لكل جهاز', 'Per-device QoS');

  @override
  Future<void> saveParentalRule(ParentalRule rule) async =>
      throw _webPanelHint('الرقابة الأبوية', 'Parental Controls');

  @override
  Future<void> deleteParentalRule(String ruleId) async =>
      throw _webPanelHint('حذف قاعدة الرقابة الأبوية', 'Delete Parental Rule');

  @override
  Future<void> addGlobalBlockedUrl({
    required String name,
    required String url,
  }) async =>
      throw _webPanelHint('حظر المواقع', 'URL Filter');

  @override
  Future<void> deleteGlobalBlockedUrl(String ruleId) async =>
      throw _webPanelHint('إزالة موقع محظور', 'Remove Blocked URL');

  @override
  Future<void> reconnectPppoe() async {
    await _luciRequest(
      'admin/network?form=wan_ipv4_pppoe',
      'operation=disconnect',
      allowEmpty: true,
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    await _luciRequest(
      'admin/network?form=wan_ipv4_pppoe',
      'operation=connect',
      allowEmpty: true,
    );
  }

  @override
  Future<void> changeAdminPassword(
    String oldPassword,
    String newPassword,
  ) async =>
      throw _webPanelHint('تغيير كلمة مرور المدير', 'Admin password change');
}
