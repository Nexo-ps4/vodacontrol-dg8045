import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/router_models.dart';
import '../services/auto_router_client.dart';
import '../services/demo_router_client.dart';
import '../services/router_client.dart';
import 'l10n.dart';

/// Central application state controller managing router connection,
/// snapshot updates, language (AR/EN), theme (Vivid Dark/Light), and saved preferences.
class AppController extends ChangeNotifier {
  static const _kLang = 'pref_lang_ar';
  static const _kDark = 'pref_dark_mode';
  static const _kHost = 'pref_router_host';
  static const _kUser = 'pref_router_user';
  static const _kPass = 'pref_router_pass';
  static const _kRemember = 'pref_remember_creds';
  static const _kModel = 'pref_router_model';

  bool _isArabic = true;
  bool _isDarkMode = true;
  bool _rememberCreds = true;

  String _savedHost = '192.168.1.1';
  String _savedUser = 'vodafone';
  String _savedPass = '';
  RouterModel _savedRouterModel = RouterModel.auto;

  RouterClient? _client;
  RouterSnapshot? _snapshot;
  bool _isBusy = false;
  String? _lastError;
  List<ApiLogEntry> _lastAttemptLogs = const [];

  bool get isArabic => _isArabic;
  bool get isDarkMode => _isDarkMode;
  bool get rememberCreds => _rememberCreds;
  String get savedHost => _savedHost;
  String get savedUser => _savedUser;
  String get savedPass => _savedPass;
  RouterModel get savedRouterModel => _savedRouterModel;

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
      _client != null ? _client!.logs : _lastAttemptLogs;

  Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isArabic = prefs.getBool(_kLang) ?? true;
      _isDarkMode = prefs.getBool(_kDark) ?? true;
      _rememberCreds = prefs.getBool(_kRemember) ?? true;
      _savedHost = prefs.getString(_kHost) ?? '192.168.1.1';
      _savedUser = prefs.getString(_kUser) ?? 'vodafone';
      _savedPass = _rememberCreds ? (prefs.getString(_kPass) ?? '') : '';
      final modelName = prefs.getString(_kModel) ?? 'auto';
      _savedRouterModel = RouterModel.values.firstWhere(
        (m) => m.name == modelName,
        orElse: () => RouterModel.auto,
      );
      notifyListeners();
    } catch (_) {}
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

  Future<String?> _connectWithClient(
    RouterClient client,
    RouterCredentials creds, {
    required bool persist,
  }) async {
    _isBusy = true;
    _lastError = null;
    _lastAttemptLogs = const [];
    notifyListeners();

    try {
      await client.login(creds);
      final snap = await client.fetchAll();
      _client?.dispose();
      _client = client;
      _snapshot = snap;
      _lastAttemptLogs = const [];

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
      _lastAttemptLogs = List.of(client.logs);
      client.dispose();
      _lastError = e.localized(_isArabic);
      return _lastError;
    } catch (e) {
      _lastAttemptLogs = List.of(client.logs);
      client.dispose();
      _lastError = e.toString();
      return _lastError;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<String?> refresh() async {
    final c = _client;
    if (c == null) return null;
    _isBusy = true;
    notifyListeners();
    try {
      _snapshot = await c.fetchAll();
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
        _snapshot = await c.fetchAll();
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
    final c = _client;
    _client = null;
    _snapshot = null;
    _lastError = null;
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
}
