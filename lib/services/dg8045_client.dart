import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../models/router_models.dart';
import 'router_client.dart';

/// Real HTTP/HTTPS API client for Huawei Home Gateway VDSL routers:
/// Huawei DG8045 (Vodafone Egypt / WE), HG630 V2, and HG633.
class Dg8045Client implements RouterClient {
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
  final Map<String, String> _cookies = {};
  final List<ApiLogEntry> _logs = [];

  String _baseUrl = 'http://192.168.1.1';
  String _csrfParam = '';
  String _csrfToken = '';
  RouterCredentials? _credentials;

  Dg8045Client({HttpClient? httpClient})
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

  /// Computes the Huawei Home Gateway login password hash:
  /// sha256(username + base64(sha256_hex(password)) + csrf_param + csrf_token)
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

  /// Unwraps Huawei's anti-JSON-hijacking prefix: `while(1); /*{...}*/`
  static dynamic unwrapJson(String rawText) {
    final trimmed = rawText.trim();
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

  // ---- Low-level HTTP transport

  Future<_HttpReply> _rawRequest(
    String method,
    String path, {
    String? body,
    String? contentType,
    Duration timeout = const Duration(seconds: 20),
    int redirectDepth = 0,
  }) async {
    final uri = Uri.parse('$_baseUrl$path');
    try {
      final req = await _http.openUrl(method, uri).timeout(timeout);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader,
          'application/json, text/javascript, */*; q=0.01');
      req.headers.set('X-Requested-With', 'XMLHttpRequest');
      req.headers.set(HttpHeaders.refererHeader, '$_baseUrl$_adminPage');
      req.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36',
      );
      if (_cookies.isNotEmpty) {
        final cookieHeader =
            _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
        req.headers.set(HttpHeaders.cookieHeader, cookieHeader);
      }
      if (body != null) {
        req.headers.set(
          HttpHeaders.contentTypeHeader,
          contentType ?? 'application/json; charset=UTF-8',
        );
        final bytes = utf8.encode(body);
        req.contentLength = bytes.length;
        req.add(bytes);
      }

      final res = await req.close().timeout(timeout);
      for (final c in res.cookies) {
        if (c.value.isNotEmpty) {
          _cookies[c.name] = c.value;
        }
      }
      // Also parse raw set-cookie headers in case router uses non-standard format
      final rawSetCookies = res.headers[HttpHeaders.setCookieHeader];
      if (rawSetCookies != null) {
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

      final text = await res.transform(utf8.decoder).join().timeout(timeout);

      // Follow same-host HTTP->HTTPS redirect on root page automatically
      if ((res.statusCode == 301 || res.statusCode == 302) &&
          redirectDepth < 2 &&
          path == '/') {
        final loc = res.headers.value(HttpHeaders.locationHeader);
        if (loc != null && loc.startsWith('https://')) {
          final target = Uri.parse(loc);
          _baseUrl =
              '${target.scheme}://${target.host}${target.hasPort ? ':${target.port}' : ''}';
          _log(method, path, 'Redirected to $_baseUrl',
              statusCode: res.statusCode);
          return await _rawRequest(
            method,
            target.path.isEmpty ? '/' : target.path,
            body: body,
            contentType: contentType,
            timeout: timeout,
            redirectDepth: redirectDepth + 1,
          );
        }
      }

      _log(
        method,
        path,
        text.length > 120 ? '${text.substring(0, 120)}...' : text,
        statusCode: res.statusCode,
        isError: res.statusCode >= 400,
      );
      return _HttpReply(statusCode: res.statusCode, text: text);
    } on SocketException catch (e) {
      _log(method, path, 'SocketException: ${e.message}', isError: true);
      throw const RouterException(
        code: RouterErrorCode.unreachable,
        messageEn:
            'Cannot reach the router. Make sure you are connected to the router Wi-Fi and check the IP address (usually 192.168.1.1).',
        messageAr:
            'تعذر الوصول للراوتر. تأكد من اتصالك بشبكة الواي فاي الخاصة بالراوتر وتأكد من عنوان الـ IP (عادة 192.168.1.1).',
      );
    } on TimeoutException {
      _log(method, path, 'Timeout', isError: true);
      throw const RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Router took too long to respond. Please try again.',
        messageAr: 'الراوتر لم يستجب في الوقت المحدد. حاول مرة أخرى.',
      );
    } on HandshakeException catch (e) {
      _log(method, path, 'TLS HandshakeException: ${e.message}', isError: true);
      throw const RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Secure connection to router failed.',
        messageAr: 'فشل الاتصال الآمن بالراوتر.',
      );
    }
  }

  Future<void> _loadCsrf(String path) async {
    final reply = await _rawRequest('GET', path);
    final extracted = extractCsrfFromHtml(reply.text);
    if (extracted != null) {
      _csrfParam = extracted.param;
      _csrfToken = extracted.token;
      return;
    }
    if (path != '/html/index.html') {
      final fallback = await _rawRequest('GET', '/html/index.html');
      final extracted2 = extractCsrfFromHtml(fallback.text);
      if (extracted2 != null) {
        _csrfParam = extracted2.param;
        _csrfToken = extracted2.token;
        return;
      }
    }
    throw const RouterException(
      code: RouterErrorCode.unsupported,
      messageEn:
          'Could not find Huawei DG8045 security token on this address. Verify this is a DG8045/HG630/HG633 router.',
      messageAr:
          'لم يتم العثور على رمز الأمان الخاص براوتر Huawei DG8045. تأكد من عنوان الراوتر أو الموديل.',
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
    final decoded = unwrapJson(r.text);
    final map = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{};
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
        messageEn: 'Router endpoint $path is not available (HTTP ${res.statusCode}).',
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

  // ---- Authentication

  @override
  Future<void> login(RouterCredentials credentials) async {
    _credentials = null;
    _cookies.clear();

    final clean = credentials.cleanHost;
    final candidates = clean.startsWith('http://') || clean.startsWith('https://')
        ? [clean]
        : ['http://$clean', 'https://$clean'];

    Object? lastErr;
    for (final base in candidates) {
      _baseUrl = base;
      try {
        await _loadCsrf('/');
        lastErr = null;
        break;
      } catch (e) {
        lastErr = e;
      }
    }
    if (lastErr != null) {
      if (lastErr is RouterException) throw lastErr;
      throw const RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Unable to reach router at this IP address.',
        messageAr: 'تعذر الاتصال بالراوتر على هذا العنوان.',
      );
    }

    Map<String, dynamic> reply = {};
    for (var attempt = 0; attempt < 2; attempt++) {
      final hash = computeLoginHash(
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
      if (category.isNotEmpty || !_csrfErrorCodes.contains(errCode)) {
        break;
      }
      await _loadCsrf('/');
    }

    final category = _str(reply['errorCategory']);
    if (category != 'ok' && category.isNotEmpty) {
      if (category.startsWith('Three_time_err')) {
        final mins = _intVal(reply['waitTime']) ?? 1;
        throw RouterException(
          code: RouterErrorCode.locked,
          messageEn:
              'Too many wrong login attempts. Router is locked for $mins minute(s).',
          messageAr:
              'تم إدخال كلمة المرور خطأ عدة مرات. الراوتر مقفول مؤقتاً لمدة $mins دقيقة.',
          waitSeconds: mins * 60,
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
      throw const RouterException(
        code: RouterErrorCode.badCredentials,
        messageEn:
            'Wrong username or password. Check the sticker on the back of your DG8045 router.',
        messageAr:
            'اسم المستخدم أو كلمة المرور غير صحيحة. راجع الملصق الموجود خلف راوتر DG8045.',
      );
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

    return RouterSnapshot(
      info: info,
      dsl: dsl,
      wan: wan,
      devices: devices,
      wifiNetworks: wifi,
      dns: dns,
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

    final countryRaw = _str(w['RegulatoryDomain']);
    final country =
        (countryRaw.isEmpty || countryRaw == 'Other') ? 'EG' : countryRaw;
    final wmm = w.containsKey('WMMEnable') ? _boolVal(w['WMMEnable']) : true;

    final Map<String, dynamic> config2g;
    if (speedRate == 'default' || speedRate == '0') {
      config2g = {
        'ID': w['ID'],
        'country': country,
        'power': powerPct,
        'mode': 'b/g/n',
        'channel': channel,
        'wmm': wmm,
        'nmcs': w['X_Wlan11NHtMcs'] ?? 33,
        'nbw': width,
        'ngi': w['X_Wlan11NGIControl'] ?? 'Auto',
      };
    } else {
      // Proven DG8045 / HG630 V2 speed limiting method via 802.11 b/g PHY rate cap
      config2g = {
        'ID': w['ID'],
        'country': country,
        'power': powerPct,
        'mode': 'b/g',
        'channel': channel,
        'wmm': wmm,
        'rate': speedRate,
      };
    }

    try {
      await _postJson('/api/ntwk/WlanBasic', {
        'action': 'SendSettings',
        'data': {'config2g': config2g},
      });
    } on RouterException catch (e) {
      // Changing Wi-Fi rate/channel temporarily drops the Wi-Fi connection before reply finishes.
      if (e.code != RouterErrorCode.unreachable) rethrow;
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
}

class _HttpReply {
  final int statusCode;
  final String text;
  const _HttpReply({required this.statusCode, required this.text});
}
