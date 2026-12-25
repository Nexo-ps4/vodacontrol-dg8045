import '../models/router_models.dart';

/// Unified router controller contract implemented by both the real
/// Huawei DG8045 HTTP/HTTPS driver and the interactive Demo Mode simulator.
abstract class RouterClient {
  bool get isDemo;
  String get activeBaseUrl;
  List<ApiLogEntry> get logs;

  Future<void> login(RouterCredentials credentials);
  Future<void> logout();

  Future<RouterSnapshot> fetchAll();

  Future<void> setDeviceBlocked(
    String mac,
    bool blocked, {
    String allowedFrom = '04:00',
    String allowedTo = '04:01',
  });

  Future<void> setDeviceBandPreference(
    String mac,
    DeviceBandPreference preference, {
    String? hostname,
  });

  Future<void> updateWifiSsid({
    required String id,
    required String ssid,
    required bool hidden,
    required String security,
    required bool isolate,
    String? newPassword,
    bool? ssidEnabled,
  });

  Future<void> updateWifiRadioAndSpeed({
    required String id,
    required String speedRate, // 'default' or '1'..'54'
    required int channel,
    required String width,
    required int powerPct,
  });

  Future<void> setWifiRadioEnabled(bool enabled);

  Future<void> setWifiBands({
    required bool enable24,
    required bool enable5,
  });

  Future<void> updateDns({
    required String primaryDns,
    required String secondaryDns,
    required bool useIspDefault,
  });

  Future<void> reconnectPppoe();
  Future<void> changeAdminPassword(String oldPassword, String newPassword);
  Future<void> reboot();

  void clearLogs();
  void dispose();
}
