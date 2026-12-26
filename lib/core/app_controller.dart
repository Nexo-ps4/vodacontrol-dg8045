import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/router_catalog.dart';
import '../models/router_models.dart';
import '../services/auto_router_client.dart';
import '../services/demo_router_client.dart';
import '../services/router_client.dart';
import 'l10n.dart';
import 'theme.dart';

/// Central application state controller managing router connection,
/// snapshot updates, language (AR/EN), theme (Material You Dynamic Dark/Light),
/// persisted Known Devices registry + first-seen timestamps, live traffic deltas,
/// and the New Device Intruder Alarm.
class AppController extends ChangeNotifier {
  static const MethodChannel _nativeChannel =
      MethodChannel('com.vodacontrol.dg8045/http');

  static const _kLang = 'pref_lang_ar';
  static const _kDark = 'pref_dark_mode';
  static const _kThemeSeed = 'pref_material_you_seed_v1';
  static const _kHost = 'pref_router_host';
  static const _kUser = 'pref_router_user';
  static const _kPass = 'pref_router_pass';
  static const _kRemember = 'pref_remember_creds';
  static const _kModel = 'pref_router_model';
  static const _kModelId = 'pref_router_model_id_v1';
  static const _kKnownDevices = 'pref_known_devices_v1';
  static const _kAlarmEnabled = 'pref_new_device_alarm_v1';

  bool _isArabic = true;
  bool _isDarkMode = true;
  String _themeSeedId = VividPalette.seedDynamicId;
  Color? _systemWallpaperSeed;
  bool _rememberCreds = true;
  bool _alarmEnabled = true;

  String _savedHost = '192.168.1.1';
  String _savedUser = 'vodafone';
  String _savedPass = '';
  RouterModel _savedRouterModel = RouterModel.auto;
  String _savedModelId = RouterCatalog.autoId;

  RouterClient? _client;
  RouterSnapshot? _snapshot;
  bool _isBusy = false;
  bool _prefsLoaded = false;
  bool get prefsLoaded => _prefsLoaded;
  String? _lastError;
  List<ApiLogEntry> _lastAttemptLogs = const [];

  // Known devices persistence (MAC -> KnownDeviceRecord)
  final Map<String, KnownDeviceRecord> _knownDevices = {};
  final Map<String, KnownDeviceRecord> _demoKnownDevices = {};
  final Map<String, ({int bytes, DateTime at})> _prevByteSamples = {};
  List<ConnectedDevice> _pendingAlarmDevices = [];

  // Optional 6-second live bandwidth monitor timer
  Timer? _liveTimer;
  bool _liveMonitorEnabled = false;
  bool _silentRefreshing = false;

  bool get isArabic => _isArabic;
  bool get isDarkMode => _isDarkMode;
  String get themeSeedId => _themeSeedId;
  Color? get systemWallpaperSeed => _systemWallpaperSeed;
  Color get activeSeedColor => VividPalette.seedColorForId(
        _themeSeedId,
        systemWallpaperSeed: _systemWallpaperSeed,
      );
  bool get rememberCreds => _rememberCreds;
  bool get alarmEnabled => _alarmEnabled;
  bool get liveMonitorEnabled => _liveMonitorEnabled;
  String get savedHost => _savedHost;
  String get savedUser => _savedUser;
  String get savedPass => _savedPass;
  RouterModel get savedRouterModel => _savedRouterModel;
  String get savedModelId => _savedModelId;
  RouterModelSpec? get selectedModelSpec => RouterCatalog.byId(_savedModelId);

  Locale get locale =>
      _isArabic ? const Locale('ar', 'EG') : const Locale('en', 'US');
  ThemeMode get themeMode => _isDarkMode ? ThemeMode.dark : ThemeMode.light;
  AppStrings get strings => AppStrings(_isArabic);

  bool get isConnected => _client != null && _snapshot != null;
  bool get isDemo => _client?.isDemo ?? false;
  bool get isBusy => _isBusy;
  String? get lastError => _lastError;
  RouterSnapshot? get snapshot => _snapshot;
  String get activeBaseUrl => _client?.activeBaseUrl ?? '';
  List<ApiLogEntry> get apiLogs =>
      (_lastAttemptLogs.isNotEmpty && _lastError != null)
          ? _lastAttemptLogs
          : (_client != null ? _client!.logs : _lastAttemptLogs);

  List<ConnectedDevice> get unacknowledgedNewDevices =>
      _snapshot?.devices.where((d) => d.isNewDevice).toList() ?? const [];

  bool get hasNewDeviceAlert => unacknowledgedNewDevices.isNotEmpty;

  /// Newly detected devices waiting to trigger the popup intruder alarm dialog.
  List<ConnectedDevice> get pendingAlarmDevices =>
      List.unmodifiable(_pendingAlarmDevices);

  void clearPendingAlarm() {
    if (_pendingAlarmDevices.isEmpty) return;
    _pendingAlarmDevices = [];
    notifyListeners();
  }

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isArabic = prefs.getBool(_kLang) ?? true;
      _isDarkMode = prefs.getBool(_kDark) ?? true;
      _themeSeedId = prefs.getString(_kThemeSeed) ?? VividPalette.seedDynamicId;
      _rememberCreds = prefs.getBool(_kRemember) ?? true;
      _alarmEnabled = prefs.getBool(_kAlarmEnabled) ?? true;
      _savedHost = prefs.getString(_kHost) ?? '192.168.1.1';
      _savedUser = prefs.getString(_kUser) ?? 'vodafone';
      _savedPass = _rememberCreds ? (prefs.getString(_kPass) ?? '') : '';
      final modelName = prefs.getString(_kModel) ?? 'auto';
      _savedRouterModel = RouterModel.values.firstWhere(
        (m) => m.name == modelName,
        orElse: () => RouterModel.auto,
      );
      _savedModelId = prefs.getString(_kModelId) ?? RouterCatalog.autoId;
      _loadKnownDevicesFromPrefs(prefs);
      await _loadSystemMaterialYouColor();
      _prefsLoaded = true;
      notifyListeners();
    } catch (_) {
      _prefsLoaded = true;
      notifyListeners();
    }
  }

  Future<void> _loadSystemMaterialYouColor() async {
    try {
      final res = await _nativeChannel
          .invokeMethod<Map<Object?, Object?>>('getMaterialYouPalette');
      if (res != null && res['supported'] == true && res['accent1'] is int) {
        _systemWallpaperSeed = Color(res['accent1'] as int);
      }
    } catch (_) {}
  }

  Future<void> setThemeSeedId(String id) async {
    if (_themeSeedId == id) return;
    _themeSeedId = id;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kThemeSeed, id);
    } catch (_) {}
  }

  void _loadKnownDevicesFromPrefs(SharedPreferences prefs) {
    final raw = prefs.getString(_kKnownDevices);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        _knownDevices.clear();
        for (final item in decoded) {
          if (item is Map) {
            final rec =
                KnownDeviceRecord.fromJson(Map<String, dynamic>.from(item));
            if (rec.mac.isNotEmpty) {
              _knownDevices[rec.mac] = rec;
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _saveKnownDevicesToPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded =
          jsonEncode(_knownDevices.values.map((e) => e.toJson()).toList());
      await prefs.setString(_kKnownDevices, encoded);
    } catch (_) {}
  }

  Future<void> setAlarmEnabled(bool value) async {
    if (_alarmEnabled == value) return;
    _alarmEnabled = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kAlarmEnabled, value);
    } catch (_) {}
  }

  Future<void> playAlarmSound() async {
    try {
      await HapticFeedback.heavyImpact();
    } catch (_) {}
    try {
      await _nativeChannel.invokeMethod('playAlarm');
    } catch (_) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }

  void toggleLiveMonitor() {
    if (_liveMonitorEnabled) {
      _stopLiveMonitor();
    } else {
      _liveMonitorEnabled = true;
      _liveTimer?.cancel();
      _liveTimer = Timer.periodic(
        const Duration(seconds: 6),
        (_) => _silentRefreshTick(),
      );
    }
    notifyListeners();
  }

  void _stopLiveMonitor() {
    _liveTimer?.cancel();
    _liveTimer = null;
    _liveMonitorEnabled = false;
  }

  Future<void> _silentRefreshTick() async {
    final c = _client;
    if (c == null || _isBusy || _silentRefreshing) return;
    _silentRefreshing = true;
    try {
      final raw = await c.fetchAll();
      _snapshot = await _enrichSnapshot(raw, isDemoMode: c.isDemo);
      notifyListeners();
    } catch (_) {
      // ignore transient tick errors
    } finally {
      _silentRefreshing = false;
    }
  }

  /// Enriches a fresh [RouterSnapshot] with:
  /// 1. Live bandwidth throughput (`liveKbps`) computed from byte deltas.
  /// 2. Persisted `firstSeen` timestamps ("تاريخ الإضافة").
  /// 3. New/Unknown device intruder detection + alarm firing.
  Future<RouterSnapshot> _enrichSnapshot(
    RouterSnapshot raw, {
    required bool isDemoMode,
  }) async {
    final now = DateTime.now();
    final store = isDemoMode ? _demoKnownDevices : _knownDevices;

    if (!isDemoMode && store.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        _loadKnownDevicesFromPrefs(prefs);
      } catch (_) {}
    }

    final isFirstBaseline = store.isEmpty;
    final newlyDetected = <ConnectedDevice>[];
    var storeChanged = false;

    final enrichedDevices = raw.devices.map((d) {
      final mac = d.mac.toUpperCase();

      // 1. Live speed calculation (KB/s)
      double? liveKbps = d.liveKbps;
      if (d.hasTrafficStats) {
        final total = d.totalBytes;
        final prev = _prevByteSamples[mac];
        if (prev != null) {
          final secs = now.difference(prev.at).inMilliseconds / 1000.0;
          if (secs >= 1.0 && total >= prev.bytes) {
            liveKbps = (total - prev.bytes) / 1024.0 / secs;
          }
        }
        _prevByteSamples[mac] = (bytes: total, at: now);
      }

      // 2. First-seen date/time & intruder alarm check
      KnownDeviceRecord? rec = store[mac];
      if (rec == null) {
        if (isFirstBaseline) {
          // Baseline existing devices silently (in Demo mode, stagger past timestamps for realistic preview)
          final baseTime = isDemoMode
              ? now.subtract(Duration(hours: 6 + (store.length * 11)))
              : now;
          rec = KnownDeviceRecord(
            mac: mac,
            lastName: d.displayName,
            firstSeen: baseTime,
            acknowledged: true,
          );
          store[mac] = rec;
          storeChanged = true;
        } else {
          // Brand-new device discovered on the network!
          rec = KnownDeviceRecord(
            mac: mac,
            lastName: d.displayName,
            firstSeen: now,
            acknowledged: false,
          );
          store[mac] = rec;
          storeChanged = true;
          final enrichedNew = d.copyWith(
            liveKbps: liveKbps,
            firstSeen: rec.firstSeen,
            isNewDevice: true,
          );
          newlyDetected.add(enrichedNew);
          return enrichedNew;
        }
      } else if (d.displayName != rec.lastName && d.displayName != mac) {
        rec = rec.copyWith(lastName: d.displayName);
        store[mac] = rec;
        storeChanged = true;
      }

      return d.copyWith(
        liveKbps: liveKbps,
        firstSeen: rec.firstSeen,
        isNewDevice: !rec.acknowledged,
      );
    }).toList();

    if (storeChanged && !isDemoMode) {
      await _saveKnownDevicesToPrefs();
    }

    if (newlyDetected.isNotEmpty) {
      _pendingAlarmDevices = newlyDetected;
      if (_alarmEnabled) {
        unawaited(playAlarmSound());
      }
    }

    return raw.copyWith(devices: enrichedDevices);
  }

  /// Marks a newly detected device as trusted/known and silences its NEW badge.
  Future<void> acknowledgeDevice(String mac) async {
    final norm = mac.toUpperCase();
    final store = isDemo ? _demoKnownDevices : _knownDevices;
    final rec = store[norm];
    if (rec != null && !rec.acknowledged) {
      store[norm] = rec.copyWith(acknowledged: true);
      if (!isDemo) await _saveKnownDevicesToPrefs();
    }
    _pendingAlarmDevices =
        _pendingAlarmDevices.where((d) => d.mac.toUpperCase() != norm).toList();
    if (_snapshot != null) {
      _snapshot = _snapshot!.copyWith(
        devices: _snapshot!.devices
            .map((d) => d.mac.toUpperCase() == norm
                ? d.copyWith(isNewDevice: false)
                : d)
            .toList(),
      );
    }
    notifyListeners();
  }

  /// Marks all newly detected devices as trusted/known.
  Future<void> acknowledgeAllNewDevices() async {
    final store = isDemo ? _demoKnownDevices : _knownDevices;
    var changed = false;
    for (final key in store.keys.toList()) {
      final rec = store[key]!;
      if (!rec.acknowledged) {
        store[key] = rec.copyWith(acknowledged: true);
        changed = true;
      }
    }
    if (changed && !isDemo) await _saveKnownDevicesToPrefs();
    _pendingAlarmDevices = [];
    if (_snapshot != null) {
      _snapshot = _snapshot!.copyWith(
        devices: _snapshot!.devices
            .map((d) => d.copyWith(isNewDevice: false))
            .toList(),
      );
    }
    notifyListeners();
  }

  /// Clears stored known devices so the current network snapshot becomes the new baseline.
  Future<void> resetKnownDevices() async {
    final store = isDemo ? _demoKnownDevices : _knownDevices;
    store.clear();
    _pendingAlarmDevices = [];
    if (_snapshot != null) {
      final now = DateTime.now();
      for (final d in _snapshot!.devices) {
        store[d.mac.toUpperCase()] = KnownDeviceRecord(
          mac: d.mac.toUpperCase(),
          lastName: d.displayName,
          firstSeen: now,
          acknowledged: true,
        );
      }
      _snapshot = _snapshot!.copyWith(
        devices: _snapshot!.devices
            .map((d) => d.copyWith(firstSeen: now, isNewDevice: false))
            .toList(),
      );
    }
    if (!isDemo) await _saveKnownDevicesToPrefs();
    notifyListeners();
  }

  Future<void> setRouterModel(RouterModel model) async {
    if (_savedRouterModel == model) return;
    _savedRouterModel = model;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kModel, model.name);
    } catch (_) {}
  }

  Future<void> setSelectedModelId(String modelId) async {
    _savedModelId = modelId;
    final spec = RouterCatalog.byId(modelId);
    if (spec == null) {
      _savedRouterModel = RouterModel.auto;
    } else if (spec.family == RouterProtocolFamily.zteLuaV9) {
      _savedRouterModel = RouterModel.zteH1601p;
    } else if (spec.family == RouterProtocolFamily.huaweiAtp) {
      _savedRouterModel = RouterModel.huaweiDg8045;
    } else {
      _savedRouterModel = RouterModel.auto;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kModelId, modelId);
      await prefs.setString(_kModel, _savedRouterModel.name);
    } catch (_) {}
  }

  Future<void> openRouterWebPanel() async {
    final raw = activeBaseUrl.isNotEmpty && !isDemo
        ? activeBaseUrl
        : (_savedHost.startsWith('http') ? _savedHost : 'http://$_savedHost');
    final title = _snapshot?.info.model ?? selectedModelSpec?.fullName ?? 'Router Wizard';
    try {
      await _nativeChannel.invokeMethod('openRouterWebPanel', {
        'url': raw,
        'title': title,
      });
    } catch (_) {}
  }

  Future<bool> openExternalUrl(String url) async {
    try {
      final ok = await _nativeChannel.invokeMethod<bool>('openExternalUrl', {
        'url': url,
      });
      return ok == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> toggleLanguage() async {
    _isArabic = !_isArabic;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kLang, _isArabic);
    } catch (_) {}
  }

  Future<void> setLanguage(bool arabic) async {
    if (_isArabic == arabic) return;
    _isArabic = arabic;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kLang, _isArabic);
    } catch (_) {}
  }

  Future<void> toggleTheme() async {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kDark, _isDarkMode);
    } catch (_) {}
  }

  Future<void> setRememberCreds(bool value) async {
    _rememberCreds = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_kRemember, value);
      if (!value) await prefs.remove(_kPass);
    } catch (_) {}
  }

  Future<String?> connectReal(RouterCredentials creds) async {
    return _connectWithClient(AutoRouterClient(), creds, persist: true);
  }

  Future<String?> connectDemo() async {
    return _connectWithClient(
      DemoRouterClient(),
      const RouterCredentials(
        host: '192.168.1.1',
        username: 'vodafone',
        password: 'demo-password',
      ),
      persist: false,
    );
  }

  int _connectGeneration = 0;
  RouterClient? _pendingConnectClient;

  void cancelConnect() {
    if (!_isBusy) return;
    _connectGeneration++;
    final pending = _pendingConnectClient;
    _pendingConnectClient = null;
    if (pending != null) {
      _lastAttemptLogs = List.of(pending.logs);
      pending.dispose();
    }
    _isBusy = false;
    _lastError = strings.t(
      'تم إلغاء محاولة الاتصال بالراوتر.',
      'Router connection attempt was cancelled.',
    );
    notifyListeners();
  }

  Future<String?> _connectWithClient(
    RouterClient client,
    RouterCredentials creds, {
    required bool persist,
  }) async {
    final gen = ++_connectGeneration;
    _pendingConnectClient = client;
    _isBusy = true;
    _lastError = null;
    _lastAttemptLogs = const [];
    _prevByteSamples.clear();
    if (client.isDemo) _demoKnownDevices.clear();
    notifyListeners();

    try {
      await () async {
        await client.login(creds);
        final rawSnap = await client.fetchAll();
        if (gen != _connectGeneration) return;
        final snap = await _enrichSnapshot(rawSnap, isDemoMode: client.isDemo);
        if (gen != _connectGeneration) return;
        _client?.dispose();
        _client = client;
        _pendingConnectClient = null;
        _snapshot = snap;
        _lastAttemptLogs = const [];
      }().timeout(
        const Duration(seconds: 45),
        onTimeout: () {
          throw RouterException(
            code: RouterErrorCode.unreachable,
            messageEn:
                'Connection timed out after 45s (${creds.cleanHost}). Tap Diagnostics below to inspect router responses or open the router web panel.',
            messageAr:
                'انتهت مهلة الاتصال بالراوتر بعد 45 ثانية (${creds.cleanHost}). تأكد من اختيار موديل الراوتر الصحيح أو اضغط «تفاصيل التشخيص» بالأسفل.',
          );
        },
      );

      if (gen != _connectGeneration) {
        client.dispose();
        return null;
      }

      if (persist) {
        _savedHost = creds.cleanHost;
        _savedUser = creds.username;
        _savedPass = _rememberCreds ? creds.password : '';
        _savedRouterModel = creds.routerModel;
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_kHost, _savedHost);
          await prefs.setString(_kUser, _savedUser);
          await prefs.setString(_kModel, _savedRouterModel.name);
          if (_rememberCreds) {
            await prefs.setString(_kPass, _savedPass);
          } else {
            await prefs.remove(_kPass);
          }
        } catch (_) {}
      }
      return null;
    } on RouterException catch (e) {
      if (gen != _connectGeneration) return null;
      _connectGeneration++;
      _pendingConnectClient = null;
      _lastAttemptLogs = List.of(client.logs);
      client.dispose();
      _lastError = e.localized(_isArabic);
      _isBusy = false;
      notifyListeners();
      return _lastError;
    } catch (e) {
      if (gen != _connectGeneration) return null;
      _connectGeneration++;
      _pendingConnectClient = null;
      _lastAttemptLogs = List.of(client.logs);
      client.dispose();
      _lastError = e.toString();
      _isBusy = false;
      notifyListeners();
      return _lastError;
    } finally {
      if (gen == _connectGeneration) {
        _pendingConnectClient = null;
        _isBusy = false;
        notifyListeners();
      }
    }
  }

  Future<String?> refresh() async {
    final c = _client;
    if (c == null) return null;
    _isBusy = true;
    notifyListeners();
    try {
      final raw = await c.fetchAll().timeout(const Duration(seconds: 28));
      _snapshot = await _enrichSnapshot(raw, isDemoMode: c.isDemo);
      _lastError = null;
      return null;
    } on RouterException catch (e) {
      _lastError = e.localized(_isArabic);
      return _lastError;
    } catch (e) {
      _lastError = e.toString();
      return _lastError;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<String?> runAction(Future<void> Function(RouterClient c) action,
      {bool refreshAfter = true}) async {
    final c = _client;
    if (c == null) return strings.t('غير متصل بالراوتر', 'Not connected');
    _isBusy = true;
    notifyListeners();
    try {
      await action(c);
      if (refreshAfter && _client != null) {
        final raw = await c.fetchAll().timeout(const Duration(seconds: 28));
        _snapshot = await _enrichSnapshot(raw, isDemoMode: c.isDemo);
      }
      _lastError = null;
      return null;
    } on RouterException catch (e) {
      _lastError = e.localized(_isArabic);
      return _lastError;
    } catch (e) {
      _lastError = e.toString();
      return _lastError;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _stopLiveMonitor();
    final c = _client;
    _client = null;
    _snapshot = null;
    _lastError = null;
    _pendingAlarmDevices = [];
    _prevByteSamples.clear();
    notifyListeners();
    if (c != null) {
      try {
        await c.logout();
      } catch (_) {}
      c.dispose();
    }
  }

  void clearLogs() {
    _client?.clearLogs();
    notifyListeners();
  }

  String buildDiagnosticsReport() {
    final buf = StringBuffer();
    buf.writeln('Router Wizard Diagnostics (${DateTime.now().toIso8601String()})');
    final activeHost = _client?.activeBaseUrl ?? '';
    buf.writeln('Host: ${activeHost.isNotEmpty ? activeHost : _savedHost}');
    buf.writeln('Model: ${_snapshot?.info.model ?? selectedModelSpec?.fullName ?? _savedRouterModel.name}');
    if (_snapshot != null) {
      buf.writeln(
        'Summary: fw=${_snapshot!.info.softwareVersion} '
        'wifi=${_snapshot!.wifiNetworks.length} '
        'devices=${_snapshot!.devices.length} '
        'dns=${_snapshot!.dns.primaryDns}',
      );
    }
    if (_lastError != null) buf.writeln('LastError: $_lastError');
    final entries = apiLogs;
    final highlights = entries
        .where((l) =>
            l.method == 'DISCOVER' ||
            l.method == 'DETECT' ||
            l.method == 'WEBVIEW')
        .toList();
    if (highlights.isNotEmpty) {
      buf.writeln('--- Discovery & Auth Summary (${highlights.length}) ---');
      for (final l in highlights.take(15)) {
        buf.writeln('${l.method} ${l.path} [${l.statusCode ?? "ERR"}] ${l.summary}');
      }
    }
    buf.writeln('--- Recent API Logs (${entries.length}) ---');
    for (final l in entries.take(60)) {
      buf.writeln('${l.method} ${l.path} [${l.statusCode ?? "ERR"}] ${l.summary}');
    }
    return buf.toString();
  }

  @override
  void dispose() {
    _stopLiveMonitor();
    _client?.dispose();
    super.dispose();
  }
}
