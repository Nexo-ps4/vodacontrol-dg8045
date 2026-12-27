import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../models/router_models.dart';
import 'router_client.dart';

/// Full HTTP/HTTPS Lua/XML (V9+) driver for the Vodafone Egypt
/// **ZTE ZXHN H1601P** (Wi-Fi 6 Dual-Band VDSL2) router and sibling ZTE
/// Home Gateways (H188A / H168N / H267A / H3601P / F670L).
class ZteH1601pClient implements RouterClient {
  static const MethodChannel _nativeHttp =
      MethodChannel('com.vodacontrol.dg8045/http');

  final Duration timeout;
  final bool useNativeTransport;
  final String? preferredBaseUrl;
  final HttpClient _http;

  String _baseUrl = 'http://192.168.1.1';
  RouterCredentials? _creds;
  final Map<String, String> _cookies = {'_TESTCOOKIESUPPORT': '1'};

  String _sessionToken = '';
  String _sessionTmpToken = '';
  bool _getEncode = false;
  bool _setEncode = false;
  bool _integCheck = false;
  String? _rsaPubKeyPem;

  bool _loggedIn = false;
  Future<void>? _reauthInFlight;
  final List<ApiLogEntry> _logs = [];

  // Cached raw ZTE state for safe read-modify-write mutations
  List<_ZteRadioRaw> _lastRadios = [];
  _ZteOnOffRaw? _lastOnOff;
  List<_ZteRfRaw> _lastRfConfigs = [];
  List<_ZteSsidRaw> _lastSsids = [];
  Map<String, String> _lastDhcpFields = {};
  String _lastWanInstId = '';
  String _lastWanUplink = '1';

  // Dynamic menuView -> menuData tag discovery (supports H1601P, H188A V2/V2.1/V6, H288A, F670L, etc.)
  final Set<String> _discoveredMenuViews = {};
  final Set<String> _missingViews = {};
  final List<String> _shellLuaTags = [];
  final Map<String, List<String>> _viewDataTags = {};
  String _wlanOnOffView = 'wlanBasic';
  String _wlanOnOffTag = 'wlan_wlanbasiconoff_lua.lua';
  String _wlanSsidView = 'wlanBasic';
  String _wlanSsidTag = 'wlan_wlansssidconf_lua.lua';
  String _wlanRfView = 'wlanBasic';
  String _wlanRfTag = 'wlan_wlanbasicadconf_lua.lua';
  String _dhcpView = 'lanMgrIpv4';
  String _dhcpTag = 'Localnet_LanMgrIpv4_DHCPBasicCfg_lua.lua';
  String _wanStatusTag = 'wan_internetstatus_lua.lua';
  String _wlanMacRuleTag = 'wlan_macfilterrule_lua.lua';
  String _wlanMacAclTag = 'wlan_macfilteraclpolicy_lua.lua';

  ZteH1601pClient({
    this.timeout = const Duration(seconds: 9),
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

  // ─────────────────────────── Pure helpers (unit-tested) ───────────────────────────

  /// ZTE Lua/XML login password hash: lowercase hex SHA-256(password + loginToken).
  static String computeLoginHash(String password, String loginToken) {
    return sha256.convert(utf8.encode('$password$loginToken')).toString();
  }

  /// Extracts `<ajax_response_xml_root>TOKEN</ajax_response_xml_root>` text.
  static String extractLoginToken(String xml) {
    final m = RegExp(
      r'<ajax_response_xml_root[^>]*>\s*([^<\s]+)\s*</ajax_response_xml_root>',
      caseSensitive: false,
    ).firstMatch(xml);
    if (m != null) return m.group(1)!.trim();
    final fallback = RegExp(r'>([A-Za-z0-9_\-]{4,})<').firstMatch(xml);
    return fallback?.group(1)?.trim() ?? '';
  }

  /// Parses all `<Instance>...</Instance>` blocks inside a named ZTE XML object tag
  /// (e.g. `OBJ_WLANAP_ID`), returning a list of `ParaName -> ParaValue` maps.
  static List<Map<String, String>> parseXmlObject(
      String xml, String objectTag) {
    final blockRe = RegExp(
      '<$objectTag[^>]*>([\\s\\S]*?)</$objectTag>',
      caseSensitive: false,
    );
    final block = blockRe.firstMatch(xml);
    if (block == null) return const [];
    final raw = parseXmlInstances(block.group(1)!);
    final prefix = '$objectTag.';
    for (final m in raw) {
      final extra = <String, String>{};
      for (final entry in m.entries) {
        if (entry.key.startsWith(prefix)) {
          final shortKey = entry.key.substring(prefix.length);
          extra.putIfAbsent(shortKey, () => entry.value);
          if (shortKey == '_OBJ_InstID') {
            extra.putIfAbsent('_InstID', () => entry.value);
          }
        } else if (entry.key == '_OBJ_InstID') {
          extra.putIfAbsent('_InstID', () => entry.value);
        }
      }
      if (extra.isNotEmpty) m.addAll(extra);
    }
    return raw;
  }

  /// Parses `<Instance>` blocks from an XML fragment into maps.
  static List<Map<String, String>> parseXmlInstances(String fragment) {
    final instRe =
        RegExp(r'<Instance>([\s\S]*?)</Instance>', caseSensitive: false);
    final pairRe = RegExp(
      r'<ParaName>([^<]*)</ParaName>\s*<ParaValue>([\s\S]*?)</ParaValue>',
      caseSensitive: false,
    );
    final out = <Map<String, String>>[];
    for (final m in instRe.allMatches(fragment)) {
      final map = <String, String>{};
      for (final p in pairRe.allMatches(m.group(1)!)) {
        final k = _decodeXmlEntities(p.group(1)!.trim());
        final v = _decodeXmlEntities(p.group(2)!.trim());
        map[k] = v;
      }
      if (map.isNotEmpty) out.add(map);
    }
    return out;
  }

  /// Extracts any `<encode>Field1,Field2</encode>` field names from ZTE XML.
  static Set<String> extractEncodedFields(String xml) {
    final m = RegExp(r'<encode>([^<]+)</encode>', caseSensitive: false)
        .firstMatch(xml);
    if (m == null) return const {};
    return m
        .group(1)!
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
  }

  /// Decodes JavaScript `\xHH` hex escape sequences (e.g. `\x73\x74\x39` -> `st9`)
  /// used by ZTE V9+ firmware in `_sessionTOKEN` and `_sessionTmpToken`.
  static String unescapeJsHex(String raw) {
    if (!raw.contains(r'\x') && !raw.contains(r'\X')) return raw;
    return raw.replaceAllMapped(
      RegExp(r'\\[xX]([0-9a-fA-F]{2})'),
      (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
    );
  }

  /// Extracts `_sessionTOKEN` and `_sessionTmpToken` from ZTE HTML/JS/XML.
  static ({String? sessionToken, String? tmpToken}) extractTokensFromText(
      String body) {
    String? st;
    String? tmp;
    final m1 = RegExp(
      r'''_sessionTOKEN\s*[:=]\s*["']([^"']+)["']''',
    ).firstMatch(body);
    if (m1 != null) st = unescapeJsHex(m1.group(1)!).trim();

    if (st == null || st.isEmpty) {
      final m1x = RegExp(r'<_sessionTOKEN>([^<]+)</_sessionTOKEN>')
          .firstMatch(body);
      if (m1x != null) st = unescapeJsHex(m1x.group(1)!).trim();
    }

    if (st == null || st.isEmpty) {
      final m1p = RegExp(
        r'<ParaName>_sessionTOKEN</ParaName>\s*<ParaValue>([^<]+)</ParaValue>',
      ).firstMatch(body);
      if (m1p != null) st = unescapeJsHex(m1p.group(1)!).trim();
    }

    if (st == null || st.isEmpty) {
      final m1i = RegExp(
        r'''name=["']_sessionTOKEN["'][^>]*value=["']([^"']+)["']''',
        caseSensitive: false,
      ).firstMatch(body);
      if (m1i != null) st = unescapeJsHex(m1i.group(1)!).trim();
    }

    final m2 = RegExp(
      r'''_sessionTmpToken\s*[:=]\s*["']([^"']+)["']''',
    ).firstMatch(body);
    if (m2 != null) tmp = unescapeJsHex(m2.group(1)!).trim();

    if (tmp == null || tmp.isEmpty) {
      final m2x = RegExp(r'<_sessionTmpToken>([^<]+)</_sessionTmpToken>')
          .firstMatch(body);
      if (m2x != null) tmp = unescapeJsHex(m2x.group(1)!).trim();
    }

    return (
      sessionToken: (st != null && st.isNotEmpty) ? st : null,
      tmpToken: (tmp != null && tmp.isNotEmpty) ? tmp : null,
    );
  }

  /// Checks if a ZTE XML payload reports `SessionTimeout`.
  static bool isSessionTimeout(String body) {
    return body.contains('SessionTimeout') ||
        body.contains('<IF_ERRORSTR>SessionTimeout</IF_ERRORSTR>');
  }

  /// Checks if a ZTE `menuView` response returned the built-in 404 HTML template
  /// (`<title>404 Not Found</title>` + `tipLayer` / `blackMask`) for a view tag
  /// that does not exist or is disabled for the current user role.
  static bool isViewNotFound(String body) {
    final low = body.toLowerCase();
    return low.contains('<title>404 not found</title>') ||
        (low.contains('404 not found') &&
            (low.contains('tiplayer') ||
                low.contains('blackmask') ||
                low.contains('<html')));
  }

  /// Extracts a non-SUCC `<IF_ERRORSTR>` message if present.
  static String? extractXmlError(String body) {
    final m = RegExp(r'<IF_ERRORSTR>([^<]+)</IF_ERRORSTR>',
            caseSensitive: false)
        .firstMatch(body);
    if (m == null) return null;
    final val = m.group(1)!.trim();
    if (val.isEmpty ||
        val.toUpperCase() == 'SUCC' ||
        val.toUpperCase() == 'SUCCESS' ||
        val == '0') {
      return null;
    }
    return val;
  }

  /// JS `encodeURIComponent`-compatible form serializer matching ZTE's `Check` hash.
  static String encodeZteForm(List<MapEntry<String, String>> fields) {
    return fields
        .map((e) =>
            '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}')
        .join('&');
  }

  static String _decodeXmlEntities(String s) {
    var out = s
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll('&#39;', "'");
    // Decode decimal numeric XML entities (e.g. &#32; &#45; &#95;)
    if (out.contains('&#')) {
      out = out.replaceAllMapped(RegExp(r'&#(\d+);'), (m) {
        final code = int.tryParse(m.group(1)!);
        return code != null ? String.fromCharCode(code) : m.group(0)!;
      });
      out = out.replaceAllMapped(RegExp(r'&#[xX]([0-9a-fA-F]+);'), (m) {
        final code = int.tryParse(m.group(1)!, radix: 16);
        return code != null ? String.fromCharCode(code) : m.group(0)!;
      });
    }
    out = out.replaceAll('&amp;', '&');
    return unescapeJsHex(out);
  }

  static String normalizeMac(String mac) {
    final hex = mac.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
    if (hex.length != 12) return mac.toUpperCase();
    return List.generate(6, (i) => hex.substring(i * 2, i * 2 + 2)).join(':');
  }

  // ─────────────────────────── Shell crypto & menu discovery ───────────────────────────

  /// Extracts every `menuData` `.lua` tag advertised by a ZTE `menuView` HTML response.
  static List<String> extractAdvertisedLuaTags(String html) {
    final found = <String>{};
    // Pattern 1: _type=menuData&_tag=foo_lua.lua (including HTML-escaped &amp; or JS-escaped \/)
    final re1 = RegExp(
      r'_type=menuData(?:&amp;|&)_tag=([A-Za-z0-9_.\-]+\.lua)',
      caseSensitive: false,
    );
    for (final m in re1.allMatches(html)) {
      final tag = m.group(1)!.trim();
      if (tag.isNotEmpty) found.add(tag);
    }
    // Pattern 2: quoted *_lua.lua or *_m.lua identifiers in ZTE template JS
    final re2 = RegExp(
      r'''["']([A-Za-z0-9_]+(?:_lua|_m)\.lua)["']''',
      caseSensitive: false,
    );
    for (final m in re2.allMatches(html)) {
      final tag = m.group(1)!.trim();
      if (tag.isNotEmpty) found.add(tag);
    }
    return found.toList();
  }

  /// Extracts candidate `menuView` tag IDs from ZTE shell HTML / `menuTreeObj` JS.
  static Set<String> extractMenuViewIds(String html) {
    final found = <String>{};
    // Pattern 1: explicit _type=menuView&_tag=XYZ
    final re1 = RegExp(
      r'_type=menuView(?:&amp;|&)_tag=([A-Za-z0-9_]+)',
      caseSensitive: false,
    );
    for (final m in re1.allMatches(html)) {
      found.add(m.group(1)!.trim());
    }
    // Pattern 2: real camelCase ZTE menuTreeObj keys (must start lowercase to skip JS classes/constants)
    final re2 = RegExp(
      r'''["']((?:wlan|localNet|lanMgr|lanIpv|dhcp|statusMgr|dslWan|ethWan|ethSfp|parentCtrl|urlFilter|qos|reboot|devMgr|sysMgr|accountMgr|homePage)[A-Za-z0-9_]*)["']\s*:\s*\{''',
    );
    for (final m in re2.allMatches(html)) {
      final id = m.group(1)!.trim();
      if (id.length >= 5 && id.length <= 32 && !id.endsWith('.lua')) {
        found.add(id);
      }
    }
    return found;
  }

  void _inspectShellHtml(String html) {
    final tk = extractTokensFromText(html);
    if (tk.sessionToken != null && tk.sessionToken!.isNotEmpty) {
      _sessionToken = tk.sessionToken!;
    }
    if (tk.tmpToken != null && tk.tmpToken!.isNotEmpty) {
      _sessionTmpToken = tk.tmpToken!;
    }

    // Collect any menuView tags advertised in shell / menuTree HTML
    if (html.contains('menuView') ||
        html.contains('menuTree') ||
        html.contains('wlanBasic') ||
        html.contains('wlanConfig') ||
        html.contains('localNetStatus') ||
        html.contains('statusMgr') ||
        html.contains('rebootAndReset')) {
      _discoveredMenuViews.addAll(extractMenuViewIds(html));
    }

    // Extract RSA SPKI public key if embedded
    final pemMatch = RegExp(
      r'-----BEGIN PUBLIC KEY-----[\s\S]*?-----END PUBLIC KEY-----',
    ).firstMatch(html);
    if (pemMatch != null) {
      _rsaPubKeyPem = pemMatch.group(0)!.replaceAll(r'\n', '\n');
    }

    // Parse commConf = JSON.parse('...')
    for (final pattern in [
      RegExp(r"commConf\s*=\s*JSON\.parse\('([^']+)'\)"),
      RegExp(r'commConf\s*=\s*JSON\.parse\("([^"]+)"\)'),
    ]) {
      final m = pattern.firstMatch(html);
      if (m != null) {
        try {
          final map = jsonDecode(m.group(1)!) as Map<String, dynamic>;
          _getEncode = map['getEncode'] == true;
          _setEncode = map['setEncode'] == true;
          _integCheck = map['IntegCheck'] == true;
          return;
        } catch (_) {}
      }
    }

    // If explicit crypto JS markers exist without commConf JSON
    if (pemMatch != null ||
        html.contains('asyEncode') ||
        html.contains('encodeParaValue')) {
      _getEncode = html.contains('getEncode') ? true : _getEncode;
      _setEncode = html.contains('setEncode') ? true : _setEncode;
      _integCheck = html.contains('IntegCheck') ? true : _integCheck;
    }
  }

  Future<String> _maybeDecryptField(
    String value,
    bool encoded, {
    String? decryptToken,
  }) async {
    final tok = (decryptToken != null && decryptToken.isNotEmpty)
        ? decryptToken
        : _sessionTmpToken;
    if (!encoded || value.isEmpty || tok.isEmpty) return value;
    if (useNativeTransport) {
      try {
        final dec = await _nativeHttp.invokeMethod<String>('zteAesDecrypt', {
          'ciphertext': value,
          'token': tok,
        });
        if (dec != null && dec.isNotEmpty) return dec;
      } catch (_) {}
    }
    return value;
  }

  /// Encrypts multiple ZTE POST fields using a SINGLE shared random AES key/IV
  /// and returns one RSA-wrapped `encode` key so ZTE firmware can decrypt all fields cleanly.
  Future<({Map<String, String> values, String? encodeKey})> _maybeEncryptBatch(
    Map<String, String> plainFields, {
    required bool encrypt,
  }) async {
    if (!encrypt || plainFields.isEmpty || !useNativeTransport) {
      return (values: plainFields, encodeKey: null);
    }
    try {
      final res = await _nativeHttp
          .invokeMethod<Map<Object?, Object?>>('zteAesEncryptBatch', {
        'fields': plainFields,
        'rsaPubKeyPem': _rsaPubKeyPem,
      });
      if (res != null) {
        final rawMap = res['fields'];
        final enc = (res['encode'] ?? '').toString();
        if (rawMap is Map && enc.isNotEmpty) {
          final out = <String, String>{};
          rawMap.forEach((k, v) => out[k.toString()] = v.toString());
          if (out.length == plainFields.length) {
            return (values: out, encodeKey: enc);
          }
        }
      }
    } catch (_) {}
    return (values: plainFields, encodeKey: null);
  }

  Future<String?> _computeCheckHeader(String body) async {
    if (!_integCheck || !useNativeTransport) return null;
    try {
      final digestHex = sha256.convert(utf8.encode(body)).toString();
      return await _nativeHttp.invokeMethod<String>('zteRsaEncrypt', {
        'plaintext': digestHex,
        'rsaPubKeyPem': _rsaPubKeyPem,
      });
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────── HTTP Transport ───────────────────────────

  void _recordLog(String method, String path, int? status, String summary) {
    _logs.insert(
      0,
      ApiLogEntry(
        timestamp: DateTime.now(),
        method: method,
        path: path,
        statusCode: status,
        summary: () {
          final maxLen = (method == 'DISCOVER' || method == 'WEBVIEW') ? 480 : 260;
          return summary.length > maxLen ? '${summary.substring(0, maxLen)}...' : summary;
        }(),
      ),
    );
    if (_logs.length > 120) _logs.removeLast();
  }

  String _cookieHeader() {
    final isHttps = _baseUrl.startsWith('https://');
    if (isHttps) {
      _cookies.remove('_TESTCOOKIESUPPORT');
      _cookies.putIfAbsent('_TESTCOOKIESUPPORT_HTTPS_', () => '1');
    } else {
      _cookies.putIfAbsent('_TESTCOOKIESUPPORT', () => '1');
    }
    return _cookies.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  void _absorbSetCookies(Iterable<String> rawHeaders) {
    final setInThisResp = <String>{};
    for (final raw in rawHeaders) {
      final parts = raw.split(';');
      final firstPart = parts.first.trim();
      final idx = firstPart.indexOf('=');
      if (idx <= 0) continue;
      final name = firstPart.substring(0, idx).trim();
      final val = firstPart.substring(idx + 1).trim();
      if (name.isEmpty) continue;
      final lowRaw = raw.toLowerCase();
      final isExpired = lowRaw.contains('max-age=0') ||
          lowRaw.contains('expires=thu, 01 jan 1970') ||
          lowRaw.contains('expires=thu, 01-jan-1970');
      if (val.isEmpty || val.toLowerCase() == 'deleted' || isExpired) {
        if (name != '_TESTCOOKIESUPPORT' &&
            name != '_TESTCOOKIESUPPORT_HTTPS_' &&
            !setInThisResp.contains(name)) {
          _cookies.remove(name);
        }
      } else {
        _cookies[name] = val;
        setInThisResp.add(name);
      }
    }
  }

  Future<({int status, String body, String location})> _rawRequest(
    String method,
    String path, {
    String? formBody,
    Map<String, String>? extraHeaders,
    Duration? customTimeout,
    bool isAjax = true,
  }) async {
    final uri = path.startsWith('http://') || path.startsWith('https://')
        ? Uri.parse(path)
        : Uri.parse('$_baseUrl$path');
    final effTimeout = customTimeout ?? timeout;

    final headers = <String, String>{
      'Accept': isAjax
          ? 'application/xml, text/xml, application/json, text/html, */*'
          : 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
      'Referer': '$_baseUrl/',
      if (isAjax) 'Origin': _baseUrl,
      if (isAjax) 'X-Requested-With': 'XMLHttpRequest',
    };
    final cookieStr = _cookieHeader();
    if (cookieStr.isNotEmpty) headers['Cookie'] = cookieStr;
    if (formBody != null) {
      headers['Content-Type'] =
          'application/x-www-form-urlencoded; charset=UTF-8';
    }
    if (extraHeaders != null) headers.addAll(extraHeaders);

    if (useNativeTransport) {
      try {
        final raw = await _nativeHttp
            .invokeMethod<Map<Object?, Object?>>('request', {
          'url': uri.toString(),
          'method': method,
          'headers': headers,
          'body': formBody != null ? Uint8List.fromList(utf8.encode(formBody)) : null,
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
          messageEn: 'Cannot reach ZTE router at $_baseUrl ($msg).',
          messageAr: 'تعذر الاتصال براوتر ZTE على $_baseUrl ($msg).',
        );
      } on TimeoutException {
        _recordLog(method, path, null, 'Timeout');
        throw RouterException(
          code: RouterErrorCode.unreachable,
          messageEn: 'Connection to ZTE router ($_baseUrl) timed out.',
          messageAr: 'انتهت مهلة الاتصال براوتر ZTE ($_baseUrl).',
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
        messageEn: 'Connection to ZTE router ($_baseUrl) timed out.',
        messageAr: 'انتهت مهلة الاتصال براوتر ZTE ($_baseUrl).',
      );
    } on SocketException catch (e) {
      _recordLog(method, path, null, e.message);
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Cannot reach ZTE router at $_baseUrl (${e.message}).',
        messageAr: 'تعذر الاتصال براوتر ZTE على $_baseUrl (${e.message}).',
      );
    }
  }

  // ─────────────────────────── Scheme Probing & Detection ───────────────────────────

  /// Non-destructive parallel probe to detect whether [host] is a ZTE Lua/XML router
  /// and which scheme (`http://` vs `https://`) responds immediately.
  static Future<({bool isZte, String? baseUrl})> probeHost(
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

    // Race HTTP and HTTPS concurrently so routers with dropped port 443
    // (such as ZTE ZXHN H188A on HTTP port 80) respond in milliseconds instead of waiting for TCP timeout.
    final completer = Completer<({bool isZte, String? baseUrl})>();
    var remaining = candidates.length;
    ({bool isZte, String? baseUrl})? nonZteResult;

    for (final base in candidates) {
      _probeSingleBase(base, useNativeTransport: useNativeTransport).then((r) {
        if (completer.isCompleted) return;
        if (r.isZte) {
          completer.complete(r);
          return;
        }
        if (r.baseUrl != null) {
          nonZteResult ??= r;
        }
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(nonZteResult ?? (isZte: false, baseUrl: null));
        }
      }).catchError((_) {
        remaining--;
        if (remaining == 0 && !completer.isCompleted) {
          completer.complete(nonZteResult ?? (isZte: false, baseUrl: null));
        }
      });
    }

    return completer.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () => nonZteResult ?? (isZte: false, baseUrl: null),
    );
  }

  static Future<({bool isZte, String? baseUrl})> _probeSingleBase(
    String base, {
    bool? useNativeTransport,
  }) async {
    final probeClient = ZteH1601pClient(
      timeout: const Duration(seconds: 3),
      useNativeTransport: useNativeTransport,
    );
    probeClient._baseUrl = base;
    try {
      final entry = await probeClient._rawRequest(
        'GET',
        '/?_type=loginData&_tag=login_entry',
        customTimeout: const Duration(seconds: 3),
      );
      if (entry.status >= 300 &&
          entry.status < 400 &&
          entry.location.startsWith('http')) {
        final redirUri = Uri.tryParse(entry.location);
        if (redirUri != null) {
          probeClient._baseUrl = '${redirUri.scheme}://${redirUri.authority}';
        }
      }
      if (entry.status == 200 &&
          (entry.body.contains('sess_token') ||
              entry.body.contains('lockingTime') ||
              entry.body.contains('login_need_refresh'))) {
        return (isZte: true, baseUrl: probeClient._baseUrl);
      }

      final root = await probeClient._rawRequest(
        'GET',
        '/',
        customTimeout: const Duration(seconds: 3),
        isAjax: false,
      );
      final low = root.body.toLowerCase();
      if (root.status == 200 &&
          (low.contains('frm_username') ||
              low.contains('_sessiontmptoken') ||
              low.contains('zxhn') ||
              low.contains('h1601') ||
              low.contains('h188') ||
              low.contains('h168') ||
              low.contains('login_entry') ||
              low.contains('login.gch') ||
              low.contains('getpage=html'))) {
        return (isZte: true, baseUrl: probeClient._baseUrl);
      }
      if (root.status == 200 &&
          (low.contains('csrf_param') ||
              low.contains('huawei') ||
              low.contains('dg8045') ||
              low.contains('index_username'))) {
        return (isZte: false, baseUrl: probeClient._baseUrl);
      }
      return (isZte: false, baseUrl: null);
    } catch (_) {
      return (isZte: false, baseUrl: null);
    } finally {
      probeClient.dispose();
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

  // ─────────────────────────── Authentication ───────────────────────────

  @override
  Future<void> login(RouterCredentials credentials) async {
    _creds = credentials;
    _cookies
      ..clear()
      ..['_TESTCOOKIESUPPORT'] = '1';
    _sessionToken = '';
    _sessionTmpToken = '';
    _missingViews.clear();
    _loggedIn = false;

    // If no scheme was explicitly given and we don't have a preferredBaseUrl yet,
    // run a fast parallel probe so we hit the active port (80 vs 443) immediately.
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
            e.code == RouterErrorCode.sessionBusy ||
            e.code == RouterErrorCode.rejected) {
          rethrow;
        }
      }
    }

    throw lastErr ??
        RouterException(
          code: RouterErrorCode.unreachable,
          messageEn: 'Cannot connect to ZTE router at ${credentials.cleanHost}.',
          messageAr: 'تعذر الاتصال براوتر ZTE على ${credentials.cleanHost}.',
        );
  }

  /// Verifies that the active ZTE session can actually read protected XML data
  /// rather than returning `SessionTimeout`.
  Future<bool> _verifySessionLive() async {
    const checkTimeout = Duration(seconds: 3);
    Future<bool> checkDirect(String dataTag) async {
      try {
        final probe = await _rawRequest(
          'GET',
          '/?_type=menuData&_tag=$dataTag&_=${_ts()}',
          customTimeout: checkTimeout,
        );
        if (probe.status >= 300 && probe.status < 400) return false;
        if (isSessionTimeout(probe.body) || isViewNotFound(probe.body)) {
          return false;
        }
        if (probe.body.contains('<OBJ_') ||
            probe.body.contains('<Instance') ||
            probe.body.contains('ajax_response_xml_root')) {
          _inspectShellHtml(probe.body);
          return true;
        }
      } catch (_) {}
      return false;
    }

    Future<bool> checkPair(String viewTag, String dataTag) async {
      try {
        // Do not poison _missingViews during login liveness probing, and still
        // attempt the direct menuData tag even if menuView returned 404 (some
        // ZTE firmwares serve menuData directly after `GET /`).
        await _primeView(
          viewTag,
          customTimeout: checkTimeout,
          recordMissing: false,
        );
        return await checkDirect(dataTag);
      } catch (_) {}
      return false;
    }

    // 1. Try any `.lua` menuData tags advertised directly by the authenticated `/` shell
    for (final tag in _shellLuaTags.take(2)) {
      if (await checkDirect(tag)) return true;
    }

    // 2. Fast ZTE V9+ view/data liveness probes
    if (await checkPair('statusMgr', 'devmgr_statusmgr_lua.lua')) return true;
    if (await checkPair('localNetStatus', 'accessdev_ssiddev_lua.lua')) {
      return true;
    }
    if (await checkPair('localNetStatus', 'accessdev_landevs_lua.lua')) {
      return true;
    }
    if (await checkPair('wlanBasic', 'wlan_wlansssidconf_lua.lua')) return true;
    return false;
  }

  Future<void> _loginOnCurrentBase(RouterCredentials creds) async {
    _cookies['_TESTCOOKIESUPPORT'] = '1';
    _missingViews.clear();
    _shellLuaTags.clear();

    // 1. Fetch shell `/` to detect commConf, RSA pubkey, or redirect
    final root = await _rawRequest(
      'GET',
      '/',
      customTimeout: const Duration(seconds: 6),
      isAjax: false,
    );
    if (root.status >= 300 &&
        root.status < 400 &&
        root.location.startsWith('http')) {
      final redir = Uri.tryParse(root.location);
      if (redir != null) {
        _baseUrl = '${redir.scheme}://${redir.authority}';
        final root2 = await _rawRequest('GET', '/', isAjax: false);
        _inspectShellHtml(root2.body);
      }
    } else {
      _inspectShellHtml(root.body);
    }

    // 2. GET login_entry -> sess_token + lockout status
    final entry = await _rawRequest('GET', '/?_type=loginData&_tag=login_entry');
    if (entry.status != 200 || !entry.body.trim().startsWith('{')) {
      // Non-standard ZTE firmware -> try WebView fallback on Android
      if (useNativeTransport) {
        await _loginViaWebView(creds);
        return;
      }
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Router did not respond with ZTE Lua/XML login API.',
        messageAr: 'الراوتر لم يستجب ببروتوكول ZTE المتوقع.',
      );
    }

    Map<String, dynamic> entryJson;
    try {
      entryJson = jsonDecode(entry.body) as Map<String, dynamic>;
    } catch (_) {
      if (useNativeTransport) {
        await _loginViaWebView(creds);
        return;
      }
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Invalid JSON from ZTE login_entry.',
        messageAr: 'استجابة غير متوقعة من صفحة دخول راوتر ZTE.',
      );
    }

    final lockTime = _asInt(entryJson['lockingTime']);
    if (lockTime > 0) {
      throw RouterException(
        code: RouterErrorCode.locked,
        waitSeconds: lockTime,
        messageEn: 'Router login is temporarily locked. Wait ${lockTime}s.',
        messageAr: 'تم قفل الدخول مؤقتاً. انتظر $lockTime ثانية ثم أعد المحاولة.',
      );
    }

    final preErrType = (entryJson['loginErrType'] ?? '').toString().toLowerCase();
    final preErrMsg = (entryJson['loginErrMsg'] ?? '').toString().trim();
    if (preErrType.contains('exceed_max_session') ||
        preErrType.contains('max_user') ||
        preErrMsg.toLowerCase().contains('system is busy') ||
        preErrMsg.toLowerCase().contains('reboot the device')) {
      throw const RouterException(
        code: RouterErrorCode.sessionBusy,
        messageEn:
            'ZTE router reached its max active sessions (System is busy). Close any open router browser tabs, wait 3 minutes, or reboot the router and retry.',
        messageAr:
            'راوتر ZTE وصل للحد الأقصى للجلسات المفتوحة (System is busy). أغلق أي متصفح مفتوح على 192.168.1.1 أو أعد تشغيل الراوتر (افصل الكهرباء 10 ثواني) ثم أعد المحاولة.',
      );
    }

    final sessTok = (entryJson['sess_token'] ?? '').toString();
    if (sessTok.isNotEmpty) _sessionToken = unescapeJsHex(sessTok);

    // 3. GET login_token -> salt (with cache-buster `_=<ts>`)
    final tokResp = await _rawRequest(
      'GET',
      '/?_type=loginData&_tag=login_token&_=${_ts()}',
    );
    final loginToken = extractLoginToken(tokResp.body);
    if (loginToken.isEmpty) {
      if (useNativeTransport) {
        await _loginViaWebView(creds);
        return;
      }
      throw const RouterException(
        code: RouterErrorCode.rejected,
        messageEn: 'Could not read login salt token from ZTE router.',
        messageAr: 'تعذر قراءة رمز الأمان (login_token) من راوتر ZTE.',
      );
    }

    // 4. POST login_entry with SHA256(password + loginToken)
    final hashed = computeLoginHash(creds.password, loginToken);
    final postFields = <MapEntry<String, String>>[
      const MapEntry('action', 'login'),
      MapEntry('Username', creds.username),
      MapEntry('Password', hashed),
      MapEntry('_sessionTOKEN', _sessionToken),
    ];
    final body = encodeZteForm(postFields);
    final loginResp = await _rawRequest(
      'POST',
      '/?_type=loginData&_tag=login_entry',
      formBody: body,
    );

    Map<String, dynamic>? resultJson;
    try {
      resultJson = jsonDecode(loginResp.body) as Map<String, dynamic>;
    } catch (_) {}

    if (resultJson != null) {
      final newTok = (resultJson['sess_token'] ?? '').toString();
      if (newTok.isNotEmpty) _sessionToken = unescapeJsHex(newTok);

      final postLock = _asInt(resultJson['lockingTime']);
      if (postLock > 0) {
        throw RouterException(
          code: RouterErrorCode.locked,
          waitSeconds: postLock,
          messageEn: 'Too many failed attempts. Wait ${postLock}s.',
          messageAr: 'محاولات دخول خاطئة كثيرة. انتظر $postLock ثانية.',
        );
      }

      final errType = (resultJson['loginErrType'] ?? '').toString().toLowerCase();
      final errMsg = (resultJson['loginErrMsg'] ?? '').toString().trim();
      final promptMsg = (resultJson['promptMsg'] ?? '').toString().trim();
      final combinedMsg = errMsg.isNotEmpty ? errMsg : promptMsg;
      final low = combinedMsg.toLowerCase();

      final needRefresh = resultJson['login_need_refresh'] == true ||
          resultJson['login_need_refresh'] == 1 ||
          resultJson['login_need_refresh'] == '1';

      if (errType.contains('exceed_max_session') ||
          errType.contains('max_user') ||
          low.contains('system is busy') ||
          low.contains('reboot the device') ||
          low.contains('already') ||
          low.contains('another') ||
          low.contains('other user') ||
          low.contains('maximum') ||
          low.contains('max user') ||
          low.contains('in use') ||
          low.contains('concurrent')) {
        throw const RouterException(
          code: RouterErrorCode.sessionBusy,
          messageEn:
              'ZTE router reached its max active sessions (System is busy). Close any open router browser tabs, wait 3 minutes, or reboot the router and retry.',
          messageAr:
              'راوتر ZTE وصل للحد الأقصى للجلسات المفتوحة (System is busy). أغلق أي متصفح مفتوح على 192.168.1.1 أو أعد تشغيل الراوتر (افصل الكهرباء 10 ثواني) ثم أعد المحاولة.',
        );
      }

      // Login succeeded if `login_need_refresh` is true OR there is no error message
      // (some ZTE builds omit `login_need_refresh` on success).
      if (needRefresh || (errMsg.isEmpty && !low.contains('incorrect') && !low.contains('fail') && !low.contains('wrong') && !low.contains('invalid'))) {
        // Fetch authenticated shell `/` to capture fresh _sessionTOKEN, _sessionTmpToken,
        // menuTree, and directly advertised homepage `.lua` tags.
        var shellBody = '';
        try {
          final authShell = await _rawRequest('GET', '/', isAjax: false);
          shellBody = authShell.body;
          _inspectShellHtml(shellBody);
          // Handle ZTE V9+ post-login gates (`login_preempt` / `login_changepwd`)
          final postGateBody = await _handlePostLoginGate(shellBody, creds);
          if (postGateBody != null) {
            shellBody = postGateBody;
            _inspectShellHtml(shellBody);
          }
          for (final tag in extractAdvertisedLuaTags(shellBody)) {
            if (!_shellLuaTags.contains(tag)) _shellLuaTags.add(tag);
          }
        } on RouterException {
          rethrow;
        } catch (_) {}

        final shellHasLoginForm = shellBody.contains('Frm_Username');
        final scriptSrcs = RegExp(
          r'''src=["']([^"']+\.js[^"']*)["']''',
          caseSensitive: false,
        )
            .allMatches(shellBody)
            .map((m) => m.group(1)!)
            .take(6)
            .join(',');

        final sidKey = _cookies.keys
            .where((k) => k.toUpperCase().startsWith('SID'))
            .firstOrNull;
        final sidLen = sidKey != null ? (_cookies[sidKey]?.length ?? 0) : 0;

        _recordLog(
          'DISCOVER',
          'shell',
          200,
          'cookies=${_cookies.keys.join(",")} sidLen=$sidLen '
          'len=${shellBody.length} '
          'shellLua=${_shellLuaTags.take(6).join(",")} '
          'views=${_discoveredMenuViews.take(6).join(",")} '
          'scripts=$scriptSrcs '
          'enc=$_getEncode/$_setEncode/$_integCheck '
          'loginForm=$shellHasLoginForm '
          '${_summarizeShellForDiag(shellBody)}',
        );

        // 1. Verify the native HTTP session is genuinely active
        final live = await _verifySessionLive();
        if (live) return;

        // 2. If native SHA-256 session wasn't accepted by firmware, ALWAYS try WebView
        // login fallback first (handles ISP-customized ZTE H188A / H1601P login JS).
        if (useNativeTransport) {
          final ok = await _tryWebViewFallback(creds);
          if (ok) return;
        }

        // 3. Fall back gracefully if firmware confirmed needRefresh (so user can inspect
        // dashboard/diagnostics instead of being locked out).
        if (needRefresh) return;
      }

      // If standard SHA256 was rejected on Android, try WebView login once
      // (in case Vodafone H1601P / H188A firmware uses a custom login hash!)
      if (useNativeTransport) {
        final ok = await _tryWebViewFallback(creds);
        if (ok) return;
      }

      throw RouterException(
        code: RouterErrorCode.badCredentials,
        messageEn: combinedMsg.isNotEmpty
            ? 'Invalid username or password ($combinedMsg).'
            : 'Invalid username or password. Check the label on the back of your ZTE router.',
        messageAr:
            'اسم المستخدم أو كلمة المرور غير صحيحة. تأكد من البيانات المكتوبة على ظهر راوتر ZTE.',
      );
    }

    // Fallback to WebView if response wasn't JSON
    if (useNativeTransport) {
      await _loginViaWebView(creds);
      return;
    }
    throw const RouterException(
      code: RouterErrorCode.rejected,
      messageEn: 'Unexpected login response from ZTE router.',
      messageAr: 'استجابة غير متوقعة أثناء تسجيل الدخول لراوتر ZTE.',
    );
  }

  /// Handles ZTE V9+ post-login interstitial pages rendered by `GET /` after
  /// `login_entry` returns `login_need_refresh: true`:
  /// - `login_preempt_t.lp` (another IP holds an active admin session -> auto-preempt)
  /// - `login_chpwd_t.lp` (first-login default password prompt -> skip if optional,
  ///   or throw a clear localized guidance error if mandatory)
  Future<String?> _handlePostLoginGate(
    String shellHtml,
    RouterCredentials creds,
  ) async {
    if (shellHtml.isEmpty) return null;

    // 1. Session conflict / preempt page (`login_preempt_t.lp`)
    if (shellHtml.contains('preempt_sessid') ||
        shellHtml.contains('login_preempt')) {
      final m = RegExp(
            r'''name=["']?preempt_sessid["']?[^>]*value=["']?([A-Za-z0-9_\-]+)["']?''',
            caseSensitive: false,
          ).firstMatch(shellHtml) ??
          RegExp(
            r'''value=["']?([A-Za-z0-9_\-]{16,})["']?[^>]*name=["']?preempt_sessid["']?''',
            caseSensitive: false,
          ).firstMatch(shellHtml);
      final targetSid = m?.group(1)?.trim() ?? '';
      if (targetSid.isNotEmpty) {
        final form = encodeZteForm([
          MapEntry('preempt_sessid', targetSid),
          const MapEntry('action', 'preempt'),
          if (_sessionToken.isNotEmpty) MapEntry('_sessionTOKEN', _sessionToken),
        ]);
        await _rawRequest(
          'POST',
          '/?_type=loginData&_tag=login_preempt',
          formBody: form,
        );
        _recordLog(
          'DISCOVER',
          'gate',
          200,
          'Auto-preempted conflicting ZTE session',
        );
        final refreshed = await _rawRequest('GET', '/', isAjax: false);
        return refreshed.body;
      }
    }

    // 2. First-login default password change gate (`login_chpwd_t.lp`)
    final isChpwdPage = shellHtml.contains('login_changepwd') ||
        shellHtml.contains('changepwd_cancel') ||
        (shellHtml.contains('NewPassword') && shellHtml.contains('fLogin'));
    if (isChpwdPage) {
      final hasCancel = shellHtml.contains('Btn_cancel') ||
          shellHtml.contains('changepwd_cancel');
      final tokMatch = RegExp(
        r'''id=["']_sessionTOKEN["'][^>]*value=["']([^"']+)["']''',
        caseSensitive: false,
      ).firstMatch(shellHtml);
      final pageToken = tokMatch?.group(1)?.trim() ?? _sessionToken;
      if (hasCancel) {
        final form = encodeZteForm([
          const MapEntry('action', 'changepwd_cancel'),
          if (pageToken.isNotEmpty) MapEntry('_sessionTOKEN', pageToken),
          MapEntry('Username', creds.username),
          const MapEntry('Password', ''),
          const MapEntry('NewPassword', ''),
        ]);
        final resp = await _rawRequest(
          'POST',
          '/?_type=loginData&_tag=login_changepwd',
          formBody: form,
        );
        _recordLog(
          'DISCOVER',
          'gate',
          200,
          'Skipped optional ZTE default password change (${resp.status})',
        );
        final refreshed = await _rawRequest('GET', '/', isAjax: false);
        // If router still keeps us on chpwd (chpwdMode == required), inform user clearly
        if (refreshed.body.contains('login_changepwd') &&
            !refreshed.body.contains('Btn_cancel')) {
          throw const RouterException(
            code: RouterErrorCode.rejected,
            messageEn:
                'Your ZTE router requires changing the factory default password on first login. Tap "Open Router Web Panel" below, set a new admin password, then log in again with the new password.',
            messageAr:
                'راوتر ZTE يطلب تغيير كلمة سر الدخول الافتراضية أول مرة قبل السماح بالتحكم. اضغط «فتح لوحة الراوتر بالمتصفح» بالأسفل، غيّر كلمة السر، ثم سجّل الدخول بكلمة السر الجديدة.',
          );
        }
        return refreshed.body;
      } else {
        _recordLog(
          'DISCOVER',
          'gate',
          403,
          'Mandatory ZTE default password change required (no Btn_cancel)',
        );
        throw const RouterException(
          code: RouterErrorCode.rejected,
          messageEn:
              'Your ZTE router requires changing the factory default password on first login. Tap "Open Router Web Panel" below, set a new admin password, then log in again with the new password.',
          messageAr:
              'راوتر ZTE يطلب تغيير كلمة سر الدخول الافتراضية أول مرة قبل السماح بالتحكم. اضغط «فتح لوحة الراوتر بالمتصفح» بالأسفل، غيّر كلمة السر، ثم سجّل الدخول بكلمة السر الجديدة.',
        );
      }
    }

    return null;
  }

  /// Extracts compact X-ray diagnostics (`title`, element `ids`, and visible body
  /// text or script hint) from an authenticated `/` shell without exposing secrets.
  static String _summarizeShellForDiag(String html) {
    if (html.isEmpty) return 'empty=true';
    final title = RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false)
            .firstMatch(html)
            ?.group(1)
            ?.trim() ??
        '';
    final ids = RegExp(r'''\bid=["']([A-Za-z0-9_\-]{2,32})["']''')
        .allMatches(html)
        .map((m) => m.group(1)!)
        .toSet()
        .take(10)
        .join(',');
    final noScripts = html
        .replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<style[\s\S]*?</style>', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final textHint =
        noScripts.length > 110 ? '${noScripts.substring(0, 110)}...' : noScripts;
    var extra = '';
    if (textHint.isEmpty) {
      final loc = RegExp(
        r'''(?:location(?:\.href)?\s*=\s*["']([^"']+)["']|url=([^"'\s>]+))''',
        caseSensitive: false,
      ).firstMatch(html);
      final redir = loc?.group(1) ?? loc?.group(2) ?? '';
      if (redir.isNotEmpty) extra = ' redir=$redir';
    }
    return 'title=$title ids=$ids text="$textHint"$extra';
  }

  Future<bool> _tryWebViewFallback(RouterCredentials creds) async {
    try {
      await _loginViaWebView(creds);
      return true;
    } on RouterException catch (e) {
      if (e.code == RouterErrorCode.rejected) rethrow;
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loginViaWebView(RouterCredentials creds) async {
    Map<Object?, Object?>? res;
    try {
      res = await _nativeHttp
          .invokeMethod<Map<Object?, Object?>>('webViewLogin', {
        'baseUrl': _baseUrl,
        'username': creds.username,
        'password': creds.password,
        'timeoutMs': 12000,
      }).timeout(const Duration(seconds: 14));
    } on TimeoutException {
      _recordLog('WEBVIEW', _baseUrl, 408, 'timeout: WebView login timed out');
      throw const RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'Router WebView login timed out. Check router IP and Wi-Fi.',
        messageAr: 'انتهت مهلة تسجيل الدخول عبر المتصفح المدمج. تأكد من اتصال الواي فاي وعنوان الراوتر.',
      );
    }
    final status = (res?['status'] ?? 'error').toString();
    final msg = (res?['message'] ?? '').toString();
    final debug = (res?['debug'] ?? '').toString();
    final cookie = (res?['cookie'] ?? '').toString();
    final st = (res?['sessionToken'] ?? '').toString();
    final stmp = (res?['sessionTmpToken'] ?? '').toString();
    _recordLog(
      'WEBVIEW',
      _baseUrl,
      status == 'ok' ? 200 : 401,
      '$status: $msg${debug.isNotEmpty ? " [$debug]" : ""}',
    );

    if (status == 'chpwd_required') {
      throw const RouterException(
        code: RouterErrorCode.rejected,
        messageEn:
            'Your ZTE router requires changing the factory default password on first login. Tap "Open Router Web Panel" below, set a new admin password, then log in again with the new password.',
        messageAr:
            'راوتر ZTE يطلب تغيير كلمة سر الدخول الافتراضية أول مرة قبل السماح بالتحكم. اضغط «فتح لوحة الراوتر بالمتصفح» بالأسفل، غيّر كلمة السر، ثم سجّل الدخول بكلمة السر الجديدة.',
      );
    }
    if (status == 'locked') {
      throw RouterException(
        code: RouterErrorCode.locked,
        messageEn: 'ZTE login temporarily locked: $msg',
        messageAr: 'تم قفل الدخول مؤقتاً على راوتر ZTE ($msg).',
      );
    }
    if (status == 'session_busy') {
      throw RouterException(
        code: RouterErrorCode.sessionBusy,
        messageEn: 'Another user is logged in to ZTE router ($msg).',
        messageAr: 'توجد جلسة أخرى مفتوحة على راوتر ZTE ($msg).',
      );
    }
    if (status == 'bad_credentials') {
      throw RouterException(
        code: RouterErrorCode.badCredentials,
        messageEn: 'Wrong ZTE username or password ($msg).',
        messageAr: 'اسم المستخدم أو كلمة المرور غير صحيحة ($msg).',
      );
    }
    if (status != 'ok') {
      throw RouterException(
        code: RouterErrorCode.unreachable,
        messageEn: 'WebView login failed: $msg',
        messageAr: 'تعذر تسجيل الدخول لراوتر ZTE ($msg).',
      );
    }

    _cookies
      ..clear()
      ..['_TESTCOOKIESUPPORT'] = '1';
    _missingViews.clear();
    _shellLuaTags.clear();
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
    if (st.isNotEmpty) _sessionToken = unescapeJsHex(st);
    if (stmp.isNotEmpty) _sessionTmpToken = unescapeJsHex(stmp);

    // Import any live ZTE menuTreeObj IDs discovered by WebView JS
    final menuIdx = debug.indexOf('menus=');
    if (menuIdx >= 0) {
      final rawMenus = debug.substring(menuIdx + 6);
      for (final m in rawMenus.split(',')) {
        final clean = m.trim();
        if (clean.length >= 4 && clean.length <= 32) {
          _discoveredMenuViews.add(clean);
        }
      }
    }

    try {
      final shell = await _rawRequest(
        'GET',
        '/',
        customTimeout: const Duration(seconds: 5),
        isAjax: false,
      );
      _inspectShellHtml(shell.body);
      for (final tag in extractAdvertisedLuaTags(shell.body)) {
        if (!_shellLuaTags.contains(tag)) _shellLuaTags.add(tag);
      }
    } catch (_) {}

    final live = await _verifySessionLive();
    _recordLog(
      'DISCOVER',
      'webview',
      live ? 200 : 401,
      'live=$live cookies=${_cookies.keys.join(",")} '
      'views=${_discoveredMenuViews.take(12).join(",")}',
    );
    if (!live) {
      throw const RouterException(
        code: RouterErrorCode.expired,
        messageEn:
            'ZTE router did not keep the session cookie active. Close other router tabs and retry.',
        messageAr:
            'راوتر ZTE لم يحتفظ بجلسة الدخول. أغلق أي متصفح مفتوح على الراوتر وحاول مجدداً.',
      );
    }
  }

  Future<void> _reauthenticate() async {
    final existing = _reauthInFlight;
    if (existing != null) return existing;

    final c = _creds;
    if (c == null) {
      _loggedIn = false;
      throw const RouterException(
        code: RouterErrorCode.expired,
        messageEn: 'Session expired. Please log in again.',
        messageAr: 'انتهت الجلسة. يرجى تسجيل الدخول مجدداً.',
      );
    }

    final future = () async {
      // Clear stale expired SID cookies so ZTE issues a genuinely fresh session
      _cookies
        ..clear()
        ..['_TESTCOOKIESUPPORT'] = '1';
      _sessionToken = '';
      _sessionTmpToken = '';
      _missingViews.clear();
      try {
        await _loginOnCurrentBase(c);
        _loggedIn = true;
      } on RouterException catch (e) {
        if (e.code == RouterErrorCode.badCredentials ||
            e.code == RouterErrorCode.locked ||
            e.code == RouterErrorCode.sessionBusy ||
            e.code == RouterErrorCode.expired) {
          _loggedIn = false;
          rethrow;
        }
        rethrow;
      }
    }();
    _reauthInFlight = future;
    try {
      await future;
    } finally {
      _reauthInFlight = null;
    }
  }

  @override
  Future<void> logout() async {
    if (!_loggedIn) return;
    try {
      final tok =
          _sessionTmpToken.isNotEmpty ? _sessionTmpToken : _sessionToken;
      final body = encodeZteForm([
        const MapEntry('IF_LogOff', '1'),
        MapEntry('_sessionTOKEN', tok),
      ]);
      final checkHeader = await _computeCheckHeader(body);
      await _rawRequest(
        'POST',
        '/?_type=loginData&_tag=logout_entry',
        formBody: body,
        extraHeaders: checkHeader != null ? {'Check': checkHeader} : null,
        customTimeout: const Duration(seconds: 4),
      );
    } catch (_) {}
    _loggedIn = false;
    _sessionTmpToken = '';
    _cookies
      ..clear()
      ..['_TESTCOOKIESUPPORT'] = '1';
  }

  // ─────────────────────────── ZTE menuView / menuData helpers ───────────────────────────

  int _ts() => DateTime.now().millisecondsSinceEpoch;

  Future<String> _primeView(
    String viewTag, {
    bool withMenu3 = true,
    bool recordMissing = true,
    Duration? customTimeout,
  }) async {
    if (recordMissing && _missingViews.contains(viewTag)) return '';
    final extra = withMenu3 ? '&Menu3Location=0' : '';
    final resp = await _rawRequest(
      'GET',
      '/?_type=menuView&_tag=$viewTag$extra&_=${_ts()}',
      customTimeout: customTimeout,
    );
    if (resp.status == 404 || isViewNotFound(resp.body)) {
      if (recordMissing) _missingViews.add(viewTag);
      return '';
    }
    _inspectShellHtml(resp.body);
    final advertised = extractAdvertisedLuaTags(resp.body);
    if (advertised.isNotEmpty) {
      _viewDataTags[viewTag] = advertised;
    }
    return resp.body;
  }

  /// Fetches a `menuData` tag directly assuming its parent `menuView` was just primed.
  Future<String?> _fetchDirectData(
    String dataTag, {
    String extraQuery = '',
    Duration customTimeout = const Duration(seconds: 6),
  }) async {
    try {
      final resp = await _rawRequest(
        'GET',
        '/?_type=menuData&_tag=$dataTag$extraQuery&_=${_ts()}',
        customTimeout: customTimeout,
      );
      if (resp.status >= 300 && resp.status < 400) return null;
      if (resp.body.isEmpty ||
          isSessionTimeout(resp.body) ||
          isViewNotFound(resp.body)) {
        return null;
      }
      _inspectShellHtml(resp.body);
      return resp.body;
    } catch (_) {
      return null;
    }
  }

  Future<void> _ensureMenuTreeDiscovered() async {
    if (_discoveredMenuViews.isNotEmpty) return;
    // ZTE V9+ embeds the navigation menuTree inside the authenticated `/` shell
    // and/or `homePage` view rather than a separate `?_type=menuTree` endpoint.
    try {
      final shell = await _rawRequest(
        'GET',
        '/',
        customTimeout: const Duration(seconds: 4),
        isAjax: false,
      );
      if (shell.status == 200 && shell.body.isNotEmpty) {
        _inspectShellHtml(shell.body);
        _discoveredMenuViews.addAll(extractMenuViewIds(shell.body));
      }
    } catch (_) {}
    if (_discoveredMenuViews.isEmpty) {
      try {
        final homeHtml = await _primeView(
          'homePage',
          withMenu3: false,
          customTimeout: const Duration(seconds: 4),
        );
        if (homeHtml.isNotEmpty) {
          _discoveredMenuViews.addAll(extractMenuViewIds(homeHtml));
        }
      } catch (_) {}
    }
  }

  /// Dynamically discovers and fetches Wi-Fi On/Off, SSID, and RF XML payloads
  /// across ZTE V9+ variants (H1601P, H188A V2/V2.1/V6, H288A, F670L, etc.).
  Future<({String onoffXml, String ssidXml, String rfXml, String ssidToken})>
      _fetchWifiBundle() async {
    String? onoffXml;
    String? ssidXml;
    String? rfXml;
    String ssidToken = '';

    Future<void> probeView(String viewTag) async {
      String viewHtml = '';
      try {
        viewHtml = await _primeView(
          viewTag,
          customTimeout: const Duration(seconds: 5),
        );
      } catch (_) {
        return;
      }
      if (viewHtml.isEmpty ||
          isViewNotFound(viewHtml) ||
          isSessionTimeout(viewHtml)) {
        return;
      }
      final viewToken = _sessionTmpToken;

      final advertised = extractAdvertisedLuaTags(viewHtml);
      final tagsToTry = <String>[
        ...advertised,
        if (advertised.isEmpty || viewTag == 'wlanBasic') ...[
          'wlan_wlanbasiconoff_lua.lua',
          'wlan_wlansssidconf_lua.lua',
          'wlan_wlanssidconf_lua.lua',
          'wlan_wlanbasicadconf_lua.lua',
          'wlan_basic_lua.lua',
        ],
      ];
      final tried = <String>{};

      for (final tag in tagsToTry) {
        if (!tried.add(tag)) continue;
        final lowTag = tag.toLowerCase();
        // Skip clearly unrelated tags if advertised list is large
        if (advertised.isNotEmpty &&
            !lowTag.contains('wlan') &&
            !lowTag.contains('wifi') &&
            !lowTag.contains('ssid') &&
            !lowTag.contains('radio') &&
            !lowTag.contains('band')) {
          continue;
        }
        final xml = await _fetchDirectData(tag);
        if (xml == null || xml.isEmpty) continue;

        final hasOnOff = xml.contains('OBJ_WLANCONFIGDRV_ID') ||
            xml.contains('OBJ_WLANRADIO_ID') ||
            xml.contains('<ParaName>RadioStatus</ParaName>') ||
            (lowTag.contains('onoff') && xml.contains('OBJ_WLAN'));
        final hasSsid = xml.contains('OBJ_WLANAP_ID') ||
            xml.contains('OBJ_WLANPSK_ID') ||
            xml.contains('<ParaName>ESSID</ParaName>');
        final isDedicatedRfTag = lowTag.contains('basicadconf') ||
            lowTag.contains('adconf');
        final hasRf = xml.contains('<ParaName>AutoChannelEnabled</ParaName>') ||
            xml.contains('<ParaName>TxPower</ParaName>') ||
            xml.contains('<ParaName>BandWidth</ParaName>') ||
            xml.contains('<ParaName>Channel</ParaName>') ||
            (xml.contains('OBJ_WLANSETTING_ID') && !lowTag.contains('onoff'));

        if (hasOnOff && onoffXml == null) {
          onoffXml = xml;
          _wlanOnOffView = viewTag;
          _wlanOnOffTag = tag;
        }
        if (hasSsid && ssidXml == null) {
          ssidXml = xml;
          ssidToken = _sessionTmpToken.isNotEmpty ? _sessionTmpToken : viewToken;
          _wlanSsidView = viewTag;
          _wlanSsidTag = tag;
        }
        if (hasRf && (rfXml == null || isDedicatedRfTag)) {
          rfXml = xml;
          _wlanRfView = viewTag;
          _wlanRfTag = tag;
        }
      }
    }

    // 1. Always try standard `wlanBasic` first
    await probeView('wlanBasic');

    // 2. If SSID or RF still missing (e.g. Vodafone H188A V2.1 split menus),
    // discover menuTree and try additional WLAN views.
    if (ssidXml == null || rfXml == null || onoffXml == null) {
      await _ensureMenuTreeDiscovered();
      final extraViews = <String>{
        ..._discoveredMenuViews.where((v) {
          final l = v.toLowerCase();
          return l.contains('wlan') || l.contains('wifi') || l.contains('ssid');
        }),
        'wlanConfig',
        'wlanBasicConf',
        'wlanSSID',
        'wlanSsidConf',
        'wlanOnOff',
        'wlanBasicAd',
        'wlanAdvanced',
      }..remove('wlanBasic');

      for (final v in extraViews) {
        if (ssidXml != null && rfXml != null && onoffXml != null) break;
        await probeView(v);
      }
    }

    // 3. Direct shell-context fallback for firmwares serving homepage/WLAN data after `GET /`
    if (ssidXml == null) {
      final directTags = <String>{
        ..._shellLuaTags.where((t) {
          final l = t.toLowerCase();
          return l.contains('wlan') || l.contains('wifi') || l.contains('ssid');
        }),
        'wlan_homepage_lua.lua',
        'wlan_wlanssidconf_lua.lua',
        'wlan_wlansssidconf_lua.lua',
      };
      for (final tag in directTags) {
        final xml = await _fetchDirectData(tag);
        if (xml == null || xml.isEmpty) continue;
        if (xml.contains('OBJ_WLANAP_ID') ||
            xml.contains('OBJ_WLANPSK_ID') ||
            xml.contains('<ParaName>ESSID</ParaName>')) {
          ssidXml = xml;
          ssidToken = _sessionTmpToken;
          _wlanSsidTag = tag;
          break;
        }
      }
    }

    _recordLog(
      'DISCOVER',
      'wifi',
      200,
      'onoff=$_wlanOnOffView/$_wlanOnOffTag(${onoffXml != null}) '
      'ssid=$_wlanSsidView/$_wlanSsidTag(${ssidXml != null}) '
      'rf=$_wlanRfView/$_wlanRfTag(${rfXml != null}) '
      'views=${_discoveredMenuViews.take(8).join(",")}',
    );

    return (
      onoffXml: onoffXml ?? '',
      ssidXml: ssidXml ?? '',
      rfXml: rfXml ?? '',
      ssidToken: ssidToken,
    );
  }

  /// Dynamically discovers and fetches LAN + Wireless connected devices across
  /// ZTE H1601P (`wlan_client_stat_lua.lua`), ZTE H188A / H288A / H6745
  /// (`accessdev_ssiddev_lua.lua`, `accessdev_landevs_lua.lua`, `accessdev_homepage_lua.lua`).
  Future<List<({String tag, String xml})>> _fetchDevicesBundle() async {
    final payloads = <({String tag, String xml})>[];
    final seenTags = <String>{};

    Future<void> probeDeviceView(
      String viewTag,
      List<String> fallbackTags,
    ) async {
      String viewHtml = '';
      try {
        viewHtml = await _primeView(
          viewTag,
          customTimeout: const Duration(seconds: 5),
        );
      } catch (_) {
        return;
      }
      if (viewHtml.isEmpty ||
          isViewNotFound(viewHtml) ||
          isSessionTimeout(viewHtml)) {
        return;
      }

      final advertised = extractAdvertisedLuaTags(viewHtml);
      final tags = <String>[
        ...advertised,
        ...fallbackTags,
      ];

      for (final tag in tags) {
        if (!seenTags.add('$viewTag:$tag')) continue;
        final low = tag.toLowerCase();
        if (advertised.contains(tag) &&
            !low.contains('dev') &&
            !low.contains('client') &&
            !low.contains('wlan') &&
            !low.contains('lan') &&
            !low.contains('home') &&
            !low.contains('assoc') &&
            !low.contains('dhcp') &&
            !low.contains('host')) {
          continue;
        }
        final xml = await _fetchDirectData(tag);
        if (xml != null &&
            xml.isNotEmpty &&
            (xml.contains('MACAddress') ||
                xml.contains('MacAddress') ||
                xml.contains('OBJ_ACCESSDEV_ID') ||
                xml.contains('OBJ_WLAN_AD_ID') ||
                xml.contains('<Instance>'))) {
          payloads.add((tag: tag, xml: xml));
        }
      }
    }

    // 1. Primary view: `localNetStatus` (works on H1601P, H188A, H288A, H6745)
    await probeDeviceView('localNetStatus', const [
      'accessdev_ssiddev_lua.lua',
      'wlan_client_stat_lua.lua',
      'accessdev_landevs_lua.lua',
    ]);

    // 2. If nothing with MACs found yet, try `homePage` & discovered status views
    final hasAnyMac = payloads.any(
      (p) => p.xml.contains('MACAddress') || p.xml.contains('MacAddress'),
    );
    if (!hasAnyMac) {
      await _ensureMenuTreeDiscovered();
      await probeDeviceView('homePage', const [
        'accessdev_homepage_lua.lua',
        'home_assocdevices_lua.lua',
      ]);
      final extraDevViews = <String>{
        ..._discoveredMenuViews.where((v) {
          final l = v.toLowerCase();
          return l.contains('localnet') ||
              l.contains('accessdev') ||
              l.contains('lanstatus') ||
              l.contains('wlanstatus') ||
              l.contains('home');
        }),
        'lanStatus',
        'wlanStatus',
      }..removeAll({'localNetStatus', 'homePage'});

      for (final v in extraDevViews) {
        if (payloads.any((p) =>
            p.xml.contains('MACAddress') || p.xml.contains('MacAddress'))) {
          break;
        }
        await probeDeviceView(v, const [
          'accessdev_ssiddev_lua.lua',
          'accessdev_landevs_lua.lua',
          'wlan_client_stat_lua.lua',
        ]);
      }
    }

    // 3. Direct shell-context fallback for firmwares serving homepage device XML after `GET /`
    if (!payloads.any(
      (p) => p.xml.contains('MACAddress') || p.xml.contains('MacAddress'),
    )) {
      final directDevTags = <String>{
        ..._shellLuaTags.where((t) {
          final l = t.toLowerCase();
          return l.contains('accessdev') ||
              l.contains('dev') ||
              l.contains('client') ||
              l.contains('home');
        }),
        'accessdev_homepage_lua.lua',
        'accessdev_ssiddev_lua.lua',
        'accessdev_landevs_lua.lua',
      };
      for (final tag in directDevTags) {
        final xml = await _fetchDirectData(tag);
        if (xml != null &&
            xml.isNotEmpty &&
            (xml.contains('MACAddress') ||
                xml.contains('MacAddress') ||
                xml.contains('OBJ_ACCESSDEV_ID') ||
                xml.contains('OBJ_WLAN_AD_ID'))) {
          payloads.add((tag: tag, xml: xml));
        }
      }
    }

    _recordLog(
      'DISCOVER',
      'devices',
      200,
      'payloads=${payloads.map((e) => e.tag).join(",")} '
      'localNetTags=${(_viewDataTags['localNetStatus'] ?? const []).join(",")}',
    );
    return payloads;
  }

  Future<String> _getMenuData(
    String viewTag,
    String dataTag, {
    String extraQuery = '',
    bool retry = true,
    bool allowDirectOn404 = false,
    Duration? customTimeout,
  }) async {
    final viewHtml = await _primeView(viewTag, customTimeout: customTimeout);
    if ((viewHtml.isEmpty || isViewNotFound(viewHtml)) && !allowDirectOn404) {
      return '';
    }
    if (isSessionTimeout(viewHtml) && retry) {
      await _reauthenticate();
      return _getMenuData(
        viewTag,
        dataTag,
        extraQuery: extraQuery,
        retry: false,
        allowDirectOn404: allowDirectOn404,
        customTimeout: customTimeout,
      );
    }
    final resp = await _rawRequest(
      'GET',
      '/?_type=menuData&_tag=$dataTag$extraQuery&_=${_ts()}',
      customTimeout: customTimeout,
    );
    if ((isSessionTimeout(resp.body) ||
            (resp.status >= 300 && resp.status < 400)) &&
        retry) {
      await _reauthenticate();
      return _getMenuData(
        viewTag,
        dataTag,
        extraQuery: extraQuery,
        retry: false,
        allowDirectOn404: allowDirectOn404,
        customTimeout: customTimeout,
      );
    }
    _inspectShellHtml(resp.body);
    return resp.body;
  }

  /// Queries `GET /?_type=loginData&_tag=login_entry` to obtain a fresh
  /// `sess_token` (required by ZTE V9+ variants such as H288A/F6640/H6745 on POST).
  Future<String?> _fetchFreshSessToken() async {
    try {
      final resp = await _rawRequest(
        'GET',
        '/?_type=loginData&_tag=login_entry',
        customTimeout: const Duration(seconds: 4),
      );
      if (resp.status == 200 && resp.body.trim().startsWith('{')) {
        final j = jsonDecode(resp.body) as Map<String, dynamic>;
        final tok = (j['sess_token'] ?? '').toString().trim();
        if (tok.isNotEmpty) {
          final clean = unescapeJsHex(tok);
          _sessionToken = clean;
          return clean;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _postMenuData(
    String viewTag,
    String dataTag,
    List<MapEntry<String, String>> fields, {
    bool allowDisconnect = false,
    bool retry = true,
    bool forceCheckHeader = false,
    bool plainSha256Check = false,
    bool allowDirectOn404 = false,
    String? overrideToken,
  }) async {
    if (_missingViews.contains(viewTag) && !allowDirectOn404) {
      throw RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'This setting ($viewTag) is not supported by your ZTE router firmware or current user account.',
        messageAr:
            'هذا الإعداد غير متاح في سوفتوير راوتر ZTE الحالي أو صلاحيات حساب الدخول.',
      );
    }

    final viewHtml = await _primeView(viewTag, recordMissing: !retry);
    final viewFailed = isSessionTimeout(viewHtml) ||
        (isViewNotFound(viewHtml) && !allowDirectOn404);
    if (viewFailed && retry) {
      await _reauthenticate();
      return await _postMenuData(
        viewTag,
        dataTag,
        fields,
        allowDisconnect: allowDisconnect,
        retry: false,
        forceCheckHeader: forceCheckHeader,
        plainSha256Check: plainSha256Check,
        allowDirectOn404: allowDirectOn404,
      );
    }
    if (isViewNotFound(viewHtml) && !allowDirectOn404) {
      _missingViews.add(viewTag);
      throw RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'This setting ($viewTag) is not supported by your ZTE router firmware or current user account.',
        messageAr:
            'هذا الإعداد غير متاح في سوفتوير راوتر ZTE الحالي أو صلاحيات حساب الدخول.',
      );
    }

    // ZTE V9+ (H188A, H1601P, F670L, F6600P) validates POSTs against the fresh
    // per-view `_sessionTmpToken` emitted by `menuView`, or `sess_token` from `login_entry`.
    final activeToken = (overrideToken != null && overrideToken.isNotEmpty)
        ? overrideToken
        : (_sessionTmpToken.isNotEmpty ? _sessionTmpToken : _sessionToken);
    final allFields = [
      ...fields,
      MapEntry('_sessionTOKEN', activeToken),
    ];
    final formBody = encodeZteForm(allFields);
    final shouldSendCheck =
        forceCheckHeader || plainSha256Check || _integCheck || _rsaPubKeyPem != null;
    String? checkHeader;
    if (plainSha256Check) {
      // H2640 and select ZTE V9+ builds verify unencrypted SHA256 hex digest in Check header
      checkHeader = sha256.convert(utf8.encode(formBody)).toString();
    } else if (shouldSendCheck && useNativeTransport) {
      try {
        final digestHex = sha256.convert(utf8.encode(formBody)).toString();
        checkHeader = await _nativeHttp.invokeMethod<String>('zteRsaEncrypt', {
          'plaintext': digestHex,
          'rsaPubKeyPem': _rsaPubKeyPem,
        });
      } catch (_) {}
    } else {
      checkHeader = await _computeCheckHeader(formBody);
    }

    try {
      final resp = await _rawRequest(
        'POST',
        '/?_type=menuData&_tag=$dataTag',
        formBody: formBody,
        extraHeaders:
            checkHeader != null ? {'Check': checkHeader} : null,
      );
      if ((isSessionTimeout(resp.body) ||
              (resp.status >= 300 && resp.status < 400)) &&
          retry) {
        // 1. Try fresh `sess_token` from login_entry (some ZTE V9+ firmwares expect it over _sessionTmpToken)
        if (overrideToken == null) {
          final freshTok = await _fetchFreshSessToken();
          if (freshTok != null && freshTok != activeToken) {
            return await _postMenuData(
              viewTag,
              dataTag,
              fields,
              allowDisconnect: allowDisconnect,
              retry: false,
              forceCheckHeader: forceCheckHeader || useNativeTransport,
              overrideToken: freshTok,
            );
          }
        }
        // 2. If we haven't tried sending the RSA Check header yet on Android, try with Check too
        if (useNativeTransport && !shouldSendCheck) {
          return await _postMenuData(
            viewTag,
            dataTag,
            fields,
            allowDisconnect: allowDisconnect,
            retry: false,
            forceCheckHeader: true,
          );
        }
        // 3. Re-authenticate with clean cookies and retry once
        await _reauthenticate();
        return await _postMenuData(
          viewTag,
          dataTag,
          fields,
          allowDisconnect: allowDisconnect,
          retry: false,
          forceCheckHeader: forceCheckHeader,
        );
      }
      _inspectShellHtml(resp.body);
      final xmlErr = extractXmlError(resp.body);
      if (xmlErr != null) {
        if (retry) {
          if (useNativeTransport && !shouldSendCheck) {
            return await _postMenuData(
              viewTag,
              dataTag,
              fields,
              allowDisconnect: allowDisconnect,
              retry: false,
              forceCheckHeader: true,
            );
          }
          if (!plainSha256Check && shouldSendCheck) {
            return await _postMenuData(
              viewTag,
              dataTag,
              fields,
              allowDisconnect: allowDisconnect,
              retry: false,
              plainSha256Check: true,
              overrideToken: overrideToken,
            );
          }
        }
        throw RouterException(
          code: RouterErrorCode.rejected,
          messageEn: 'Router rejected change ($xmlErr).',
          messageAr: 'رفض الراوتر حفظ التغيير ($xmlErr).',
        );
      }
      return resp.body;
    } on RouterException catch (e) {
      if (allowDisconnect && e.code == RouterErrorCode.unreachable) {
        return null;
      }
      rethrow;
    }
  }

  Future<String?> _safeGet(
    String viewTag,
    String dataTag, {
    String extraQuery = '',
    bool allowReauth = false,
    bool allowDirectOn404 = false,
    Duration customTimeout = const Duration(seconds: 6),
  }) async {
    try {
      final xml = await _getMenuData(
        viewTag,
        dataTag,
        extraQuery: extraQuery,
        retry: allowReauth,
        allowDirectOn404: allowDirectOn404,
        customTimeout: customTimeout,
      );
      if (xml.isEmpty || isSessionTimeout(xml)) return null;
      return xml;
    } on RouterException catch (e) {
      if (e.code == RouterErrorCode.badCredentials ||
          e.code == RouterErrorCode.locked ||
          e.code == RouterErrorCode.sessionBusy ||
          e.code == RouterErrorCode.expired) {
        rethrow;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  // ─────────────────────────── fetchAll() ───────────────────────────

  @override
  Future<RouterSnapshot> fetchAll() async {
    if (!_loggedIn) {
      if (_creds != null) {
        await _reauthenticate();
      } else {
        throw const RouterException(
          code: RouterErrorCode.expired,
          messageEn: 'Not logged in to ZTE router.',
          messageAr: 'غير مسجل الدخول في راوتر ZTE.',
        );
      }
    }

    // 1. Device Info (only this initial probe may re-auth if session timed out;
    // subsequent optional tags on models like ZTE H188A must never trigger reauth loops!)
    final infoXml = await _safeGet(
      'statusMgr',
      'devmgr_statusmgr_lua.lua',
      allowReauth: true,
      allowDirectOn404: true,
    );
    final info = _parseRouterInfo(infoXml ?? '');

    // 2. VDSL2 / DSL Line Stats
    final dslXml = await _safeGet(
      'dslWanStatus',
      'dsl_interface_status_lua.lua',
      allowDirectOn404: true,
    );
    final dsl = _parseDslStats(dslXml ?? '');

    // 3. WAN Internet Status (try DSL uplink=1, advertised view tags, then Ethernet uplink=2)
    String? wanXml = await _safeGet(
      'dslWanStatus',
      _wanStatusTag,
      extraQuery: '&TypeUplink=1&pageType=1',
      allowDirectOn404: true,
    );
    _lastWanUplink = '1';
    if (wanXml == null ||
        (!wanXml.contains('ID_WAN_COMFIG') && !wanXml.contains('IPAddress'))) {
      final dslAdv = (_viewDataTags['dslWanStatus'] ?? const [])
          .where((t) =>
              t.toLowerCase().contains('wan') &&
              t != _wanStatusTag &&
              !t.toLowerCase().contains('dsl_interface'))
          .toList();
      for (final tag in dslAdv) {
        final cand = await _fetchDirectData('$tag&TypeUplink=1&pageType=1') ??
            await _fetchDirectData(tag);
        if (cand != null &&
            (cand.contains('ID_WAN_COMFIG') || cand.contains('IPAddress'))) {
          wanXml = cand;
          _wanStatusTag = tag;
          break;
        }
      }
    }
    if (wanXml == null ||
        (!wanXml.contains('ID_WAN_COMFIG') && !wanXml.contains('IPAddress'))) {
      wanXml = await _safeGet(
        'ethWanStatus',
        _wanStatusTag,
        extraQuery: '&TypeUplink=2&pageType=1',
        allowDirectOn404: true,
      );
      _lastWanUplink = '2';
      if (wanXml == null ||
          (!wanXml.contains('ID_WAN_COMFIG') && !wanXml.contains('IPAddress'))) {
        final ethAdv = (_viewDataTags['ethWanStatus'] ?? const [])
            .where((t) => t.toLowerCase().contains('wan') && t != _wanStatusTag)
            .toList();
        for (final tag in ethAdv) {
          final cand = await _fetchDirectData('$tag&TypeUplink=2&pageType=1') ??
              await _fetchDirectData(tag);
          if (cand != null &&
              (cand.contains('ID_WAN_COMFIG') || cand.contains('IPAddress'))) {
            wanXml = cand;
            _wanStatusTag = tag;
            break;
          }
        }
      }
    }
    final wan = _parseWanInfo(wanXml ?? '');

    // 4. Wi-Fi Radio ON/OFF, SSIDs, and RF/Speed configs (dynamic discovery for H188A & H1601P)
    final wifiBundle = await _fetchWifiBundle();
    final parsedOnOff = _parseOnOff(wifiBundle.onoffXml);
    _lastOnOff = parsedOnOff;
    _lastRadios = parsedOnOff.radios;

    final rfList = _parseRfConfigs(wifiBundle.rfXml);
    _lastRfConfigs = rfList;

    final ssidData = await _parseWifiNetworks(
      wifiBundle.ssidXml,
      rfList,
      decryptToken: wifiBundle.ssidToken,
    );
    _lastSsids = ssidData.raw;
    final wifiNetworks = ssidData.configs;

    // 5. Connected Devices (fetched BEFORE optional firewall/QoS probes so H188A session stays clean)
    final devicePayloads = await _fetchDevicesBundle();

    // 6. Blocked devices, Parental Controls, URL Filter & per-band MAC locks
    final parentXml =
        await _safeGet('parentCtrl', 'firewall_parentctrl_lua.lua');
    final urlFilterXml =
        await _safeGet('urlFilter', 'firewall_urlfilter_m.lua');
    String? macRuleXml = await _safeGet('wlanAdvanced', _wlanMacRuleTag);
    if (macRuleXml == null || macRuleXml.isEmpty || isSessionTimeout(macRuleXml)) {
      final advTags = _viewDataTags['wlanAdvanced'] ?? const [];
      for (final tag in advTags) {
        final l = tag.toLowerCase();
        if (l.contains('aclpolicy') || l.contains('filterpolicy')) {
          _wlanMacAclTag = tag;
        } else if (l.contains('macfilter') || l.contains('acl')) {
          final cand = await _fetchDirectData(tag);
          if (cand != null && cand.isNotEmpty && !isSessionTimeout(cand)) {
            macRuleXml = cand;
            _wlanMacRuleTag = tag;
            break;
          }
        }
      }
    }
    final accessState = _parseAccessState(parentXml ?? '', macRuleXml ?? '');
    final parentalControls =
        _parseParentalControls(parentXml ?? '', urlFilterXml ?? '');

    final devices = _parseDevicesFromPayloads(
      devicePayloads,
      accessState.blockedMacs,
      accessState.bandPrefs,
    );

    // 7. LAN DHCP DNS Config (dynamic discovery for H188A & H1601P)
    final dhcpXml = await _fetchDhcpBundle();
    final dns = _parseDns(dhcpXml, wan);

    // 8. QoS & Bandwidth Control Config (Basic, Shaper, Policers, Classification, Queues)
    final qosBasicXml = await _safeGet('qosBasic', 'qos_basic_m.lua');
    final qosShaperXml = await _safeGet('qosShaper', 'qos_shaper_lua.lua');
    final qosSpeedXml = await _safeGet('qosSpeed', 'qos_speed_lua.lua');
    final qosTypeXml = await _safeGet('qosType', 'qos_type_lua.lua');
    final qosQueueXml = await _safeGet('qosQueue', 'qos_queue_lua.lua');
    final qos = _parseQosConfig(
      basicXml: qosBasicXml ?? '',
      shaperXml: qosShaperXml ?? '',
      speedXml: qosSpeedXml ?? '',
      typeXml: qosTypeXml ?? '',
      queueXml: qosQueueXml ?? '',
    );

    // Compute Dual-Band flags
    final has5g = _lastRadios.any((r) => r.band == '5') ||
        wifiNetworks.any((w) => w.band == '5') ||
        rfList.any((r) => r.band == '5');
    final r24 = _lastRadios.where((r) => r.band == '2.4').firstOrNull;
    final r5 = _lastRadios.where((r) => r.band == '5').firstOrNull;

    final radio24Enabled = r24 != null
        ? r24.enabled
        : wifiNetworks.any((w) => w.band == '2.4' && w.ssidEnabled);
    final radio5Enabled = r5 != null
        ? r5.enabled
        : (has5g && wifiNetworks.any((w) => w.band == '5' && w.ssidEnabled));

    return RouterSnapshot(
      info: info,
      dsl: dsl,
      wan: wan,
      devices: devices,
      wifiNetworks: wifiNetworks,
      dns: dns,
      qos: qos,
      parentalControls: parentalControls,
      has5Ghz: has5g,
      radio24Enabled: radio24Enabled,
      radio5Enabled: radio5Enabled,
      fetchedAt: DateTime.now(),
    );
  }

  // ─────────────────────────── XML Parsers ───────────────────────────

  RouterInfo _parseRouterInfo(String xml) {
    final items = parseXmlObject(xml, 'OBJ_DEVINFO_ID');
    final m = items.isNotEmpty
        ? items.first
        : (parseXmlInstances(xml).firstOrNull ?? const {});
    final modelRaw = (m['ModelName'] ?? '').trim();
    final modelDisplay = modelRaw.isEmpty
        ? 'ZTE Home Gateway'
        : (modelRaw.toUpperCase().startsWith('ZTE')
            ? modelRaw
            : 'ZTE $modelRaw');
    return RouterInfo(
      model: modelDisplay,
      serialNumber: m['SerialNumber'] ?? m['Sn'] ?? '',
      softwareVersion: m['SoftwareVer'] ?? '',
      hardwareVersion: m['HardwareVer'] ?? '',
      uptimeSeconds: _asInt(m['PoweronTime']),
      memoryPercent:
          m['MemUsage'] != null ? _asInt(m['MemUsage']) : null,
    );
  }

  DslStats _parseDslStats(String xml) {
    final list = parseXmlObject(xml, 'OBJ_DSLINTERFACE_ID');
    final m = list.isNotEmpty
        ? list.first
        : (parseXmlInstances(xml).firstOrNull ?? const {});
    if (m.isEmpty) {
      return const DslStats(status: 'Connected / Eth WAN', isUp: true);
    }

    final status = m['Status'] ?? m['LinkStatus'] ?? 'Down';
    final isUp = status.toLowerCase().contains('up') ||
        status.toLowerCase().contains('showtime') ||
        _asDouble(m['Downstream_current_rate']) > 0;

    // ZTE reports SNR & attenuation in tenths of dB (e.g. 138 -> 13.8 dB)
    double? parseTenthDb(String? raw) {
      if (raw == null || raw.isEmpty) return null;
      final v = double.tryParse(raw);
      if (v == null) return null;
      if (raw.contains('.')) return v;
      return v / 10.0;
    }

    return DslStats(
      isUp: isUp,
      status: status,
      modulation: m['ModulationType'] ?? m['StandardUsed'] ?? 'VDSL2',
      downCurrKbps: _asDouble(m['Downstream_current_rate']),
      upCurrKbps: _asDouble(m['Upstream_current_rate']),
      downMaxKbps: _asDouble(m['Downstream_max_rate']),
      upMaxKbps: _asDouble(m['Upstream_max_rate']),
      downSnrDb: parseTenthDb(m['Downstream_noise_margin']),
      upSnrDb: parseTenthDb(m['Upstream_noise_margin']),
      downAttenuationDb: parseTenthDb(m['Downstream_attenuation']),
      upAttenuationDb: parseTenthDb(m['Upstream_attenuation']),
    );
  }

  WanInfo _parseWanInfo(String xml) {
    final list = parseXmlObject(xml, 'ID_WAN_COMFIG');
    if (list.isEmpty) return const WanInfo();

    // Prefer default gateway or Connected WAN interface
    final chosen = list.firstWhere(
      (m) =>
          m['IsDefGW'] == '1' ||
          (m['ConnStatus'] ?? '').toLowerCase() == 'connected',
      orElse: () => list.first,
    );
    _lastWanInstId = chosen['_InstID'] ?? chosen['WANCViewName'] ?? '';

    final status = chosen['ConnStatus'] ?? 'Disconnected';
    final connected = status.toLowerCase() == 'connected' ||
        (chosen['IPAddress'] ?? '').isNotEmpty;

    final dnsList = <String>[
      if ((chosen['DNS1'] ?? '').isNotEmpty && chosen['DNS1'] != '0.0.0.0')
        chosen['DNS1']!,
      if ((chosen['DNS2'] ?? '').isNotEmpty && chosen['DNS2'] != '0.0.0.0')
        chosen['DNS2']!,
    ];

    return WanInfo(
      id: _lastWanInstId,
      connected: connected,
      connectionType:
          chosen['Addressingtype'] ?? chosen['LinkMode'] ?? 'PPPoE',
      ipv4Address: chosen['IPAddress'] ?? '',
      gateway: chosen['GateWay'] ?? chosen['Gateway'] ?? '',
      dnsServers: dnsList,
      username: chosen['UserName'] ?? '',
    );
  }

  _ZteOnOffRaw _parseOnOff(String xml) {
    final radioInsts = parseXmlObject(xml, 'OBJ_WLANCONFIGDRV_ID');
    final fallbackInsts = radioInsts.isNotEmpty
        ? radioInsts
        : parseXmlObject(xml, 'OBJ_WLANRADIO_ID');
    final timerInsts = parseXmlObject(xml, 'OBJ_WLANTIMER_ID');
    final timer = timerInsts.firstOrNull ?? const {};

    final radios = <_ZteRadioRaw>[];
    final source =
        fallbackInsts.isNotEmpty ? fallbackInsts : parseXmlInstances(xml);
    for (final m in source) {
      final id = m['_InstID'] ?? '';
      if (id.isEmpty && !m.containsKey('RadioStatus') && !m.containsKey('Band')) {
        continue;
      }
      final bandStr = (m['Band'] ?? '').toLowerCase();
      final is5g = bandStr.contains('5') ||
          id.endsWith('RD2') ||
          id.endsWith('.2');
      radios.add(_ZteRadioRaw(
        id: id.isEmpty ? (is5g ? 'DEV.WIFI.RD2' : 'DEV.WIFI.RD1') : id,
        band: is5g ? '5' : '2.4',
        bandWire: m['Band'] ?? (is5g ? '5GHz' : '2.4GHz'),
        enabled: (m['RadioStatus'] ?? m['Enable'] ?? '1') == '1',
      ));
    }

    return _ZteOnOffRaw(
      radios: radios,
      timerEnable: timer['TimerEnable'] ?? '0',
      startHour: timer['TimeStartHour'] ?? '0',
      startMin: timer['TimeStartMin'] ?? '0',
      endHour: timer['TimeEndHour'] ?? '0',
      endMin: timer['TimeEndMin'] ?? '0',
    );
  }

  List<_ZteRfRaw> _parseRfConfigs(String xml) {
    final insts = parseXmlObject(xml, 'OBJ_WLANSETTING_ID');
    final out = <_ZteRfRaw>[];
    for (final m in insts) {
      final id = m['_InstID'] ?? '';
      final bandWire = m['Band'] ?? '';
      final is5g = bandWire.contains('5') || id.endsWith('RD2');
      out.add(_ZteRfRaw(
        id: id,
        band: is5g ? '5' : '2.4',
        bandWire: bandWire.isEmpty ? (is5g ? '5GHz' : '2.4GHz') : bandWire,
        standard: m['Standard'] ?? (is5g ? 'a,n,ac,ax' : 'b,g,n,ax'),
        basicDataRates: m['BasicDataRates'] ?? '1,2',
        opDataRates: m['OpDataRates'] ?? '',
        mode11n: m['11nMode'] ?? '1',
        greenField: m['GreenField'] ?? '0',
        autoChannel: (m['AutoChannelEnabled'] ?? '1') == '1',
        skipDfs: (m['AutoChannelSkipDFS'] ?? '0') == '1',
        channel: _asInt(m['Channel']),
        sideBand: m['SideBand'] ?? '',
        bandwidth: m['BandWidth'] ?? (is5g ? '80MHz' : 'Auto'),
        muMimoEnable: m['MUMIMOEnable'],
        countryCode: m['CountryCode'] ?? 'EG',
        sgiEnabled: m['SGIEnabled'] ?? '1',
        beaconInterval: m['BeaconInterval'] ?? '100',
        txPowerPct: _parsePowerPct(m['TxPower'] ?? '100%'),
        preambleType: m['PreambleType'] ?? 'Long',
      ));
    }
    return out;
  }

  Future<String> _fetchDhcpBundle() async {
    Future<String?> probeDhcpView(String viewTag) async {
      String viewHtml = '';
      try {
        viewHtml = await _primeView(
          viewTag,
          customTimeout: const Duration(seconds: 5),
        );
      } catch (_) {
        return null;
      }
      if (viewHtml.isEmpty ||
          isViewNotFound(viewHtml) ||
          isSessionTimeout(viewHtml)) {
        return null;
      }

      final advertised = extractAdvertisedLuaTags(viewHtml);
      final tags = <String>[
        ...advertised.where((t) {
          final l = t.toLowerCase();
          return l.contains('dhcp') || l.contains('lanmgr') || l.contains('dns');
        }),
        'Localnet_LanMgrIpv4_DHCPBasicCfg_lua.lua',
        'lanmgr_dhcpbasic_lua.lua',
        'lan_dhcp_lua.lua',
        'dhcp_basic_lua.lua',
      ];
      final seen = <String>{};
      for (final tag in tags) {
        if (!seen.add(tag)) continue;
        final xml = await _fetchDirectData(tag);
        if (xml != null &&
            xml.isNotEmpty &&
            (xml.contains('OBJ_Br0AndDhcpsHosCfg_ID') ||
                xml.contains('OBJ_LANDNS_ID') ||
                xml.contains('OBJ_DHCPS_ID') ||
                xml.contains('DNSServer') ||
                xml.contains('MinAddress'))) {
          _dhcpView = viewTag;
          _dhcpTag = tag;
          return xml;
        }
      }
      return null;
    }

    final first = await probeDhcpView(_dhcpView);
    if (first != null) return first;

    await _ensureMenuTreeDiscovered();
    final extra = <String>{
      ..._discoveredMenuViews.where((v) {
        final l = v.toLowerCase();
        return l.contains('lanmgr') || l.contains('dhcp') || l.contains('lanipv4');
      }),
      'lanMgrIpv4',
      'lanMgr',
      'dhcpServer',
      'lanIpv4',
      'localNetLan',
    }..remove(_dhcpView);

    for (final v in extra) {
      final res = await probeDhcpView(v);
      if (res != null) return res;
    }
    return '';
  }

  static bool _looksLikeAesBase64(String raw) {
    final s = raw.trim();
    if (s.length < 24 || s.length % 4 != 0 || s.contains(' ')) return false;
    if (!RegExp(r'^[A-Za-z0-9+/]+=*$').hasMatch(s)) return false;
    try {
      final bytes = base64Decode(s);
      return bytes.isNotEmpty && bytes.length % 16 == 0;
    } catch (_) {
      return false;
    }
  }

  Future<({List<WifiSsidConfig> configs, List<_ZteSsidRaw> raw})>
      _parseWifiNetworks(
    String xml,
    List<_ZteRfRaw> rfList, {
    String? decryptToken,
  }) async {
    final apList = parseXmlObject(xml, 'OBJ_WLANAP_ID');
    final pskList = parseXmlObject(xml, 'OBJ_WLANPSK_ID');
    final encodedFields = extractEncodedFields(xml);
    final passIsEncoded = encodedFields.contains('KeyPassphrase') ||
        encodedFields.contains('PreSharedKey');
    final ssidIsEncoded =
        encodedFields.contains('ESSID') || encodedFields.contains('SSID');

    final pskByAp = <String, Map<String, String>>{};
    for (var i = 0; i < pskList.length; i++) {
      final p = pskList[i];
      final id = p['_InstID'] ?? '';
      if (i < apList.length) {
        final apId = apList[i]['_InstID'] ?? '';
        if (apId.isNotEmpty) pskByAp[apId] = p;
      }
      if (id.isNotEmpty) {
        final apKey = id.replaceAll(RegExp(r'\.PSK\d+$'), '');
        pskByAp[apKey] = p;
      }
    }

    final configs = <WifiSsidConfig>[];
    final raws = <_ZteSsidRaw>[];

    for (var i = 0; i < apList.length; i++) {
      final ap = apList[i];
      final apId = ap['_InstID'] ?? 'DEV.WIFI.AP${i + 1}';
      final apNum = _extractApNumber(apId, i + 1);
      final enabled = (ap['Enable'] ?? '1') == '1';

      // Keep primary 2.4G (AP1) and primary 5G (AP5) always, plus any enabled secondary SSID;
      // hide unused disabled guest/ISP placeholder SSIDs (AP2..AP4, AP6..AP8).
      final isPrimarySlot = apNum == 1 || apNum == 5 || i == 0;
      if (!enabled && !isPrimarySlot) continue;

      final rawSsid =
          (ap['ESSID'] ?? ap['SSID'] ?? ap['SsidName'] ?? '').trim();
      String ssid = rawSsid;
      if (ssidIsEncoded || (_getEncode && _looksLikeAesBase64(rawSsid))) {
        final dec = await _maybeDecryptField(
          rawSsid,
          true,
          decryptToken: decryptToken,
        );
        if (dec.isNotEmpty && !dec.contains('\uFFFD')) {
          ssid = dec.trim();
        }
      }
      final prefix = (ap['ESSIDPrefix'] ?? '').trim();
      if (prefix.isNotEmpty &&
          ssid.isNotEmpty &&
          !ssid.startsWith(prefix) &&
          ap['ESSIDPrefixEnable'] == '1') {
        ssid = '$prefix$ssid';
      }

      final is5g = apNum >= 5 ||
          (ap['WLANViewName'] ?? '').contains('RD2') ||
          ssid.toLowerCase().contains('5g');
      final band = is5g ? '5' : '2.4';

      final psk = pskByAp[apId] ?? (i < pskList.length ? pskList[i] : const {});
      final rawPass = psk['KeyPassphrase'] ?? psk['PreSharedKey'] ?? '';
      String decryptedPass = rawPass;
      if (passIsEncoded || (_getEncode && _looksLikeAesBase64(rawPass))) {
        decryptedPass = await _maybeDecryptField(
          rawPass,
          true,
          decryptToken: decryptToken,
        );
      }

      final rf = rfList.where((r) => r.band == band).firstOrNull;
      final activeRate = _inferSpeedRateFromRf(rf);

      final beacon = ap['BeaconType'] ?? 'WPAand11i';
      final normalizedSec = beacon == 'None' || beacon == 'Basic'
          ? 'None'
          : (beacon == '11i' ? '11i' : 'WPAand11i');

      final radioMatch = _lastRadios.where((r) => r.band == band).firstOrNull;

      raws.add(_ZteSsidRaw(
        apId: apId,
        pskId: psk['_InstID'] ?? '$apId.PSK1',
        band: band,
        maxClients: _asInt(ap['MaxUserNum'], fallback: 32),
        passEncoded: passIsEncoded,
        ssidEncoded: ssidIsEncoded,
        rawAp: Map<String, String>.from(ap),
        rawPsk: Map<String, String>.from(psk),
      ));

      configs.add(WifiSsidConfig(
        id: apId,
        band: band,
        ssid: ssid.isEmpty
            ? (ap['AliasName']?.trim().isNotEmpty == true
                ? ap['AliasName']!.trim()
                : (is5g ? 'Wi-Fi 5G' : 'Wi-Fi 2.4G'))
            : ssid,
        radioEnabled: radioMatch?.enabled ?? true,
        ssidEnabled: enabled,
        hidden: (ap['ESSIDHideEnable'] ?? '0') == '1',
        password: decryptedPass,
        passwordMasked: decryptedPass.isEmpty && rawPass.isNotEmpty,
        security: normalizedSec,
        isolate: (ap['VapIsolationEnable'] ?? '0') == '1',
        channel: rf != null ? (rf.autoChannel ? 0 : rf.channel) : 0,
        width: _normalizeWidthForUi(rf?.bandwidth ?? (is5g ? '80MHz' : 'Auto')),
        powerPct: rf?.txPowerPct ?? 100,
        standard: rf?.standard ?? (is5g ? 'a,n,ac,ax' : 'b,g,n,ax'),
        maxBitRate: activeRate == 'default' ? '0' : activeRate,
        country: rf?.countryCode ?? 'EG',
        maxClients: _asInt(ap['MaxUserNum'], fallback: 32),
      ));
    }

    return (configs: configs, raw: raws);
  }

  List<ConnectedDevice> _parseDevicesFromPayloads(
    List<({String tag, String xml})> payloads,
    Set<String> blockedMacs,
    Map<String, DeviceBandPreference> bandPrefs,
  ) {
    final byMac = <String, ConnectedDevice>{};

    // Process wireless-specific payloads first so they populate richer band/RSSI/byte stats
    final ordered = [...payloads]..sort((a, b) {
        int rank(String t) {
          final l = t.toLowerCase();
          if (l.contains('wlan_client') || l.contains('ssiddev')) return 0;
          if (l.contains('homepage') || l.contains('assoc')) return 1;
          return 2;
        }
        return rank(a.tag).compareTo(rank(b.tag));
      });

    for (final entry in ordered) {
      final tagLow = entry.tag.toLowerCase();
      final isWlanTag = tagLow.contains('wlan') ||
          tagLow.contains('ssiddev') ||
          tagLow.contains('wifi');

      final wlanObjs = parseXmlObject(entry.xml, 'OBJ_WLAN_AD_ID');
      final accessObjs = parseXmlObject(entry.xml, 'OBJ_ACCESSDEV_ID');
      final genericObjs = (wlanObjs.isEmpty && accessObjs.isEmpty)
          ? parseXmlInstances(entry.xml)
          : const <Map<String, String>>[];

      void absorb(List<Map<String, String>> list, {required bool defaultWlan}) {
        for (final m in list) {
          final rawMac = m['MACAddress'] ??
              m['MacAddress'] ??
              m['MacAddr'] ??
              m['PhysAddress'] ??
              '';
          final mac = normalizeMac(rawMac);
          if (mac.isEmpty || !mac.contains(':')) continue;

          final alias = (m['AliasName'] ??
                  m['Interface'] ??
                  m['InterfaceType'] ??
                  m['Port'] ??
                  m['SSID'] ??
                  m['_InstID'] ??
                  '')
              .toUpperCase();
          final bandHint = (m['Band'] ?? m['Frequency'] ?? '').toUpperCase();
          final ifaceLow =
              '${m['InterfaceType'] ?? ''} ${m['Interface'] ?? ''} ${m['AliasName'] ?? ''} ${m['Port'] ?? ''}'
                  .toLowerCase();

          String band;
          final apNum = _extractApNumber(alias, 0);
          if (bandHint.contains('5') ||
              alias.contains('5G') ||
              alias.contains('RD2') ||
              apNum >= 5) {
            band = '5';
          } else if (defaultWlan ||
              isWlanTag ||
              ifaceLow.contains('wlan') ||
              ifaceLow.contains('wifi') ||
              ifaceLow.contains('ssid') ||
              ifaceLow.contains('wireless') ||
              apNum >= 1) {
            band = '2.4';
          } else {
            band = 'lan';
          }

          final name = (m['HostName'] ?? m['DeviceName'] ?? m['Name'] ?? '').trim();
          final ip = (m['IPAddress'] ?? m['IPAddr'] ?? m['IpAddress'] ?? '').trim();
          final txBytes = int.tryParse(m['TXBytes'] ?? m['TxBytes'] ?? '');
          final rxBytes = int.tryParse(m['RXBytes'] ?? m['RxBytes'] ?? '');
          final rssi = m['RSSI'] != null ? int.tryParse(m['RSSI']!) : null;
          final activeStr = (m['Active'] ?? m['Status'] ?? '1').trim().toLowerCase();
          final isOnline = activeStr != '0' && activeStr != 'offline' && activeStr != 'false';

          final existing = byMac[mac];
          if (existing == null) {
            byMac[mac] = ConnectedDevice(
              mac: mac,
              ip: ip,
              hostname: name.isEmpty ? mac : name,
              online: isOnline,
              blocked: blockedMacs.contains(mac),
              band: band,
              rssiDbm: rssi,
              bandPreference: bandPrefs[mac] ?? DeviceBandPreference.auto,
              // From router AP perspective: TXBytes = sent TO client (download), RXBytes = received FROM client (upload)
              downloadBytes: txBytes,
              uploadBytes: rxBytes,
            );
          } else {
            // Merge richer fields (prefer non-MAC hostname, non-empty IP, wireless band over generic LAN, RSSI/bytes)
            byMac[mac] = ConnectedDevice(
              mac: mac,
              ip: existing.ip.isNotEmpty ? existing.ip : ip,
              hostname:
                  (existing.hostname != mac && existing.hostname.isNotEmpty)
                      ? existing.hostname
                      : (name.isEmpty ? existing.hostname : name),
              online: existing.online || isOnline,
              blocked: existing.blocked || blockedMacs.contains(mac),
              band:
                  existing.band == 'lan' && band != 'lan' ? band : existing.band,
              rssiDbm: existing.rssiDbm ?? rssi,
              bandPreference: existing.bandPreference,
              downloadBytes: existing.downloadBytes ?? txBytes,
              uploadBytes: existing.uploadBytes ?? rxBytes,
            );
          }
        }
      }

      absorb(wlanObjs, defaultWlan: true);
      absorb(accessObjs, defaultWlan: isWlanTag);
      absorb(genericObjs, defaultWlan: isWlanTag);
    }

    final list = byMac.values.toList()
      ..sort((a, b) =>
          a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    return list;
  }

  ({Set<String> blockedMacs, Map<String, DeviceBandPreference> bandPrefs})
      _parseAccessState(String parentXml, String macRuleXml) {
    final blocked = <String>{};
    final bandPrefs = <String, DeviceBandPreference>{};

    // Parental Controls block a MAC across all interfaces (only when NotAllowed)
    for (final m in parseXmlObject(parentXml, 'OBJ_PARENT_CONTROL_ID')) {
      final mac = normalizeMac(m['ChildId'] ?? '');
      if (mac.isEmpty) continue;
      final mode = (m['FilterMode'] ?? '').trim().toLowerCase();
      final isFullInternetBlock = mode.isEmpty || mode == 'notallowed';
      if ((m['Enable'] ?? '1') == '1' && isFullInternetBlock) blocked.add(mac);
    }

    // Per-SSID WLAN MAC Filter rules: track 2.4G vs 5G bans separately
    final banned24 = <String>{};
    final banned5 = <String>{};
    for (final m in parseXmlObject(macRuleXml, 'OBJ_WLANMACFILTER_ID')) {
      final mac = normalizeMac(m['MACAddress'] ?? '');
      if (mac.isEmpty) continue;
      final iface = (m['Interface'] ?? '').toUpperCase();
      final apNum = _extractApNumber(iface, 1);
      if (apNum >= 5 || iface.contains('5G')) {
        banned5.add(mac);
      } else {
        banned24.add(mac);
      }
    }

    final allRuleMacs = {...banned24, ...banned5};
    for (final mac in allRuleMacs) {
      final on24 = banned24.contains(mac);
      final on5 = banned5.contains(mac);
      if (on24 && on5) {
        blocked.add(mac);
      } else if (on5 && !on24) {
        // Banned from 5 GHz only => locked to 2.4 GHz
        bandPrefs[mac] = DeviceBandPreference.only24;
      } else if (on24 && !on5) {
        // Banned from 2.4 GHz only => locked to 5 GHz
        bandPrefs[mac] = DeviceBandPreference.only5;
      }
    }

    return (blockedMacs: blocked, bandPrefs: bandPrefs);
  }

  DnsConfig _parseDns(String dhcpXml, WanInfo wan) {
    final br = parseXmlObject(dhcpXml, 'OBJ_Br0AndDhcpsHosCfg_ID').firstOrNull;
    final landns = parseXmlObject(dhcpXml, 'OBJ_LANDNS_ID').firstOrNull;
    final dhcps = parseXmlObject(dhcpXml, 'OBJ_DHCPS_ID').firstOrNull;
    final fallback = (br == null && landns == null && dhcps == null)
        ? parseXmlInstances(dhcpXml).firstOrNull
        : null;
    final merged = <String, String>{
      ...?fallback,
      ...?dhcps,
      ...?br,
      ...?landns,
    };
    if (merged.isNotEmpty) {
      _lastDhcpFields = merged;
    }

    final d1 = merged['DNSServer1'] ??
        merged['DNSServers1'] ??
        merged['DnsServer1'] ??
        '';
    final d2 = merged['DNSServer2'] ??
        merged['DNSServers2'] ??
        merged['DnsServer2'] ??
        '';
    final wanD1 = wan.dnsServers.isNotEmpty ? wan.dnsServers[0] : '';
    final wanD2 = wan.dnsServers.length > 1 ? wan.dnsServers[1] : '';

    return DnsConfig(
      primaryDns: d1.isNotEmpty && d1 != '0.0.0.0' ? d1 : wanD1,
      secondaryDns: d2.isNotEmpty && d2 != '0.0.0.0' ? d2 : wanD2,
      dhcpEnabled: (merged['ServerEnable'] ?? '1') == '1',
      startIp: merged['MinAddress'] ?? merged['StartIP'] ?? '192.168.1.2',
      endIp: merged['MaxAddress'] ?? merged['EndIP'] ?? '192.168.1.254',
      routerLanIp: merged['IPAddr'] ?? merged['IPAddress'] ?? '192.168.1.1',
      endpointUsed: _dhcpTag,
    );
  }

  // ─────────────────────────── Mutations ───────────────────────────

  @override
  Future<void> setWifiRadioEnabled(bool enabled) async {
    await setWifiBands(
      enable24: enabled,
      enable5: enabled && _lastRadios.any((r) => r.band == '5'),
    );
  }

  @override
  Future<void> setWifiBands({
    required bool enable24,
    required bool enable5,
  }) async {
    if (_lastRadios.isEmpty) {
      final xml = await _safeGet(_wlanOnOffView, _wlanOnOffTag);
      if (xml != null) {
        final parsed = _parseOnOff(xml);
        _lastOnOff = parsed;
        _lastRadios = parsed.radios;
      }
    }

    final has5g = _lastRadios.any((r) => r.band == '5');
    if (enable5 && !has5g && _lastRadios.isNotEmpty) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'This router did not report a 5 GHz radio.',
        messageAr: 'لم يتم العثور على شريحة 5 GHz في هذا الراوتر.',
      );
    }

    final radios = _lastRadios.isNotEmpty
        ? _lastRadios
        : [
            _ZteRadioRaw(
                id: 'DEV.WIFI.RD1',
                band: '2.4',
                bandWire: '2.4GHz',
                enabled: enable24),
            _ZteRadioRaw(
                id: 'DEV.WIFI.RD2',
                band: '5',
                bandWire: '5GHz',
                enabled: enable5),
          ];

    final onoff = _lastOnOff ??
        _ZteOnOffRaw(
          radios: radios,
          timerEnable: '0',
          startHour: '0',
          startMin: '0',
          endHour: '0',
          endMin: '0',
        );

    final fields = <MapEntry<String, String>>[
      const MapEntry('IF_ACTION', 'Apply'),
      const MapEntry('RadioStatus', ''),
      MapEntry('TimerEnable', onoff.timerEnable),
    ];

    for (var i = 0; i < radios.length; i++) {
      final r = radios[i];
      final target = r.band == '5' ? enable5 : enable24;
      fields.add(MapEntry('_InstID_$i', r.id));
      fields.add(MapEntry('Band_$i', r.bandWire));
      fields.add(MapEntry('RadioStatus_$i', target ? '1' : '0'));
    }

    fields.addAll([
      MapEntry('TimeStartHour', onoff.startHour),
      MapEntry('TimeStartMin', onoff.startMin),
      MapEntry('TimeEndHour', onoff.endHour),
      MapEntry('TimeEndMin', onoff.endMin),
    ]);

    await _postMenuData(
      _wlanOnOffView,
      _wlanOnOffTag,
      fields,
      allowDisconnect: true,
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
    if (ssid.trim().isEmpty || ssid.length > 32) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'SSID must be between 1 and 32 characters.',
        messageAr: 'اسم الشبكة يجب أن يكون بين 1 و 32 حرفاً.',
      );
    }
    if (security != 'None' &&
        newPassword != null &&
        newPassword.isNotEmpty &&
        (newPassword.length < 8 || newPassword.length > 63)) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'Wi-Fi password must be 8–63 characters.',
        messageAr: 'كلمة مرور الواي فاي يجب أن تكون بين 8 و 63 حرفاً.',
      );
    }

    final raw = _lastSsids.where((s) => s.apId == id).firstOrNull;
    final pskId = raw?.pskId ?? '$id.PSK1';
    final beacon = security == 'None'
        ? 'None'
        : (security == '11i' ? '11i' : 'WPAand11i');
    final rawAp = raw?.rawAp ?? const <String, String>{};
    final rawPsk = raw?.rawPsk ?? const <String, String>{};

    final hasPass =
        security != 'None' && newPassword != null && newPassword.isNotEmpty;
    final keyField = rawPsk.containsKey('PreSharedKey') &&
            !rawPsk.containsKey('KeyPassphrase')
        ? 'PreSharedKey'
        : 'KeyPassphrase';

    Future<List<MapEntry<String, String>>> buildSsidFields({
      required bool encryptPass,
      required bool encryptSsid,
    }) async {
      final cleanSsid = ssid.trim();
      final toEncrypt = <String, String>{};
      if (encryptSsid && useNativeTransport) {
        toEncrypt['ESSID'] = cleanSsid;
      }
      if (hasPass && encryptPass && useNativeTransport) {
        toEncrypt[keyField] = newPassword;
      }
      final batch = await _maybeEncryptBatch(
        toEncrypt,
        encrypt: toEncrypt.isNotEmpty,
      );
      final wireSsid = batch.values['ESSID'] ?? cleanSsid;
      final encodeKey = batch.encodeKey;

      final fields = <MapEntry<String, String>>[
        const MapEntry('IF_ACTION', 'Apply'),
        MapEntry('_InstID', id),
        MapEntry('_InstID_PSK', pskId),
        if ((rawAp['WLANViewName'] ?? '').isNotEmpty)
          MapEntry('WLANViewName', rawAp['WLANViewName']!),
        if ((rawAp['AliasName'] ?? '').isNotEmpty)
          MapEntry('AliasName', rawAp['AliasName']!),
        const MapEntry('_PSKCONIG', 'Y'),
        const MapEntry('_WEPCONIG', 'N'),
        MapEntry('Enable', (ssidEnabled ?? true) ? '1' : '0'),
        MapEntry('ESSID', wireSsid),
        if (rawAp.containsKey('ESSIDPrefix'))
          MapEntry('ESSIDPrefix', rawAp['ESSIDPrefix']!),
        MapEntry('ESSIDHideEnable', hidden ? '1' : '0'),
        MapEntry('BeaconType', beacon),
        MapEntry('WPAAuthMode', rawAp['WPAAuthMode'] ?? 'PSKAuthentication'),
        MapEntry('11iAuthMode', rawAp['11iAuthMode'] ?? 'PSKAuthentication'),
        MapEntry('WPAEncryptType', rawAp['WPAEncryptType'] ?? 'AESEncryption'),
        MapEntry('11iEncryptType', rawAp['11iEncryptType'] ?? 'AESEncryption'),
        MapEntry('VapIsolationEnable', isolate ? '1' : '0'),
        MapEntry('MaxUserNum', '${raw?.maxClients ?? 32}'),
      ];

      if (hasPass) {
        fields.add(MapEntry(keyField, batch.values[keyField] ?? newPassword));
      }
      if (encodeKey != null && encodeKey.isNotEmpty) {
        fields.add(MapEntry('encode', encodeKey));
      }
      return fields;
    }

    final preferEncPass = _setEncode && (raw?.passEncoded ?? true);
    final preferEncSsid = _setEncode && (raw?.ssidEncoded ?? false);

    try {
      final fields = await buildSsidFields(
        encryptPass: preferEncPass,
        encryptSsid: preferEncSsid,
      );
      await _postMenuData(
        _wlanSsidView,
        _wlanSsidTag,
        fields,
        allowDisconnect: true,
      );
    } on RouterException catch (e) {
      if (e.code != RouterErrorCode.rejected ||
          !useNativeTransport ||
          (!hasPass && !preferEncSsid)) {
        rethrow;
      }
      // Retry once toggling encryption in case firmware disagrees with commConf
      final fallbackFields = await buildSsidFields(
        encryptPass: hasPass ? !preferEncPass : false,
        encryptSsid: false,
      );
      await _postMenuData(
        _wlanSsidView,
        _wlanSsidTag,
        fallbackFields,
        allowDisconnect: true,
      );
    }
  }

  @override
  Future<void> updateWifiRadioAndSpeed({
    required String id,
    required String speedRate,
    required int channel,
    required String width,
    required int powerPct,
  }) async {
    if (_lastRfConfigs.isEmpty) {
      final xml = await _safeGet(_wlanRfView, _wlanRfTag);
      if (xml != null) _lastRfConfigs = _parseRfConfigs(xml);
    }

    final is5gTarget = _extractApNumber(id, 1) >= 5 || id.contains('RD2');
    final targetBand = is5gTarget ? '5' : '2.4';
    final existing = _lastRfConfigs.where((r) => r.band == targetBand).firstOrNull ??
        _lastRfConfigs.firstOrNull ??
        _ZteRfRaw(
          id: is5gTarget ? 'DEV.WIFI.RD2' : 'DEV.WIFI.RD1',
          band: targetBand,
          bandWire: is5gTarget ? '5GHz' : '2.4GHz',
          standard: is5gTarget ? 'a,n,ac,ax' : 'b,g,n,ax',
          basicDataRates: is5gTarget ? '6,12,24' : '1,2',
          opDataRates: '',
          mode11n: '1',
          greenField: '0',
          autoChannel: true,
          skipDfs: false,
          channel: 0,
          sideBand: '',
          bandwidth: is5gTarget ? '80MHz' : 'Auto',
          muMimoEnable: null,
          countryCode: 'EG',
          sgiEnabled: '1',
          beaconInterval: '100',
          txPowerPct: 100,
          preambleType: 'Long',
        );

    final mapped = _mapSpeedToZteRf(existing, speedRate, width);
    final autoCh = channel <= 0;
    final powerClamped = powerPct.clamp(20, 100);

    List<MapEntry<String, String>> buildFields({required bool customRates}) {
      final f = <MapEntry<String, String>>[
        const MapEntry('IF_ACTION', 'Apply'),
        MapEntry('_InstID', existing.id),
        MapEntry(
            'BasicDataRates',
            customRates ? mapped.basicRates : existing.basicDataRates),
        MapEntry(
            'OpDataRates',
            customRates ? mapped.opRates : existing.opDataRates),
        MapEntry('11nMode', mapped.mode11n),
        MapEntry('GreenField', existing.greenField),
        MapEntry('AutoChannelEnabled', autoCh ? '1' : '0'),
        MapEntry('AutoChannelSkipDFS', existing.skipDfs ? '1' : '0'),
        MapEntry('Band', existing.bandWire),
        MapEntry('Channel', autoCh ? 'NULL' : '$channel'),
        MapEntry('SideBand', existing.sideBand),
        MapEntry('Standard', mapped.standard),
        MapEntry('BandWidth', mapped.bandwidth),
      ];
      if (existing.muMimoEnable != null) {
        f.add(MapEntry('MUMIMOEnable', existing.muMimoEnable!));
      }
      f.addAll([
        MapEntry('CountryCode', existing.countryCode),
        MapEntry('SGIEnabled', existing.sgiEnabled),
        MapEntry('BeaconInterval', existing.beaconInterval),
        MapEntry('TxPower', '$powerClamped%'),
        MapEntry('PreambleType', existing.preambleType),
      ]);
      return f;
    }

    try {
      await _postMenuData(
        _wlanRfView,
        _wlanRfTag,
        buildFields(customRates: true),
        allowDisconnect: true,
      );
    } on RouterException catch (e) {
      if (e.code != RouterErrorCode.rejected) rethrow;
      // Fallback: keep firmware's native BasicDataRates/OpDataRates and only switch Standard + BandWidth
      await _postMenuData(
        _wlanRfView,
        _wlanRfTag,
        buildFields(customRates: false),
        allowDisconnect: true,
      );
    }
  }

  @override
  Future<void> setDeviceBlocked(
    String mac,
    bool blocked, {
    String allowedFrom = '04:00',
    String allowedTo = '04:01',
  }) async {
    final normMac = normalizeMac(mac);
    final parentXml =
        await _safeGet('parentCtrl', 'firewall_parentctrl_lua.lua');
    final existingRules = parseXmlObject(parentXml ?? '', 'OBJ_PARENT_CONTROL_ID');
    final matching = existingRules
        .where((m) => normalizeMac(m['ChildId'] ?? '') == normMac)
        .toList();

    if (!blocked) {
      // Remove Parental Control rules for this MAC
      for (final r in matching) {
        final instId = r['_InstID'] ?? '';
        if (instId.isEmpty) continue;
        await _postMenuData('parentCtrl', 'firewall_parentctrl_lua.lua', [
          const MapEntry('IF_ACTION', 'Delete'),
          MapEntry('_InstID', instId),
        ]);
      }
      // Also remove any WLAN MAC Filter rules for this MAC
      final macXml =
          await _safeGet('wlanAdvanced', _wlanMacRuleTag);
      for (final m in parseXmlObject(macXml ?? '', 'OBJ_WLANMACFILTER_ID')) {
        if (normalizeMac(m['MACAddress'] ?? '') == normMac) {
          final id = m['_InstID'] ?? '';
          if (id.isNotEmpty) {
            await _postMenuData('wlanAdvanced', _wlanMacRuleTag, [
              const MapEntry('IF_ACTION', 'Delete'),
              MapEntry('_InstID', id),
            ]);
          }
        }
      }
      return;
    }

    // Block device 24/7 via Parental Control (covers Wi-Fi 2.4G + 5G + Wired LAN)
    final existingId = matching.firstOrNull?['_InstID'] ?? '-1';
    final cleanName = 'Block_${normMac.replaceAll(':', '').substring(6)}';
    try {
      await _postMenuData('parentCtrl', 'firewall_parentctrl_lua.lua', [
        const MapEntry('IF_ACTION', 'Apply'),
        MapEntry('_InstID', existingId),
        const MapEntry('Enable', '1'),
        MapEntry('Name', cleanName),
        MapEntry('ChildId', normMac),
        const MapEntry('Week', '127'),
        const MapEntry('StartHour', '0'),
        const MapEntry('StartMin', '0'),
        const MapEntry('EndHour', '23'),
        const MapEntry('EndMin', '59'),
        const MapEntry('FilterMode', 'NotAllowed'),
      ]);
    } catch (_) {
      // Fallback to WLAN MAC Filter Blacklist on primary SSID
      final primarySsid = _lastSsids.firstOrNull?.apId ?? 'DEV.WIFI.AP1';
      await _postMenuData('wlanAdvanced', _wlanMacRuleTag, [
        const MapEntry('IF_ACTION', 'Apply'),
        const MapEntry('_InstID', '-1'),
        MapEntry('MACAddress', normMac),
        MapEntry('Name', cleanName),
        MapEntry('Interface', primarySsid),
      ]);
    }
  }

  @override
  Future<void> setDeviceBandPreference(
    String mac,
    DeviceBandPreference preference, {
    String? hostname,
  }) async {
    final normMac = normalizeMac(mac);
    if (normMac.replaceAll(':', '').length != 12) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'Invalid MAC address.',
        messageAr: 'عنوان MAC غير صحيح.',
      );
    }

    if (_lastSsids.isEmpty) {
      final ssidXml = await _safeGet(_wlanSsidView, _wlanSsidTag);
      if (ssidXml != null) {
        final parsed = await _parseWifiNetworks(ssidXml, _lastRfConfigs);
        _lastSsids = parsed.raw;
      }
    }

    final ssids24 = _lastSsids.where((s) => s.band == '2.4').toList();
    final ssids5 = _lastSsids.where((s) => s.band == '5').toList();

    if (preference != DeviceBandPreference.auto && ssids5.isEmpty) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'This router did not report a 5 GHz Wi-Fi network.',
        messageAr: 'لم يتم العثور على شبكة 5 GHz على هذا الراوتر.',
      );
    }

    // 1. Remove any existing per-SSID MAC filter rules for this MAC first
    final macRuleXml =
        await _safeGet('wlanAdvanced', _wlanMacRuleTag);
    for (final m in parseXmlObject(macRuleXml ?? '', 'OBJ_WLANMACFILTER_ID')) {
      if (normalizeMac(m['MACAddress'] ?? '') == normMac) {
        final id = m['_InstID'] ?? '';
        if (id.isNotEmpty) {
          await _postMenuData('wlanAdvanced', _wlanMacRuleTag, [
            const MapEntry('IF_ACTION', 'Delete'),
            MapEntry('_InstID', id),
          ]);
        }
      }
    }

    if (preference == DeviceBandPreference.auto) {
      return;
    }

    // Determine which band's SSIDs must blacklist this MAC
    // only24 => ban from 5 GHz SSIDs; only5 => ban from 2.4 GHz SSIDs
    final bannedSsids =
        preference == DeviceBandPreference.only24 ? ssids5 : ssids24;
    final bannedIds = bannedSsids.map((s) => s.apId).toSet();
    if (bannedIds.isEmpty) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn: 'Target Wi-Fi band SSID was not found on the router.',
        messageAr: 'لم يتم العثور على شبكة التردد المستهدف في الراوتر.',
      );
    }

    // 2. Ensure ACLPolicy = Ban on the banned band's SSIDs (preserving others)
    final policyXml =
        await _safeGet('wlanAdvanced', _wlanMacAclTag);
    final policyInstances = parseXmlInstances(policyXml ?? '')
        .where((m) => (m['_InstID'] ?? '').isNotEmpty && m.containsKey('ACLPolicy'))
        .toList();

    if (policyInstances.isNotEmpty) {
      var needsUpdate = false;
      final fields = <MapEntry<String, String>>[
        const MapEntry('IF_ACTION', 'Apply'),
        MapEntry('_InstNum', '${policyInstances.length}'),
      ];
      for (var i = 0; i < policyInstances.length; i++) {
        final p = policyInstances[i];
        final instId = p['_InstID']!;
        final currentPolicy = p['ACLPolicy'] ?? 'Disabled';
        if (bannedIds.contains(instId) &&
            currentPolicy.toLowerCase() == 'allow') {
          throw const RouterException(
            code: RouterErrorCode.rejected,
            messageEn:
                'Wi-Fi MAC Filter is currently set to Whitelist (Allow). Switch it to Blacklist or Disabled in router settings first.',
            messageAr:
                'فلتر الـ MAC على هذا التردد مضبوط حالياً على القائمة البيضاء (Allow). حوّله أولاً لـ Blacklist أو Disabled لتجنب فصل الأجهزة.',
          );
        }
        final nextPolicy =
            bannedIds.contains(instId) ? 'Ban' : currentPolicy;
        if (nextPolicy != currentPolicy) needsUpdate = true;
        fields.add(MapEntry('_InstID_$i', instId));
        fields.add(MapEntry('ACLPolicy_$i', nextPolicy));
      }
      if (needsUpdate) {
        await _postMenuData(
          'wlanAdvanced',
          _wlanMacAclTag,
          fields,
        );
      }
    }

    // 3. Add a blacklist rule on every active SSID of the banned band
    final suffix = normMac.replaceAll(':', '').substring(6);
    final ruleName = preference == DeviceBandPreference.only24
        ? 'Lock24_$suffix'
        : 'Lock5G_$suffix';

    for (final ssidId in bannedIds) {
      await _postMenuData('wlanAdvanced', _wlanMacRuleTag, [
        const MapEntry('IF_ACTION', 'Apply'),
        const MapEntry('_InstID', '-1'),
        MapEntry('MACAddress', normMac),
        MapEntry('Name', ruleName),
        MapEntry('Interface', ssidId),
      ]);
    }
  }

  @override
  Future<void> updateDns({
    required String primaryDns,
    required String secondaryDns,
    required bool useIspDefault,
  }) async {
    if (_lastDhcpFields.isEmpty) {
      final xml = await _fetchDhcpBundle();
      if (xml.isNotEmpty) {
        _parseDns(xml, const WanInfo());
      }
    }

    final d1 = useIspDefault ? '0.0.0.0' : primaryDns.trim();
    final d2 = useIspDefault
        ? '0.0.0.0'
        : (secondaryDns.trim().isEmpty ? '0.0.0.0' : secondaryDns.trim());

    List<MapEntry<String, String>> buildDhcpFields({
      required bool ispIsOne,
    }) {
      final srcVal = useIspDefault
          ? (ispIsOne ? '1' : '0')
          : (ispIsOne ? '0' : '1');
      final orig = Map<String, String>.from(_lastDhcpFields);
      final instId = orig.remove('_InstID') ?? 'IGD.LD1';

      // Determine exact DNS parameter names used by this ZTE firmware
      final usePluralDns = orig.containsKey('DNSServers1') &&
          !orig.containsKey('DNSServer1');
      final dns1Key = usePluralDns ? 'DNSServers1' : 'DNSServer1';
      final dns2Key = usePluralDns ? 'DNSServers2' : 'DNSServer2';

      // Start with safe read-modify-write defaults + all existing firmware parameters
      final merged = <String, String>{
        'ServerEnable': orig['ServerEnable'] ?? '1',
        'IPAddr': orig['IPAddr'] ?? orig['IPAddress'] ?? '192.168.1.1',
        'SubMask': orig['SubMask'] ?? orig['SubnetMask'] ?? '255.255.255.0',
        'MinAddress': orig['MinAddress'] ?? orig['StartIP'] ?? '192.168.1.2',
        'MaxAddress': orig['MaxAddress'] ?? orig['EndIP'] ?? '192.168.1.254',
        'LeaseTime': orig['LeaseTime'] ?? '86400',
        ...orig,
      };
      // Remove read-only or conflicting keys before setting DNS overrides
      merged.remove('IF_ACTION');
      merged.remove('_sessionTOKEN');
      merged['DnsServerSource'] = srcVal;
      if (merged.containsKey('ISPDNS')) merged['ISPDNS'] = srcVal;
      if (merged.containsKey('Ipv4DnsOrigin')) {
        merged['Ipv4DnsOrigin'] = useIspDefault ? '0' : '1';
      }
      merged[dns1Key] = d1;
      merged[dns2Key] = d2;

      return [
        const MapEntry('IF_ACTION', 'Apply'),
        MapEntry('_InstID', instId),
        ...merged.entries.map((e) => MapEntry(e.key, e.value)),
      ];
    }

    // ZTE V9+ standard (H188A, H388X, H1601P, F670L): DnsServerSource=0 means Manual DNS, 1 means ISP DNS
    try {
      await _postMenuData(
        _dhcpView,
        _dhcpTag,
        buildDhcpFields(ispIsOne: true),
      );
    } on RouterException catch (e) {
      if (e.code != RouterErrorCode.rejected) rethrow;
      // Retry with inverted polarity on firmwares where DnsServerSource=1 means Manual DNS
      await _postMenuData(
        _dhcpView,
        _dhcpTag,
        buildDhcpFields(ispIsOne: false),
      );
    }
  }

  @override
  Future<void> reconnectPppoe() async {
    final viewTag = _lastWanUplink == '1' ? 'dslWanStatus' : 'ethWanStatus';
    final instId = _lastWanInstId.isNotEmpty ? _lastWanInstId : 'IGD.WD1.WCD1.WCPPP1';

    await _postMenuData(
      viewTag,
      _wanStatusTag,
      [
        const MapEntry('IF_ACTION', 'Disconnect'),
        MapEntry('_InstID', instId),
      ],
      allowDisconnect: true,
    );
    await Future<void>.delayed(const Duration(seconds: 2));
    await _postMenuData(
      viewTag,
      _wanStatusTag,
      [
        const MapEntry('IF_ACTION', 'Connect'),
        MapEntry('_InstID', instId),
      ],
      allowDisconnect: true,
    );
  }

  @override
  Future<void> changeAdminPassword(
      String oldPassword, String newPassword) async {
    if (newPassword.length < 6) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'New password must be at least 6 characters.',
        messageAr: 'كلمة المرور الجديدة يجب أن تكون 6 أحرف على الأقل.',
      );
    }

    String accView = 'accountMgr';
    String accTag = 'devauth_accountmgr_lua.lua';
    String accXml = '';

    await _ensureMenuTreeDiscovered();
    final accViews = <String>{
      'accountMgr',
      ..._discoveredMenuViews.where((v) {
        final l = v.toLowerCase();
        return l.contains('account') || l.contains('user') || l.contains('usr');
      }),
      'usrMgr',
      'userMgr',
      'devAccount',
    };

    for (final v in accViews) {
      String html = '';
      try {
        html = await _primeView(v, customTimeout: const Duration(seconds: 5));
      } catch (_) {
        continue;
      }
      if (isSessionTimeout(html)) continue;
      final tags = <String>{
        ...extractAdvertisedLuaTags(html).where((t) {
          final l = t.toLowerCase();
          return l.contains('account') || l.contains('user') || l.contains('auth');
        }),
        'devauth_accountmgr_lua.lua',
        'account_mgr_lua.lua',
      };
      for (final t in tags) {
        final xml = await _fetchDirectData(t);
        if (xml != null &&
            (xml.contains('OBJ_USERINFO_ID') || xml.contains('Username'))) {
          accView = v;
          accTag = t;
          accXml = xml;
          break;
        }
      }
      if (accXml.isNotEmpty) break;
    }

    if (accXml.isEmpty) {
      accXml = await _getMenuData(accView, accTag);
    }
    final users = parseXmlObject(accXml, 'OBJ_USERINFO_ID');
    final encoded = extractEncodedFields(accXml);
    final activeUser = _creds?.username ?? 'vodafone';

    final target = users.firstWhere(
      (u) => (u['Username'] ?? '').toLowerCase() == activeUser.toLowerCase(),
      orElse: () => users.firstOrNull ??
          {
            '_InstID': 'IGD.AU1',
            'Right': '1',
            'Enable': '1',
            'Username': activeUser,
          },
    );

    final shouldEnc = _setEncode &&
        (encoded.isEmpty ||
            encoded.contains('Password') ||
            encoded.contains('NewPassword'));

    Future<List<MapEntry<String, String>>> buildPassFields(bool encrypt) async {
      final batch = await _maybeEncryptBatch(
        {'Password': oldPassword, 'NewPassword': newPassword},
        encrypt: encrypt,
      );
      return <MapEntry<String, String>>[
        const MapEntry('IF_ACTION', 'Apply'),
        MapEntry('_InstID', target['_InstID'] ?? 'IGD.AU1'),
        MapEntry('Right', target['Right'] ?? '1'),
        MapEntry('Enable', target['Enable'] ?? '1'),
        MapEntry('Username', target['Username'] ?? activeUser),
        MapEntry('Password', batch.values['Password'] ?? oldPassword),
        MapEntry('NewPassword', batch.values['NewPassword'] ?? newPassword),
        if (batch.encodeKey != null && batch.encodeKey!.isNotEmpty)
          MapEntry('encode', batch.encodeKey!),
      ];
    }

    try {
      await _postMenuData(accView, accTag, await buildPassFields(shouldEnc));
    } on RouterException catch (e) {
      if (e.code != RouterErrorCode.rejected || !useNativeTransport) rethrow;
      await _postMenuData(accView, accTag, await buildPassFields(!shouldEnc));
    }
  }

  @override
  Future<void> reboot() async {
    await _ensureMenuTreeDiscovered();
    // ZTE V9+ (H188A, H1601P, F670L, F6600P) advertises reboot under `rebootAndReset`
    // (or `devMgr` / `sysMgr` / `devRestart` on older variants).
    final candidateViews = <String>{
      'rebootAndReset',
      ..._discoveredMenuViews.where((v) {
        final l = v.toLowerCase();
        return l.contains('reboot') ||
            l.contains('restart') ||
            l.contains('devmgr') ||
            l.contains('sysmgr');
      }),
      'devMgr',
      'sysMgr',
      'devRestart',
      'rebootMgr',
    };

    String chosenView = 'rebootAndReset';
    String chosenTag = 'devmgr_restartmgr_lua.lua';
    bool foundAdvertised = false;

    for (final v in candidateViews) {
      String html = '';
      try {
        html = await _primeView(v, customTimeout: const Duration(seconds: 5));
      } catch (_) {
        continue;
      }
      if (html.isEmpty || isViewNotFound(html) || isSessionTimeout(html)) {
        continue;
      }
      final adv = extractAdvertisedLuaTags(html);
      final restartTag = adv
          .where((t) {
            final l = t.toLowerCase();
            return l.contains('restart') || l.contains('reboot');
          })
          .firstOrNull;
      if (restartTag != null) {
        chosenView = v;
        chosenTag = restartTag;
        foundAdvertised = true;
        break;
      }
      if (!foundAdvertised && html.isNotEmpty) {
        chosenView = v;
      }
    }

    try {
      await _postMenuData(
        chosenView,
        chosenTag,
        const [
          MapEntry('IF_ACTION', 'Restart'),
          MapEntry('Btn_restart', ''),
        ],
        allowDisconnect: true,
        allowDirectOn404: true,
      );
    } on RouterException catch (e) {
      if (e.code != RouterErrorCode.rejected) rethrow;
      // Fallback for ZTE builds expecting `IF_ACTION=DevRestart` or `devMgr` view
      await _postMenuData(
        chosenView == 'devMgr' ? 'rebootAndReset' : 'devMgr',
        chosenTag,
        const [
          MapEntry('IF_ACTION', 'DevRestart'),
          MapEntry('Btn_restart', ''),
        ],
        allowDisconnect: true,
        allowDirectOn404: true,
      );
    }
    _loggedIn = false;
  }

  // ─────────────────────────── QoS & Bandwidth Control ───────────────────────────

  QosConfig _parseQosConfig({
    required String basicXml,
    required String shaperXml,
    required String speedXml,
    required String typeXml,
    required String queueXml,
  }) {
    final basicList = parseXmlObject(basicXml, 'OBJ_QOSQB_ID');
    final shaperList = parseXmlObject(shaperXml, 'OBJ_QOSSHAPER_CONF_ID');
    final speedList = parseXmlObject(speedXml, 'OBJ_QOSQP_ID');
    final typeList = parseXmlObject(typeXml, 'OBJ_QOSQC_ID');
    final queueList = parseXmlObject(queueXml, 'OBJ_QOSQQ_ID');

    final hasAnyQosData = basicXml.contains('OBJ_QOSQB_ID') ||
        shaperXml.contains('OBJ_QOSSHAPER_CONF_ID') ||
        speedXml.contains('OBJ_QOSQP_ID') ||
        typeXml.contains('OBJ_QOSQC_ID') ||
        queueXml.contains('OBJ_QOSQQ_ID');

    final enabled = basicList.isNotEmpty && (basicList.first['Enable'] ?? '0') == '1';

    double? globalMaxMbps;
    for (final s in shaperList) {
      if ((s['Enable'] ?? '0') != '1') continue;
      final rateBps = _asDouble(s['ShapingRate']);
      if (rateBps > 0) {
        final mbps = rateBps / 1000000.0;
        if ((s['Alias'] ?? '').startsWith('VC_') || globalMaxMbps == null) {
          globalMaxMbps = double.parse(mbps.toStringAsFixed(1));
        }
      }
    }

    // Policer ID -> Mbps
    final policerMbpsById = <String, double>{};
    for (final p in speedList) {
      final id = p['_InstID'] ?? '';
      final bps = _asDouble(p['CommittedRate']);
      if (id.isNotEmpty && bps > 0) {
        policerMbpsById[id] = double.parse((bps / 1000000.0).toStringAsFixed(1));
      }
    }

    // Reconstruct per-device rules + active mode
    QosPresetMode activeMode = QosPresetMode.balanced;
    String? priorityDeviceMac;
    final byMac = <String, DeviceQosRule>{};

    for (final r in typeList) {
      if ((r['Enable'] ?? '1') == '0') continue;
      final alias = (r['Alias'] ?? '').trim();
      final instId = r['_InstID'] ?? '';
      if (alias == 'VC_MODE_GAMING') {
        activeMode = QosPresetMode.gaming;
        continue;
      }
      if (alias == 'VC_MODE_STREAMING') {
        activeMode = QosPresetMode.streaming;
        continue;
      }
      if (alias == 'VC_MODE_FAIR') {
        activeMode = QosPresetMode.fairShare;
        continue;
      }

      final macSrc = (r['MACSrc'] ?? '').trim();
      final macDest = (r['MACDest'] ?? '').trim();
      final rawMac = macDest.isNotEmpty ? macDest : macSrc;
      if (rawMac.isEmpty) continue;
      final normMac = normalizeMac(rawMac);

      final prev = byMac[normMac] ?? DeviceQosRule(mac: normMac);
      final policerId = (r['PolicerQueue'] ?? '').trim();
      final rateMbps = policerMbpsById[policerId];

      double? dl = prev.downloadLimitMbps;
      double? ul = prev.uploadLimitMbps;
      String? dlPol = prev.downloadPolicerId;
      String? ulPol = prev.uploadPolicerId;
      String? dlRule = prev.downloadRuleId;
      String? ulRule = prev.uploadRuleId;
      String? prioRule = prev.priorityRuleId;
      DevicePriority prio = prev.priority;

      if (alias.startsWith('VC_QC_DL_') ||
          (macDest.isNotEmpty && rateMbps != null)) {
        dl = rateMbps;
        dlPol = policerId.isNotEmpty ? policerId : dlPol;
        dlRule = instId.isNotEmpty ? instId : dlRule;
      } else if (alias.startsWith('VC_QC_UL_') ||
          (macSrc.isNotEmpty && rateMbps != null)) {
        ul = rateMbps;
        ulPol = policerId.isNotEmpty ? policerId : ulPol;
        ulRule = instId.isNotEmpty ? instId : ulRule;
      } else {
        final dscp = _asInt(r['DscpMark'], fallback: -1);
        final tc = _asInt(r['TrafficClass'], fallback: 0);
        if (dscp >= 34 || tc == 1) {
          prio = DevicePriority.high;
          prioRule = instId.isNotEmpty ? instId : prioRule;
          priorityDeviceMac ??= normMac;
        } else if (dscp == 8 || tc >= 4) {
          prio = DevicePriority.low;
          prioRule = instId.isNotEmpty ? instId : prioRule;
        }
      }

      byMac[normMac] = DeviceQosRule(
        mac: normMac,
        downloadLimitMbps: dl,
        uploadLimitMbps: ul,
        priority: prio,
        downloadPolicerId: dlPol,
        uploadPolicerId: ulPol,
        downloadRuleId: dlRule,
        uploadRuleId: ulRule,
        priorityRuleId: prioRule,
      );
    }

    // If firmware only exposes Basic QoS (`qos_basic_m.lua`) without `qosType`,
    // infer active Smart Mode from DefaultDSCPMark when QoS is enabled.
    if (activeMode == QosPresetMode.balanced && enabled && basicList.isNotEmpty) {
      final dscp = (basicList.first['DefaultDSCPMark'] ?? '').trim();
      if (dscp == '46') {
        activeMode = QosPresetMode.gaming;
      } else if (dscp == '34') {
        activeMode = QosPresetMode.streaming;
      } else if (dscp == '0') {
        activeMode = QosPresetMode.fairShare;
      }
    }

    String scheduler = 'SP';
    if (queueList.isNotEmpty) {
      final alg = (queueList.first['SchedulerAlgorithm'] ?? '').trim();
      if (alg.isNotEmpty) scheduler = alg;
    }

    return QosConfig(
      enabled: enabled,
      activeMode: activeMode,
      globalMaxMbps: globalMaxMbps,
      schedulerAlgorithm: scheduler,
      priorityDeviceMac: priorityDeviceMac,
      deviceRules: byMac.values.toList(),
      supported: hasAnyQosData,
    );
  }

  Future<void> _saveQosBasic({
    required bool enabled,
    String? defaultDscpMark,
    String? defaultVlanPrioMark,
  }) async {
    final existingXml = await _safeGet('qosBasic', 'qos_basic_m.lua');
    final existing =
        parseXmlObject(existingXml ?? '', 'OBJ_QOSQB_ID').firstOrNull ??
            const {};
    final useCbiPrefix =
        existing.keys.any((k) => k.startsWith('OBJ_QOSQB_ID.'));
    final instId = existing['_InstID'] ?? 'IGD';
    final dscp = defaultDscpMark ?? existing['DefaultDSCPMark'] ?? '';
    final vlan = defaultVlanPrioMark ?? existing['DefaultVlanprioMark'] ?? '';

    if (useCbiPrefix) {
      await _postMenuData('qosBasic', 'qos_basic_m.lua', [
        const MapEntry('IF_ACTION', 'Apply'),
        MapEntry('OBJ_QOSQB_ID._OBJ_InstID', instId),
        MapEntry('OBJ_QOSQB_ID.Enable', enabled ? '1' : '0'),
        MapEntry(
          'OBJ_QOSQB_ID.DefaultTrafficClass',
          existing['DefaultTrafficClass'] ?? '',
        ),
        MapEntry(
          'OBJ_QOSQB_ID.DefaultPolicer',
          existing['DefaultPolicer'] ?? '',
        ),
        if (dscp.isNotEmpty) MapEntry('OBJ_QOSQB_ID.DefaultDSCPMark', dscp),
        if (vlan.isNotEmpty) MapEntry('OBJ_QOSQB_ID.DefaultVlanprioMark', vlan),
      ]);
      return;
    }

    await _postMenuData('qosBasic', 'qos_basic_m.lua', [
      const MapEntry('IF_ACTION', 'Apply'),
      MapEntry('_InstID', instId),
      MapEntry('Enable', enabled ? '1' : '0'),
      if ((existing['DefaultTrafficClass'] ?? '').isNotEmpty)
        MapEntry('DefaultTrafficClass', existing['DefaultTrafficClass']!),
      if ((existing['DefaultPolicer'] ?? '').isNotEmpty)
        MapEntry('DefaultPolicer', existing['DefaultPolicer']!),
      if (dscp.isNotEmpty) MapEntry('DefaultDSCPMark', dscp),
      if (vlan.isNotEmpty) MapEntry('DefaultVlanprioMark', vlan),
    ]);
  }

  @override
  Future<void> setQosEnabled(bool enabled) async {
    await _saveQosBasic(enabled: enabled);
  }

  @override
  Future<void> setGlobalSpeedCap(double? maxMbps) async {
    if (_missingViews.contains('qosShaper')) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'Global WAN speed cap is not exposed by this ZTE router firmware/account (Basic QoS & Smart Modes are supported).',
        messageAr:
            'تحديد السرعة القصوى للشبكة بالكامل غير متاح في صلاحيات حساب هذا الراوتر (يدعم تشغيل QoS والأوضاع الذكية فقط).',
      );
    }
    final shaperXml = await _safeGet('qosShaper', 'qos_shaper_lua.lua');
    if (_missingViews.contains('qosShaper')) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'Global WAN speed cap is not exposed by this ZTE router firmware/account (Basic QoS & Smart Modes are supported).',
        messageAr:
            'تحديد السرعة القصوى للشبكة بالكامل غير متاح في صلاحيات حساب هذا الراوتر (يدعم تشغيل QoS والأوضاع الذكية فقط).',
      );
    }
    final shapers = parseXmlObject(shaperXml ?? '', 'OBJ_QOSSHAPER_CONF_ID');
    final existing = shapers
        .where((s) =>
            (s['Alias'] ?? '') == 'VC_GLOBAL_CAP' ||
            (s['Interface'] ?? '').toUpperCase().contains('WAN'))
        .firstOrNull;

    if (maxMbps == null || maxMbps <= 0) {
      if (existing != null && (existing['_InstID'] ?? '').isNotEmpty) {
        await _postMenuData('qosShaper', 'qos_shaper_lua.lua', [
          const MapEntry('IF_ACTION', 'Delete'),
          MapEntry('_InstID', existing['_InstID']!),
        ]);
      }
      return;
    }

    // Ensure QoS master switch is enabled
    try {
      await setQosEnabled(true);
    } catch (_) {}

    final bps = (maxMbps * 1000000).round().clamp(8192, 100000000);
    final iface =
        _lastWanInstId.isNotEmpty ? _lastWanInstId : (existing?['Interface'] ?? 'WAN');

    await _postMenuData('qosShaper', 'qos_shaper_lua.lua', [
      const MapEntry('IF_ACTION', 'Apply'),
      MapEntry('_InstID', existing?['_InstID'] ?? '-1'),
      const MapEntry('Enable', '1'),
      const MapEntry('Alias', 'VC_GLOBAL_CAP'),
      MapEntry('Interface', iface.isEmpty ? 'WAN' : iface),
      MapEntry('ShapingRate', '$bps'),
    ]);
  }

  Future<String?> _upsertZtePolicer(String alias, double mbps) async {
    final speedXml = await _safeGet('qosSpeed', 'qos_speed_lua.lua');
    final policers = parseXmlObject(speedXml ?? '', 'OBJ_QOSQP_ID');
    final existing =
        policers.where((p) => (p['Alias'] ?? '') == alias).firstOrNull;

    final bps = (mbps * 1000000).round().clamp(8192, 100000000);
    final burst = (bps ~/ 8).clamp(4096, 1000000);
    final resp = await _postMenuData('qosSpeed', 'qos_speed_lua.lua', [
      const MapEntry('IF_ACTION', 'Apply'),
      MapEntry('_InstID', existing?['_InstID'] ?? '-1'),
      const MapEntry('Enable', '1'),
      MapEntry('Alias', alias),
      MapEntry('CommittedRate', '$bps'),
      MapEntry('CommittedBurstSize', '$burst'),
      const MapEntry('MeterType', 'SimpleTokenBucket'),
      const MapEntry('ConformingAction', '0'),
      const MapEntry('NonConformingAction', '0'),
    ]);

    if (existing != null && (existing['_InstID'] ?? '').isNotEmpty) {
      return existing['_InstID']!;
    }
    // Extract newly created _InstID from response or re-fetch
    final respInsts = parseXmlObject(resp ?? '', 'OBJ_QOSQP_ID');
    final matchInResp =
        respInsts.where((p) => (p['Alias'] ?? '') == alias).firstOrNull;
    if (matchInResp != null && (matchInResp['_InstID'] ?? '').isNotEmpty) {
      return matchInResp['_InstID']!;
    }
    final refreshed = await _safeGet('qosSpeed', 'qos_speed_lua.lua');
    final refreshedList = parseXmlObject(refreshed ?? '', 'OBJ_QOSQP_ID');
    return refreshedList
        .where((p) => (p['Alias'] ?? '') == alias)
        .firstOrNull?['_InstID'];
  }

  Future<void> _deleteZtePolicerByAlias(String alias) async {
    final speedXml = await _safeGet('qosSpeed', 'qos_speed_lua.lua');
    final policers = parseXmlObject(speedXml ?? '', 'OBJ_QOSQP_ID');
    for (final p in policers) {
      if ((p['Alias'] ?? '') == alias && (p['_InstID'] ?? '').isNotEmpty) {
        await _postMenuData('qosSpeed', 'qos_speed_lua.lua', [
          const MapEntry('IF_ACTION', 'Delete'),
          MapEntry('_InstID', p['_InstID']!),
        ]);
      }
    }
  }

  Future<void> _deleteZteClassRulesByPrefix(String prefix) async {
    final typeXml = await _safeGet('qosType', 'qos_type_lua.lua');
    final rules = parseXmlObject(typeXml ?? '', 'OBJ_QOSQC_ID');
    for (final r in rules) {
      final alias = (r['Alias'] ?? '').trim();
      final id = r['_InstID'] ?? '';
      if (id.isNotEmpty && alias.startsWith(prefix)) {
        await _postMenuData('qosType', 'qos_type_lua.lua', [
          const MapEntry('IF_ACTION', 'Delete'),
          MapEntry('_InstID', id),
        ]);
      }
    }
  }

  Future<void> _upsertZteClassRule(
    String alias,
    List<MapEntry<String, String>> extraFields,
  ) async {
    final typeXml = await _safeGet('qosType', 'qos_type_lua.lua');
    final rules = parseXmlObject(typeXml ?? '', 'OBJ_QOSQC_ID');
    final existing =
        rules.where((r) => (r['Alias'] ?? '') == alias).firstOrNull;

    await _postMenuData('qosType', 'qos_type_lua.lua', [
      const MapEntry('IF_ACTION', 'Apply'),
      MapEntry('_InstID', existing?['_InstID'] ?? '-1'),
      const MapEntry('Enable', '1'),
      MapEntry('Alias', alias),
      ...extraFields,
    ]);
  }

  @override
  Future<void> setDeviceQos({
    required String mac,
    double? downloadMbps,
    double? uploadMbps,
    required DevicePriority priority,
    String? hostname,
  }) async {
    if (_missingViews.contains('qosType') ||
        ((downloadMbps != null || uploadMbps != null) &&
            _missingViews.contains('qosSpeed'))) {
      throw const RouterException(
        code: RouterErrorCode.unsupported,
        messageEn:
            'Per-device speed limits and priority rules are not exposed by this ZTE router firmware/account (Basic QoS & Smart Modes are supported).',
        messageAr:
            'تحديد السرعة والأولوية لكل جهاز غير متاح في صلاحيات حساب هذا الراوتر (يدعم تشغيل QoS والأوضاع الذكية فقط).',
      );
    }

    final norm = normalizeMac(mac);
    final hex = norm.replaceAll(':', '');
    final dl = (downloadMbps != null && downloadMbps > 0) ? downloadMbps : null;
    final ul = (uploadMbps != null && uploadMbps > 0) ? uploadMbps : null;

    if (dl != null || ul != null || priority != DevicePriority.normal) {
      try {
        await setQosEnabled(true);
      } catch (_) {}
    }

    final dlPolAlias = 'VC_DL_$hex';
    final ulPolAlias = 'VC_UL_$hex';
    final dlRuleAlias = 'VC_QC_DL_$hex';
    final ulRuleAlias = 'VC_QC_UL_$hex';
    final prioRuleAlias = 'VC_QC_PRIO_$hex';

    // 1. Download limit (traffic destined to device MAC)
    if (dl != null) {
      final polId = await _upsertZtePolicer(dlPolAlias, dl);
      await _upsertZteClassRule(dlRuleAlias, [
        const MapEntry('AllInterface', '1'),
        MapEntry('MACDest', norm),
        if (polId != null && polId.isNotEmpty) MapEntry('PolicerQueue', polId),
        const MapEntry('TrafficClass', '2'),
      ]);
    } else {
      await _deleteZteClassRulesByPrefix(dlRuleAlias);
      await _deleteZtePolicerByAlias(dlPolAlias);
    }

    // 2. Upload limit (traffic sourced from device MAC)
    if (ul != null) {
      final polId = await _upsertZtePolicer(ulPolAlias, ul);
      await _upsertZteClassRule(ulRuleAlias, [
        const MapEntry('AllInterface', '1'),
        MapEntry('MACSrc', norm),
        if (polId != null && polId.isNotEmpty) MapEntry('PolicerQueue', polId),
        const MapEntry('TrafficClass', '3'),
      ]);
    } else {
      await _deleteZteClassRulesByPrefix(ulRuleAlias);
      await _deleteZtePolicerByAlias(ulPolAlias);
    }

    // 3. Per-device Priority (High = DSCP EF 46 / TC 1, Low = DSCP CS1 8 / TC 4)
    if (priority == DevicePriority.high) {
      await _upsertZteClassRule(prioRuleAlias, [
        const MapEntry('AllInterface', '1'),
        MapEntry('MACSrc', norm),
        const MapEntry('DscpMark', '46'),
        const MapEntry('VlanPrioMark', '6'),
        const MapEntry('TrafficClass', '1'),
      ]);
    } else if (priority == DevicePriority.low) {
      await _upsertZteClassRule(prioRuleAlias, [
        const MapEntry('AllInterface', '1'),
        MapEntry('MACSrc', norm),
        const MapEntry('DscpMark', '8'),
        const MapEntry('VlanPrioMark', '1'),
        const MapEntry('TrafficClass', '4'),
      ]);
    } else {
      await _deleteZteClassRulesByPrefix(prioRuleAlias);
    }
  }

  Future<void> _setZteQueueAlgorithm(String algorithm) async {
    final queueXml = await _safeGet('qosQueue', 'qos_queue_lua.lua');
    final queues = parseXmlObject(queueXml ?? '', 'OBJ_QOSQQ_ID');
    if (queues.isEmpty) return;
    final q = queues.first;
    final id = q['_InstID'] ?? '';
    if (id.isEmpty) return;
    await _postMenuData('qosQueue', 'qos_queue_lua.lua', [
      const MapEntry('IF_ACTION', 'Apply'),
      MapEntry('_InstID', id),
      MapEntry('Enable', q['Enable'] ?? '1'),
      MapEntry('SchedulerAlgorithm', algorithm),
      if ((q['QueueInterface'] ?? '').isNotEmpty)
        MapEntry('QueueInterface', q['QueueInterface']!),
      if ((q['QueueNum'] ?? '').isNotEmpty) MapEntry('QueueNum', q['QueueNum']!),
      if ((q['Weight'] ?? '').isNotEmpty) MapEntry('Weight', q['Weight']!),
    ]);
  }

  @override
  Future<void> applyQosPresetMode(
    QosPresetMode mode, {
    String? priorityMac,
    double? totalLineMbps,
    List<String> onlineDeviceMacs = const [],
  }) async {
    // On ZTE firmware that only exposes `qosBasic` (`qos_basic_m.lua`) and returns
    // 404 for `qosType`/`qosSpeed`/`qosShaper` (e.g. Vodafone ZTE H1601P V9),
    // apply the Smart Mode directly via hardware DSCP + VLAN priority marking!
    if (_missingViews.contains('qosType')) {
      switch (mode) {
        case QosPresetMode.gaming:
          await _saveQosBasic(
            enabled: true,
            defaultDscpMark: '46',
            defaultVlanPrioMark: '6',
          );
          return;
        case QosPresetMode.streaming:
          await _saveQosBasic(
            enabled: true,
            defaultDscpMark: '34',
            defaultVlanPrioMark: '4',
          );
          return;
        case QosPresetMode.fairShare:
          await _saveQosBasic(
            enabled: true,
            defaultDscpMark: '0',
            defaultVlanPrioMark: '0',
          );
          return;
        case QosPresetMode.balanced:
          await _saveQosBasic(
            enabled: false,
            defaultDscpMark: '-1',
            defaultVlanPrioMark: '-1',
          );
          return;
      }
    }

    // Clear previous preset mode markers
    await _deleteZteClassRulesByPrefix('VC_MODE_');

    if (mode == QosPresetMode.balanced) {
      try {
        await _setZteQueueAlgorithm('WRR');
      } catch (_) {}
      return;
    }

    await setQosEnabled(true);

    if (mode == QosPresetMode.gaming) {
      try {
        await _setZteQueueAlgorithm('SP');
      } catch (_) {}
      await _upsertZteClassRule('VC_MODE_GAMING', const [
        MapEntry('AllInterface', '1'),
        MapEntry('L3ProtocolList', 'UDP'),
        MapEntry('TcpAck', '1'),
        MapEntry('DscpMark', '46'),
        MapEntry('VlanPrioMark', '6'),
        MapEntry('TrafficClass', '1'),
      ]);
      if (priorityMac != null && priorityMac.trim().isNotEmpty) {
        await setDeviceQos(
          mac: priorityMac,
          priority: DevicePriority.high,
        );
      }
      return;
    }

    if (mode == QosPresetMode.streaming) {
      try {
        await _setZteQueueAlgorithm('WFQ');
      } catch (_) {}
      await _upsertZteClassRule('VC_MODE_STREAMING', const [
        MapEntry('AllInterface', '1'),
        MapEntry('L3ProtocolList', 'TCP'),
        MapEntry('DestPort', '443'),
        MapEntry('DestPortMax', '443'),
        MapEntry('DscpMark', '34'),
        MapEntry('VlanPrioMark', '4'),
        MapEntry('TrafficClass', '2'),
      ]);
      if (priorityMac != null && priorityMac.trim().isNotEmpty) {
        await setDeviceQos(
          mac: priorityMac,
          priority: DevicePriority.high,
        );
      }
      return;
    }

    if (mode == QosPresetMode.fairShare) {
      try {
        await _setZteQueueAlgorithm('WFQ');
      } catch (_) {}
      await _upsertZteClassRule('VC_MODE_FAIR', const [
        MapEntry('AllInterface', '1'),
        MapEntry('DscpMark', '0'),
        MapEntry('TrafficClass', '2'),
      ]);
      final targets = onlineDeviceMacs.take(12).toList();
      if (targets.isNotEmpty) {
        final total = (totalLineMbps != null && totalLineMbps > 1)
            ? totalLineMbps
            : 30.0;
        final perDown =
            double.parse((total / targets.length).clamp(1.0, 100.0).toStringAsFixed(1));
        final perUp =
            double.parse((perDown * 0.25).clamp(0.5, 20.0).toStringAsFixed(1));
        for (final m in targets) {
          await setDeviceQos(
            mac: m,
            downloadMbps: perDown,
            uploadMbps: perUp,
            priority: DevicePriority.normal,
          );
        }
      }
    }
  }

  // ─────────────────────────── Parental Controls & URL Filter ───────────────────────────

  ParentalControlsState _parseParentalControls(
    String parentXml,
    String urlFilterXml,
  ) {
    final parentInsts = parseXmlObject(parentXml, 'OBJ_PARENT_CONTROL_ID');
    final urlInsts = parseXmlObject(urlFilterXml, 'OBJ_FWURL_ID');

    final rules = <ParentalRule>[];
    for (final m in parentInsts) {
      final id = (m['_InstID'] ?? '').trim();
      final mac = normalizeMac(m['ChildId'] ?? '');
      if (mac.isEmpty) continue;
      final modeStr = (m['FilterMode'] ?? '').trim().toLowerCase();
      final ParentalFilterMode mode;
      if (modeStr == 'blacklist') {
        mode = ParentalFilterMode.blacklistUrls;
      } else if (modeStr == 'whitelist') {
        mode = ParentalFilterMode.whitelistUrls;
      } else {
        mode = ParentalFilterMode.blockInternet;
      }
      final urls = <String>[];
      for (var i = 0; i < 10; i++) {
        final u = (m['URL$i'] ?? '').trim();
        if (u.isNotEmpty) urls.add(u);
      }
      rules.add(ParentalRule(
        id: id,
        name: (m['Name'] ?? '').trim().isEmpty ? 'Rule' : m['Name']!.trim(),
        mac: mac,
        enabled: (m['Enable'] ?? '1') == '1',
        mode: mode,
        weekMask: _asInt(m['Week'], fallback: 127).clamp(0, 127),
        startHour: _asInt(m['StartHour'], fallback: 0).clamp(0, 23),
        startMin: _asInt(m['StartMin'], fallback: 0).clamp(0, 59),
        endHour: _asInt(m['EndHour'], fallback: 23).clamp(0, 23),
        endMin: _asInt(m['EndMin'], fallback: 59).clamp(0, 59),
        urls: urls,
      ));
    }

    final globalUrls = <GlobalUrlFilterRule>[];
    for (final m in urlInsts) {
      final id = (m['_InstID'] ?? '').trim();
      final url = (m['Url'] ?? m['URL'] ?? '').trim();
      if (url.isEmpty) continue;
      globalUrls.add(GlobalUrlFilterRule(
        id: id,
        name: (m['Name'] ?? '').trim().isEmpty ? url : m['Name']!.trim(),
        url: url,
      ));
    }

    return ParentalControlsState(
      rules: rules,
      globalBlockedUrls: globalUrls,
      supported: true,
    );
  }

  @override
  Future<void> saveParentalRule(ParentalRule rule) async {
    final normMac = normalizeMac(rule.mac);
    final safeName = rule.name.trim().isEmpty
        ? 'Kids_${normMac.replaceAll(':', '').substring(6)}'
        : rule.name.trim();
    final filterModeWire = switch (rule.mode) {
      ParentalFilterMode.blockInternet => 'NotAllowed',
      ParentalFilterMode.blacklistUrls => 'BlackList',
      ParentalFilterMode.whitelistUrls => 'WhiteList',
    };
    final cleanUrls = rule.urls
        .map((u) => u.trim().replaceAll(RegExp(r'^https?://'), '').split('/').first)
        .where((u) => u.isNotEmpty)
        .take(10)
        .toList();

    final fields = <MapEntry<String, String>>[
      const MapEntry('IF_ACTION', 'Apply'),
      MapEntry('_InstID', rule.id.isEmpty ? '-1' : rule.id),
      MapEntry('Enable', rule.enabled ? '1' : '0'),
      MapEntry('Name', safeName),
      MapEntry('ChildId', normMac),
      MapEntry('FilterMode', filterModeWire),
      MapEntry('Week', '${rule.weekMask.clamp(1, 127)}'),
      MapEntry('StartHour', '${rule.startHour.clamp(0, 23)}'),
      MapEntry('StartMin', '${rule.startMin.clamp(0, 59)}'),
      MapEntry('EndHour', '${rule.endHour.clamp(0, 23)}'),
      MapEntry('EndMin', '${rule.endMin.clamp(0, 59)}'),
      MapEntry('URLCnt', '${cleanUrls.length}'),
    ];
    for (var i = 0; i < 10; i++) {
      fields.add(MapEntry('URL$i', i < cleanUrls.length ? cleanUrls[i] : ''));
    }

    await _postMenuData('parentCtrl', 'firewall_parentctrl_lua.lua', fields);
  }

  @override
  Future<void> deleteParentalRule(String ruleId) async {
    if (ruleId.trim().isEmpty) return;
    await _postMenuData('parentCtrl', 'firewall_parentctrl_lua.lua', [
      const MapEntry('IF_ACTION', 'Delete'),
      MapEntry('_InstID', ruleId.trim()),
    ]);
  }

  @override
  Future<void> addGlobalBlockedUrl({
    required String name,
    required String url,
  }) async {
    final cleanUrl = url
        .trim()
        .replaceAll(RegExp(r'^https?://'), '')
        .split('/')
        .first
        .trim();
    if (cleanUrl.isEmpty) {
      throw const RouterException(
        code: RouterErrorCode.invalidInput,
        messageEn: 'Enter a valid domain name (e.g. tiktok.com).',
        messageAr: 'أدخل اسم موقع صحيح (مثل tiktok.com).',
      );
    }
    final cleanName = name.trim().isEmpty ? cleanUrl : name.trim();
    await _postMenuData('urlFilter', 'firewall_urlfilter_m.lua', [
      const MapEntry('IF_ACTION', 'Apply'),
      const MapEntry('_InstID', '-1'),
      MapEntry('Name', cleanName),
      MapEntry('Url', cleanUrl),
    ]);
  }

  @override
  Future<void> deleteGlobalBlockedUrl(String ruleId) async {
    if (ruleId.trim().isEmpty) return;
    await _postMenuData('urlFilter', 'firewall_urlfilter_m.lua', [
      const MapEntry('IF_ACTION', 'Delete'),
      MapEntry('_InstID', ruleId.trim()),
    ]);
  }

  // ─────────────────────────── Helpers ───────────────────────────

  static int _asInt(dynamic v, {int fallback = 0}) {
    if (v is int) return v;
    return int.tryParse(v?.toString().trim() ?? '') ?? fallback;
  }

  static double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString().trim() ?? '') ?? 0;
  }

  static int _parsePowerPct(String raw) {
    final clean = raw.replaceAll('%', '').trim();
    return (int.tryParse(clean) ?? 100).clamp(20, 100);
  }

  static int _extractApNumber(String apId, int fallback) {
    final m = RegExp(r'(?:AP|SSID|WLAN)(\d+)', caseSensitive: false)
        .firstMatch(apId);
    if (m != null) return int.tryParse(m.group(1)!) ?? fallback;
    return fallback;
  }

  static String _normalizeWidthForUi(String wire) {
    final w = wire.toLowerCase().replaceAll('mhz', '').trim();
    if (w == '20') return '20';
    if (w == '40') return '40';
    if (w == '80') return '80';
    return '20_40';
  }

  static String _inferSpeedRateFromRf(_ZteRfRaw? rf) {
    if (rf == null) return 'default';
    final std = rf.standard.toLowerCase();
    if (std.contains('ax') || std.contains('ac') || std.contains('n')) {
      return 'default';
    }
    final ops = rf.opDataRates
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (ops.isNotEmpty && SpeedLimitPreset.allValidRates.contains(ops.last)) {
      return ops.last;
    }
    if (std == 'b') return '11';
    if (std == 'g' || std == 'b,g' || std == 'a') return '54';
    return 'default';
  }

  static ({
    String standard,
    String basicRates,
    String opRates,
    String mode11n,
    String bandwidth,
  }) _mapSpeedToZteRf(_ZteRfRaw existing, String speedRate, String uiWidth) {
    final is5g = existing.band == '5';

    String wireWidth;
    switch (uiWidth) {
      case '20':
        wireWidth = '20MHz';
        break;
      case '40':
        wireWidth = '40MHz';
        break;
      case '80':
        wireWidth = is5g ? '80MHz' : 'Auto';
        break;
      default:
        wireWidth = is5g ? '80MHz' : 'Auto';
    }

    if (speedRate == 'default') {
      final fullStd = is5g
          ? (existing.standard.contains('ax') ? 'a,n,ac,ax' : 'a,n,ac')
          : (existing.standard.contains('ax') ? 'b,g,n,ax' : 'b,g,n');
      return (
        standard: fullStd,
        basicRates: existing.basicDataRates.isEmpty
            ? (is5g ? '6,12,24' : '1,2')
            : existing.basicDataRates,
        opRates: existing.opDataRates,
        mode11n: '1',
        bandwidth: wireWidth,
      );
    }

    const bRates = ['1', '2', '5.5', '11'];
    const gRates = ['6', '9', '12', '18', '24', '36', '48', '54'];

    if (is5g) {
      // 5 GHz supports 802.11a rates (6..54 Mbps)
      final idx = gRates.indexOf(speedRate);
      final allowed = idx >= 0 ? gRates.sublist(0, idx + 1) : const ['6'];
      return (
        standard: 'a',
        basicRates: '6',
        opRates: allowed.join(','),
        mode11n: '0',
        bandwidth: '20MHz',
      );
    }

    if (bRates.contains(speedRate)) {
      final idx = bRates.indexOf(speedRate);
      final allowed = bRates.sublist(0, idx + 1);
      return (
        standard: 'b',
        basicRates: idx == 0 ? '1' : '1,2',
        opRates: allowed.join(','),
        mode11n: '0',
        bandwidth: '20MHz',
      );
    }

    final gIdx = gRates.indexOf(speedRate);
    final allowedG = gIdx >= 0 ? gRates.sublist(0, gIdx + 1) : gRates;
    return (
      standard: 'b,g',
      basicRates: '1,2',
      opRates: [...bRates, ...allowedG].join(','),
      mode11n: '0',
      bandwidth: '20MHz',
    );
  }
}

class _ZteRadioRaw {
  final String id;
  final String band;
  final String bandWire;
  final bool enabled;

  const _ZteRadioRaw({
    required this.id,
    required this.band,
    required this.bandWire,
    required this.enabled,
  });
}

class _ZteOnOffRaw {
  final List<_ZteRadioRaw> radios;
  final String timerEnable;
  final String startHour;
  final String startMin;
  final String endHour;
  final String endMin;

  const _ZteOnOffRaw({
    required this.radios,
    required this.timerEnable,
    required this.startHour,
    required this.startMin,
    required this.endHour,
    required this.endMin,
  });
}

class _ZteRfRaw {
  final String id;
  final String band;
  final String bandWire;
  final String standard;
  final String basicDataRates;
  final String opDataRates;
  final String mode11n;
  final String greenField;
  final bool autoChannel;
  final bool skipDfs;
  final int channel;
  final String sideBand;
  final String bandwidth;
  final String? muMimoEnable;
  final String countryCode;
  final String sgiEnabled;
  final String beaconInterval;
  final int txPowerPct;
  final String preambleType;

  const _ZteRfRaw({
    required this.id,
    required this.band,
    required this.bandWire,
    required this.standard,
    required this.basicDataRates,
    required this.opDataRates,
    required this.mode11n,
    required this.greenField,
    required this.autoChannel,
    required this.skipDfs,
    required this.channel,
    required this.sideBand,
    required this.bandwidth,
    required this.muMimoEnable,
    required this.countryCode,
    required this.sgiEnabled,
    required this.beaconInterval,
    required this.txPowerPct,
    required this.preambleType,
  });
}

class _ZteSsidRaw {
  final String apId;
  final String pskId;
  final String band;
  final int maxClients;
  final bool passEncoded;
  final bool ssidEncoded;
  final Map<String, String> rawAp;
  final Map<String, String> rawPsk;

  const _ZteSsidRaw({
    required this.apId,
    required this.pskId,
    required this.band,
    required this.maxClients,
    required this.passEncoded,
    this.ssidEncoded = false,
    this.rawAp = const {},
    this.rawPsk = const {},
  });
}
