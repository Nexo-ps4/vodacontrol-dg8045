import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../models/router_catalog.dart';
import '../models/router_models.dart';
import 'router_client.dart';

/// Multi-vendor router driver supporting Zyxel (DAL JSON), Huawei EchoLife ONTs,
/// ZTE legacy GCH/Web, TP-Link, D-Link, Nokia ONTs, FiberHome, Tianyi,
/// Greenpacket, Thomson, Technicolor, and BeWan routers over HTTP/HTTPS +
/// Android native legacy-TLS & WebView authentication bridge.
class UniversalRouterClient implements RouterClient {
  static const MethodChannel _nativeHttp =
      MethodChannel('com.vodacontrol.dg8045/http');

  final RouterModelSpec spec;
  final Duration timeout;
  final bool useNativeTransport;
  final HttpClient _http;

  String _baseUrl = 'http://192.168.1.1';
  RouterCredentials? _creds;
  final Map<String, String> _cookies = {};
  String? _basicAuthHeader;
  String? _zyxelSessionKey;
  bool _loggedIn = false;
  final List<ApiLogEntry> _logs = [];

  UniversalRouterClient({
    required this.spec,
    this.timeout = const Duration(seconds: 10),
    bool? useNativeTransport,
  })  : useNativeTransport = useNativeTransport ?? Platform.isAndroid,
        _http = HttpClient() {
    _http.connectionTimeout = const Duration(seconds: 7);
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
  void dispose() => _http.close(force: true);

  void _recordLog(String method, String path, int? status, String summary) {
    _logs.insert(
      0,
      ApiLogEntry(
        timestamp: DateTime.now(),
        method: method,
        path: path,
        statusCode: status,
        summary: summary.length > 260 ? '${summary.substring(0, 260)}...' : summary,
      ),
    );
    if (_logs.length > 80) _logs.removeLast();
  }

  String _cookieHeader() =>
      _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');

  void _absorbCookies(Iterable<String> rawHeaders) {
    for (final raw in rawHeaders) {
      final first = raw.split(';').first.trim();
      final idx = first.indexOf('=');
      if (idx <= 0) continue;
      final k = first.substring(0, idx).trim();
      final v = first.substring(idx + 1).trim();
      if (k.isEmpty) continue;
      if (v.isEmpty || v.toLowerCase() == 'deleted') {
        _cookies.remove(k);
      } else {
        _cookies[k] = v;
      }
    }
  }

  Future<({int status, String body, String location})> _rawRequest(
    String method,
    String path, {
    String? body,
    String? contentType,
    Map<String, String>? extraHeaders,
    Duration? customTimeout,
  }) async {
    final uri = path.startsWith('http://') || path.startsWith('https://')
        ? Uri.parse(path)
        : Uri.parse('$_baseUrl$path');
    final effTimeout = customTimeout ?? timeout;

    final headers = <String, String>{
      'Accept': 'application/json, application/xml, text/html, */*',
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
      'Referer': '$_baseUrl/',
    };
    if (_basicAuthHeader != null) headers['Authorization'] = _basicAuthHeader!;
    final ck = _cookieHeader();
    if (ck.isNotEmpty) headers['Cookie'] = ck;
    if (contentType != null) headers['Content-Type'] = contentType;
    if (extraHeaders != null) headers.addAll(extraHeaders);

    if (useNativeTransport) {
      try {
        final raw = await _nativeHttp
            .invokeMethod<Map<Object?, Object?>>('request', {
          'url': uri.toString(),
          'method': method,
          'headers': headers,
          'body': body != null ? Uint8List.fromList(utf8.encode(body)) : null,
          'timeoutMs': effTimeout.inMilliseconds,
        }).timeout(effTimeout + const Duration(seconds: 2));

        final status = (raw?['statusCode'] as int?) ?? 0;
        final bytes = raw?['body'] as Uint8List? ?? Uint8List(0);
        final bodyStr = utf8.decode(bytes, allowMalformed: true);
        final setCookies =
            (raw?['setCookies'] as List?)?.map((e) => e.toString()) ?? const [];
        final location = (raw?['location'] ?? '').toString();
        _absorbCookies(setCookies);
        _recordLog(method, path, status, bodyStr.replaceAll('\n', ' '));
        return (status: status, body: bodyStr, location: location);
      } on PlatformException catch (e) {
        final msg = e.message ?? e.code;
        _recordLog(method, path, null, msg);
        throw RouterException(
          code: RouterErrorCode.unreachable,
          messageEn: 'Cannot reach ${spec.fullName} at $_baseUrl ($msg).',
          messageAr: 'تعذر الاتصال براوتر ${spec.fullName} على $_baseUrl ($msg).',
        );
      } on TimeoutException {
        _recordLog(method, path, null, 'Timeout');
        throw RouterException(
          code: RouterErrorCode.unreachable,
          messageEn: 'Connection to ${spec.fullName} ($_baseUrl) timed out.',
          messageAr: 'انتهت مهلة الاتصال براوتر ${spec.fullName} ($_baseUrl).',
        );
      }
    }

    try {
      final req = await _http.openUrl(method, uri).timeout(effTimeout);
      req.followRedirects = false;
      headers.forEach((k, v) => req.headers.set(k, v));
      if (body != null) {
        final bytes = utf8.encode(body);
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final resp = await req.close().timeout(effTimeout);
      final bytes = await resp.fold<List<int>>([], (a, b) => a..addAll(b));
      final bodyStr = utf8.decode(bytes, allowMalformed: true);
      final setCookies = resp.headers[HttpHeaders.setCookieHeader] ?? const [];
      final location = resp.headers.value(HttpHeaders.locationHeader) ?? '';
      _absorbCookies(setCookies);
      _recordLog(method, path, resp.statusCode, bodyStr.replaceAll('\n', ' '));
      return (status: resp.statusCode, body: bodyStr, location: location);
    } on TimeoutException {
      _recordLog(method, path, null, 'Timeout');
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Connection to ${spec.fullName} ($_baseUrl) timed out.',
        messageAr: 'انتهت مهلة الاتصال براوتر ${spec.fullName} ($_baseUrl).',
      );
    } on SocketException catch (e) {
      _recordLog(method, path, null, e.message);
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Cannot reach ${spec.fullName} at $_baseUrl (${e.message}).',
        messageAr: 'تعذر الاتصال براوتر ${spec.fullName} على $_baseUrl (${e.message}).',
      );
    }
  }

  static List<String> _buildCandidates(String rawHost) {
    final clean = rawHost.trim().replaceAll(RegExp(r'/$'), '');
    if (clean.startsWith('http://') || clean.startsWith('https://')) {
      return [clean];
    }
    return ['http://$clean', 'https://$clean'];
  }

  @override
  Future<void> login(RouterCredentials credentials) async {
    _creds = credentials;
    _cookies.clear();
    _basicAuthHeader = null;
    _zyxelSessionKey = null;
    _loggedIn = false;

    final candidates = _buildCandidates(credentials.cleanHost);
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
          messageEn: 'Cannot connect to ${spec.fullName} at ${credentials.cleanHost}.',
          messageAr: 'تعذر الاتصال براوتر ${spec.fullName} على ${credentials.cleanHost}.',
        );
  }

  Future<void> _loginOnCurrentBase(RouterCredentials creds) async {
    // 1. Zyxel VMG/DX REST JSON Login (`/UserLogin`)
    if (spec.family == RouterProtocolFamily.zyxelWeb) {
      final ok = await _tryZyxelLogin(creds);
      if (ok) return;
    }

    // 2. Huawei EchoLife ONT (`/asp/GetRandCount.asp` + `/login.cgi`)
    if (spec.family == RouterProtocolFamily.huaweiOnt) {
      final ok = await _tryHuaweiOntLogin(creds);
      if (ok) return;
    }

    // 3. ZTE Legacy (`getpage.gch` form login)
    if (spec.family == RouterProtocolFamily.zteLegacyWeb) {
      final ok = await _tryZteLegacyLogin(creds);
      if (ok) return;
    }

    // 4. Probe `/` with HTTP Basic Auth (TP-Link, Thomson, Technicolor, BeWan, D-Link, older Zyxel)
    final rootProbe = await _rawRequest('GET', '/', customTimeout: const Duration(seconds: 6));
    if (rootProbe.status >= 300 &&
        rootProbe.status < 400 &&
        rootProbe.location.startsWith('http')) {
      final redir = Uri.tryParse(rootProbe.location);
      if (redir != null) {
        _baseUrl = '${redir.scheme}://${redir.authority}';
      }
    }

    if (rootProbe.status == 401) {
      final token = base64Encode(utf8.encode('${creds.username}:${creds.password}'));
      _basicAuthHeader = 'Basic $token';
      final authed = await _rawRequest('GET', '/');
      if (authed.status == 200) return;
      if (authed.status == 401) {
        _basicAuthHeader = null;
        throw const RouterException(
          code: RouterErrorCode.badCredentials,
          messageEn: 'Invalid router username or password.',
          messageAr: 'اسم المستخدم أو كلمة المرور غير صحيحة.',
        );
      }
    }

    // 5. Android Headless WebView Form Login (handles D-Link, Nokia, FiberHome, Tianyi, Greenpacket, TP-Link VN020, etc.)
    if (useNativeTransport) {
      await _loginViaWebView(creds);
      return;
    }

    // Non-Android / unit test fallback when root returned 200
    if (rootProbe.status == 200) {
      final token = base64Encode(utf8.encode('${creds.username}:${creds.password}'));
      _basicAuthHeader = 'Basic $token';
      return;
    }

    throw RouterException(
      code: RouterErrorCode.unreachable,
      messageEn: 'Unexpected HTTP ${rootProbe.status} from ${spec.fullName}.',
      messageAr: 'استجابة غير متوقعة (${rootProbe.status}) من ${spec.fullName}.',
    );
  }

  Future<bool> _tryZyxelLogin(RouterCredentials creds) async {
    try {
      final payload = jsonEncode({
        'Input_Account': creds.username,
        'Input_Passwd': base64Encode(utf8.encode(creds.password)),
        'RememberPassword': 0,
        'AllowedAutoLogin': 0,
      });
      final resp = await _rawRequest(
        'POST',
        '/UserLogin',
        body: payload,
        contentType: 'application/json',
      );
      if (resp.status == 200 && resp.body.trim().startsWith('{')) {
        final json = jsonDecode(resp.body) as Map<String, dynamic>;
        final result = (json['result'] ?? '').toString().toUpperCase();
        if (result == 'ZCFG_SUCCESS' || json['sessionkey'] != null) {
          _zyxelSessionKey = json['sessionkey']?.toString();
          return true;
        }
        if (result.contains('FAIL') || result.contains('INVALID') || result.contains('PASS')) {
          throw const RouterException(
            code: RouterErrorCode.badCredentials,
            messageEn: 'Invalid Zyxel username or password.',
            messageAr: 'اسم المستخدم أو كلمة المرور غير صحيحة لراوتر Zyxel.',
          );
        }
      }
    } on RouterException {
      rethrow;
    } catch (_) {}
    return false;
  }

  Future<bool> _tryHuaweiOntLogin(RouterCredentials creds) async {
    try {
      final randResp = await _rawRequest('POST', '/asp/GetRandCount.asp');
      final randToken = randResp.body.replaceAll(RegExp(r'[^0-9a-zA-Z]'), '');
      if (randResp.status == 200 && randToken.isNotEmpty) {
        final b64Pass = base64Encode(utf8.encode(creds.password));
        final form =
            'UserName=${Uri.encodeComponent(creds.username)}&PassWord=${Uri.encodeComponent(b64Pass)}&Language=english&x.X_HW_Token=${Uri.encodeComponent(randToken)}';
        final loginResp = await _rawRequest(
          'POST',
          '/login.cgi',
          body: form,
          contentType: 'application/x-www-form-urlencoded',
        );
        if (loginResp.status == 200 || loginResp.status == 302) {
          final low = loginResp.body.toLowerCase();
          if (low.contains('errortype') || low.contains('password is incorrect')) {
            throw const RouterException(
              code: RouterErrorCode.badCredentials,
              messageEn: 'Invalid Huawei ONT username or password.',
              messageAr: 'اسم المستخدم أو كلمة المرور غير صحيحة لراوتر Huawei ONT.',
            );
          }
          if (_cookies.isNotEmpty || loginResp.location.contains('index.asp')) {
            return true;
          }
        }
      }
    } on RouterException {
      rethrow;
    } catch (_) {}
    return false;
  }

  Future<bool> _tryZteLegacyLogin(RouterCredentials creds) async {
    try {
      final root = await _rawRequest('GET', '/', customTimeout: const Duration(seconds: 6));
      final tokMatch = RegExp(
        r'''Frm_Logintoken["']?\s*(?:value=|[:=])\s*["']?(\d+)''',
        caseSensitive: false,
      ).firstMatch(root.body);
      final randMatch = RegExp(
        r'''Frm_Loginchecktoken["']?\s*(?:value=|[:=])\s*["']?([0-9A-Za-z]+)''',
        caseSensitive: false,
      ).firstMatch(root.body);
      if (tokMatch != null ||
          root.body.contains('getpage.gch') ||
          root.body.contains('Frm_Username')) {
        final tok = tokMatch?.group(1) ?? '1';
        final rand = randMatch?.group(1) ?? '';
        // Try salted SHA-256 first on H168N V3.1 / F660 / H108N V2.5 if random token exists, then plaintext
        final attempts = <String>[
          if (rand.isNotEmpty)
            sha256.convert(utf8.encode('${creds.password}$rand')).toString(),
          creds.password,
        ];
        for (final pw in attempts) {
          final form =
              'action=login&Username=${Uri.encodeComponent(creds.username)}&Password=${Uri.encodeComponent(pw)}&Frm_Logintoken=$tok&frashnum=';
          final resp = await _rawRequest(
            'POST',
            '/',
            body: form,
            contentType: 'application/x-www-form-urlencoded',
          );
          if (resp.status == 200 || resp.status == 302) {
            final low = resp.body.toLowerCase();
            if (low.contains('locked') || low.contains('exceed_max_session') || low.contains('already')) {
              throw const RouterException(
                code: RouterErrorCode.sessionBusy,
                messageEn: 'Another user is logged in to ZTE router or login is locked.',
                messageAr: 'توجد جلسة أخرى مفتوحة على راوتر ZTE أو تم قفل الدخول مؤقتاً.',
              );
            }
            if ((low.contains('login_error') || low.contains('incorrect') || low.contains('password error')) &&
                pw == attempts.last) {
              throw const RouterException(
                code: RouterErrorCode.badCredentials,
                messageEn: 'Invalid ZTE username or password.',
                messageAr: 'اسم المستخدم أو كلمة المرور غير صحيحة لراوتر ZTE.',
              );
            }
            if (_cookies.isNotEmpty ||
                resp.body.contains('getpage.gch') ||
                resp.body.contains('template.gch') ||
                resp.location.contains('template.gch')) {
              return true;
            }
          }
        }
      }
    } on RouterException {
      rethrow;
    } catch (_) {}
    return false;
  }

  Future<void> _loginViaWebView(RouterCredentials creds) async {
    Map<Object?, Object?>? res;
    try {
      res = await _nativeHttp
          .invokeMethod<Map<Object?, Object?>>('webViewLogin', {
        'baseUrl': _baseUrl,
        'username': creds.username,
        'password': creds.password,
        'timeoutMs': 14000,
      }).timeout(const Duration(seconds: 16));
    } on TimeoutException {
      _recordLog('WEBVIEW', _baseUrl, 408, 'timeout: WebView login timed out');
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Login to ${spec.fullName} timed out.',
        messageAr: 'انتهت مهلة تسجيل الدخول لراوتر ${spec.fullName}.',
      );
    }
    final status = (res?['status'] ?? 'error').toString();
    final msg = (res?['message'] ?? '').toString();
    final cookie = (res?['cookie'] ?? '').toString();
    _recordLog('WEBVIEW', _baseUrl, status == 'ok' ? 200 : 401, '$status: $msg');

    if (status == 'locked') {
      throw RouterException(
        code: RouterErrorCode.locked,
        messageEn: 'Router login temporarily locked: $msg',
        messageAr: 'تم قفل الدخول مؤقتاً على الراوتر ($msg).',
      );
    }
    if (status == 'session_busy') {
      throw RouterException(
        code: RouterErrorCode.sessionBusy,
        messageEn: 'Another user is logged in ($msg).',
        messageAr: 'توجد جلسة أخرى مفتوحة حالياً على الراوتر ($msg).',
      );
    }
    if (status == 'bad_credentials') {
      throw RouterException(
        code: RouterErrorCode.badCredentials,
        messageEn: 'Invalid username or password ($msg).',
        messageAr: 'اسم المستخدم أو كلمة المرور غير صحيحة ($msg).',
      );
    }
    if (status != 'ok') {
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Could not log in to ${spec.fullName}: $msg',
        messageAr: 'تعذر تسجيل الدخول لراوتر ${spec.fullName} ($msg).',
      );
    }
    if (cookie.isNotEmpty) {
      for (final part in cookie.split(';')) {
        final idx = part.indexOf('=');
        if (idx > 0) {
          final k = part.substring(0, idx).trim();
          final v = part.substring(idx + 1).trim();
          if (k.isNotEmpty && v.isNotEmpty) _cookies[k] = v;
        }
      }
    }
  }

  @override
  Future<void> logout() async {
    _loggedIn = false;
    _cookies.clear();
    _basicAuthHeader = null;
  }

  @override
  Future<RouterSnapshot> fetchAll() async {
    if (!_loggedIn) {
      if (_creds != null) {
        await login(_creds!);
      } else {
        throw RouterException(
          code: RouterErrorCode.expired,
          messageEn: 'Not logged in to ${spec.fullName}.',
          messageAr: 'غير مسجل الدخول في راوتر ${spec.fullName}.',
        );
      }
    }

    if (spec.family == RouterProtocolFamily.zyxelWeb) {
      final zyxelSnap = await _fetchZyxelDalSnapshot();
      if (zyxelSnap != null) return zyxelSnap;
    }

    // Generic authenticated telemetry scraping across vendor status pages
    String combinedText = '';
    for (final path in _statusPathsForFamily(spec.family)) {
      try {
        final resp = await _rawRequest('GET', path,
            customTimeout: const Duration(seconds: 4));
        if (resp.status == 200 && resp.body.isNotEmpty) {
          combinedText += '\n${resp.body}';
        }
      } catch (_) {}
    }

    final devices = _scrapeDevicesFromText(combinedText);
    final wanIp = _scrapeWanIp(combinedText);
    final fw = _scrapeFirmwareVersion(combinedText);
    final scrapedSsid = _scrapeSsidName(combinedText);

    return RouterSnapshot(
      info: RouterInfo(
        model: spec.fullName,
        softwareVersion: fw,
        hardwareVersion: spec.isFiberOnt ? 'GPON / Fiber ONT' : 'xDSL / Gateway',
      ),
      dsl: DslStats(
        isUp: wanIp.isNotEmpty || combinedText.isNotEmpty,
        status: spec.isFiberOnt ? 'Fiber GPON Up' : 'Connected',
        modulation: spec.isFiberOnt ? 'GPON' : 'VDSL2 / ADSL2+',
      ),
      wan: WanInfo(
        connected: wanIp.isNotEmpty,
        connectionType: spec.isFiberOnt ? 'GPON / IPoE' : 'PPPoE',
        ipv4Address: wanIp,
        gateway: spec.defaultIp,
      ),
      devices: devices,
      wifiNetworks: [
        WifiSsidConfig(
          id: 'wifi_24',
          band: '2.4',
          ssid: scrapedSsid.isNotEmpty ? scrapedSsid : '${spec.brand}_2.4G',
          radioEnabled: true,
          ssidEnabled: true,
        ),
        if (spec.has5Ghz)
          WifiSsidConfig(
            id: 'wifi_5',
            band: '5',
            ssid: '${spec.brand}_5G',
            radioEnabled: true,
            ssidEnabled: true,
          ),
      ],
      dns: DnsConfig(routerLanIp: spec.defaultIp),
      qos: const QosConfig(supported: false),
      parentalControls: const ParentalControlsState(supported: false),
      has5Ghz: spec.has5Ghz,
      radio24Enabled: true,
      radio5Enabled: spec.has5Ghz,
      fetchedAt: DateTime.now(),
    );
  }

  static String _scrapeSsidName(String text) {
    final patterns = [
      RegExp(r'''(?:ESSID|SSIDName|SSID)\s*["']?\s*[:=]\s*["']([^"'<>\r\n]{1,32})["']'''),
      RegExp(r'''<ParaName>ESSID</ParaName>\s*<ParaValue>([^<]{1,32})</ParaValue>'''),
      RegExp(r'''Transfer_meaning\(['"]ESSID['"]\s*,\s*['"]([^'"]{1,32})['"]\)'''),
      RegExp(
        r'''<td[^>]*>\s*(?:ESSID|SSID(?:\s*Name)?)\s*:?\s*</td>\s*<td[^>]*>\s*([^<\r\n]{1,32}?)\s*</td>''',
        caseSensitive: false,
      ),
    ];
    for (final re in patterns) {
      final m = re.firstMatch(text);
      if (m != null) {
        final v = m.group(1)!.trim();
        if (v.isNotEmpty && v != 'NULL') return v;
      }
    }
    return '';
  }

  Future<RouterSnapshot?> _fetchZyxelDalSnapshot() async {
    try {
      final statusResp = await _rawRequest('GET', '/cgi-bin/DAL?oid=status');
      if (statusResp.status != 200 || !statusResp.body.trim().startsWith('{')) {
        return null;
      }
      final statusJson = jsonDecode(statusResp.body) as Map<String, dynamic>;
      final objList = (statusJson['Object'] as List?) ?? const [];
      final first =
          objList.isNotEmpty && objList.first is Map ? objList.first as Map : const {};
      final devInfo =
          first['DeviceInfo'] is Map ? first['DeviceInfo'] as Map : first;

      final hostsResp = await _rawRequest('GET', '/cgi-bin/DAL?oid=lanhosts');
      final devices = <ConnectedDevice>[];
      if (hostsResp.status == 200 && hostsResp.body.trim().startsWith('{')) {
        final hJson = jsonDecode(hostsResp.body) as Map<String, dynamic>;
        final objs = (hJson['Object'] as List?) ?? const [];
        for (final o in objs) {
          if (o is! Map) continue;
          final list = (o['lanhosts'] as List?) ?? [o];
          for (final item in list) {
            if (item is! Map) continue;
            final mac = (item['PhysAddress'] ?? item['MACAddress'] ?? '')
                .toString()
                .toUpperCase();
            if (mac.isEmpty) continue;
            final ip = (item['IPAddress'] ?? '').toString();
            final name = (item['HostName'] ?? item['Name'] ?? mac).toString();
            final active = item['Active'] == true || item['Active'] == 1;
            final iface = (item['InterfaceType'] ?? '').toString().toLowerCase();
            final band = iface.contains('eth')
                ? 'lan'
                : (iface.contains('5') ? '5' : '2.4');
            devices.add(ConnectedDevice(
              mac: mac,
              ip: ip,
              hostname: name,
              online: active,
              blocked: false,
              band: band,
            ));
          }
        }
      }

      return RouterSnapshot(
        info: RouterInfo(
          model: (devInfo['ModelName'] ?? spec.fullName).toString(),
          serialNumber: (devInfo['SerialNumber'] ?? '').toString(),
          softwareVersion: (devInfo['SoftwareVersion'] ?? '').toString(),
          uptimeSeconds: int.tryParse('${devInfo['UpTime'] ?? 0}') ?? 0,
        ),
        dsl: const DslStats(isUp: true, status: 'Up', modulation: 'VDSL2'),
        wan: WanInfo(
          connected: true,
          connectionType: 'PPPoE',
          ipv4Address: (first['WANIP'] ?? '').toString(),
          gateway: spec.defaultIp,
        ),
        devices: devices,
        wifiNetworks: [
          WifiSsidConfig(
            id: 'zyxel_24',
            band: '2.4',
            ssid: '${spec.brand}_2.4G',
            radioEnabled: true,
            ssidEnabled: true,
          ),
          if (spec.has5Ghz)
            WifiSsidConfig(
              id: 'zyxel_5',
              band: '5',
              ssid: '${spec.brand}_5G',
              radioEnabled: true,
              ssidEnabled: true,
            ),
        ],
        dns: DnsConfig(routerLanIp: spec.defaultIp),
        has5Ghz: spec.has5Ghz,
        radio24Enabled: true,
        radio5Enabled: spec.has5Ghz,
        fetchedAt: DateTime.now(),
      );
    } catch (_) {
      return null;
    }
  }

  List<String> _statusPathsForFamily(RouterProtocolFamily family) {
    switch (family) {
      case RouterProtocolFamily.huaweiOnt:
        return [
          '/html/ssmp/deviceinfo/deviceinfo.asp',
          '/html/bbsp/userdevinfo/userdevinfo.asp',
          '/',
        ];
      case RouterProtocolFamily.zteLegacyWeb:
        return [
          '/status_dev_info_t.gch',
          '/status_wlan_info_t.gch',
          '/lan_dev_info_t.gch',
          '/',
        ];
      case RouterProtocolFamily.tpLinkWeb:
        return ['/status/status_deviceinfo.htm', '/mainFrame.htm', '/'];
      case RouterProtocolFamily.dlinkWeb:
        return ['/status.htm', '/info.html', '/'];
      case RouterProtocolFamily.nokiaOnt:
        return ['/status_device_info.cgi', '/lan_status.cgi', '/'];
      case RouterProtocolFamily.fiberHomeOnt:
        return ['/cgi-bin/status.cgi', '/'];
      case RouterProtocolFamily.thomsonTechnicolor:
        return ['/cgi/b/devs/ov/', '/'];
      default:
        return ['/'];
    }
  }

  static List<ConnectedDevice> _scrapeDevicesFromText(String text) {
    final seen = <String>{};
    final out = <ConnectedDevice>[];
    final pairRe = RegExp(
      r'(192\.168\.\d{1,3}\.\d{1,3})[\s\S]{0,120}?([0-9A-Fa-f]{2}(?:[:-][0-9A-Fa-f]{2}){5})',
    );
    for (final m in pairRe.allMatches(text)) {
      final ip = m.group(1)!;
      final mac = m.group(2)!.replaceAll('-', ':').toUpperCase();
      if (ip.endsWith('.1') || seen.contains(mac)) continue;
      seen.add(mac);
      out.add(ConnectedDevice(
        mac: mac,
        ip: ip,
        hostname: 'Device-$ip',
        online: true,
        blocked: false,
        band: '2.4',
      ));
    }
    return out;
  }

  static String _scrapeWanIp(String text) {
    final m = RegExp(
      r'\b(?!192\.168\.)(?!10\.)(?!127\.)(?!0\.)(?!255\.)(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3})\b',
    ).firstMatch(text);
    return m?.group(1) ?? '';
  }

  static String _scrapeFirmwareVersion(String text) {
    final m = RegExp(
      r'(?:Software|Firmware)\s*Version[^0-9A-Za-z]{1,20}([0-9A-Za-z._-]{3,32})',
      caseSensitive: false,
    ).firstMatch(text);
    return m?.group(1) ?? '';
  }

  RouterException _openWebPanelHint(String featureAr, String featureEn) {
    return RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          '$featureEn via native API is currently optimized for ZTE Lua V9+ and Huawei ATP routers. For ${spec.fullName}, open the built-in Web Admin Panel from Tools -> Open Router Web Panel.',
      messageAr:
          'تعديل $featureAr عبر الـ API المباشر مخصص لراوترات ZTE و Huawei ATP. لراوتر ${spec.fullName} يمكنك فتح لوحة الراوتر الكاملة من تبويب الأدوات.',
    );
  }

  @override
  Future<void> reboot() async {
    if (spec.family == RouterProtocolFamily.zyxelWeb) {
      await _rawRequest(
        'POST',
        '/cgi-bin/DAL?oid=REBOOT${_zyxelSessionKey != null ? '&sessionkey=$_zyxelSessionKey' : ''}',
        body: '{}',
        contentType: 'application/json',
      );
      _loggedIn = false;
      return;
    }
    if (spec.family == RouterProtocolFamily.zteLegacyWeb) {
      String sessionTok = '';
      try {
        final pg = await _rawRequest(
          'GET',
          '/getpage.gch?pid=1002&nextpage=manager_dev_conf_t.gch',
          customTimeout: const Duration(seconds: 5),
        );
        final m = RegExp(r'''_SESSION_TOKEN["']?\s*(?:value=|[:=])\s*["']([^"']+)["']''')
            .firstMatch(pg.body);
        if (m != null) sessionTok = m.group(1)!;
      } catch (_) {}
      try {
        await _rawRequest(
          'POST',
          '/getpage.gch?pid=1002&nextpage=manager_dev_conf_t.gch',
          body:
              'IF_ACTION=devrestart&IF_ERRORSTR=SUCC&IF_ERRORPARAM=SUCC&IF_ERRORTYPE=-1&flag=1${sessionTok.isNotEmpty ? '&_SESSION_TOKEN=${Uri.encodeComponent(sessionTok)}' : ''}',
          contentType: 'application/x-www-form-urlencoded',
          customTimeout: const Duration(seconds: 6),
        );
      } catch (_) {}
      _loggedIn = false;
      return;
    }
    throw _openWebPanelHint('إعادة التشغيل', 'Reboot');
  }

  @override
  Future<void> setDeviceBlocked(String mac, bool blocked,
          {String allowedFrom = '04:00', String allowedTo = '04:01'}) async =>
      throw _openWebPanelHint('حظر الأجهزة', 'Device Blocking');

  @override
  Future<void> setDeviceBandPreference(
          String mac, DeviceBandPreference preference,
          {String? hostname}) async =>
      throw _openWebPanelHint('تخصيص التردد 2.4/5GHz', 'Per-Device Band Lock');

  @override
  Future<void> updateWifiSsid(
          {required String id,
          required String ssid,
          required bool hidden,
          required String security,
          required bool isolate,
          String? newPassword,
          bool? ssidEnabled}) async =>
      throw _openWebPanelHint('إعدادات الواي فاي', 'Wi-Fi SSID Settings');

  @override
  Future<void> updateWifiRadioAndSpeed(
          {required String id,
          required String speedRate,
          required int channel,
          required String width,
          required int powerPct}) async =>
      throw _openWebPanelHint('تحديد سرعة الواي فاي', 'Wi-Fi Radio & Speed');

  @override
  Future<void> setWifiRadioEnabled(bool enabled) async =>
      throw _openWebPanelHint('تشغيل/إيقاف الواي فاي', 'Wi-Fi Radio Toggle');

  @override
  Future<void> setWifiBands(
          {required bool enable24, required bool enable5}) async =>
      throw _openWebPanelHint('تبديل ترددات الواي فاي', 'Wi-Fi Band Switcher');

  @override
  Future<void> updateDns(
          {required String primaryDns,
          required String secondaryDns,
          required bool useIspDefault}) async =>
      throw _openWebPanelHint('تغيير DNS', 'DNS Settings');

  @override
  Future<void> setQosEnabled(bool enabled) async =>
      throw _openWebPanelHint('جودة الخدمة QoS', 'QoS Engine');

  @override
  Future<void> setGlobalSpeedCap(double? maxMbps) async =>
      throw _openWebPanelHint('الحد الأقصى للسرعة', 'Global Speed Cap');

  @override
  Future<void> applyQosPresetMode(QosPresetMode mode,
          {String? priorityMac,
          double? totalLineMbps,
          List<String> onlineDeviceMacs = const []}) async =>
      throw _openWebPanelHint('أوضاع QoS', 'QoS Preset Modes');

  @override
  Future<void> setDeviceQos(
          {required String mac,
          double? downloadMbps,
          double? uploadMbps,
          required DevicePriority priority,
          String? hostname}) async =>
      throw _openWebPanelHint('سرعة وأولوية الجهاز', 'Per-Device Speed & Priority');

  @override
  Future<void> saveParentalRule(ParentalRule rule) async =>
      throw _openWebPanelHint('الرقابة الأبوية', 'Parental Controls');

  @override
  Future<void> deleteParentalRule(String ruleId) async =>
      throw _openWebPanelHint('حذف قاعدة الرقابة الأبوية', 'Delete Parental Rule');

  @override
  Future<void> addGlobalBlockedUrl(
          {required String name, required String url}) async =>
      throw _openWebPanelHint('حظر المواقع', 'Global URL Blocker');

  @override
  Future<void> deleteGlobalBlockedUrl(String ruleId) async =>
      throw _openWebPanelHint('إلغاء حظر موقع', 'Unblock URL');

  @override
  Future<void> reconnectPppoe() async =>
      throw _openWebPanelHint('تجديد الـ IP', 'PPPoE Reconnect');

  @override
  Future<void> changeAdminPassword(String oldPassword, String newPassword) async =>
      throw _openWebPanelHint('تغيير كلمة مرور الأدمن', 'Admin Password Change');
}
