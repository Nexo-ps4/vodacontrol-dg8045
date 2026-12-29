import '../models/router_catalog.dart';
import '../models/router_models.dart';
import 'dg8045_client.dart';
import 'router_client.dart';
import 'tplink_archer_client.dart';
import 'universal_router_client.dart';
import 'zte_h1601p_client.dart';

/// Unified Router Wizard client supporting all 63 routers in [RouterCatalog]:
/// - **ZTE V9+ Lua/XML** (`ZteH1601pClient`)
/// - **Huawei ATP JSON/SCRAM** (`Dg8045Client`)
/// - **TP-Link Archer AX LuCI (`stok`)** (`TpLinkArcherClient`)
/// - **Zyxel / TP-Link Legacy / D-Link / Nokia / FiberHome / Huawei ONT /
///   ZTE Legacy / Tianyi / Greenpacket / Thomson / Technicolor / BeWan**
///   (`UniversalRouterClient`)
class AutoRouterClient implements RouterClient {
  final bool? useNativeTransport;
  RouterClient? _delegate;
  final List<ApiLogEntry> _probeLogs = [];

  AutoRouterClient({this.useNativeTransport});

  @override
  bool get isDemo => _delegate?.isDemo ?? false;

  @override
  String get activeBaseUrl => _delegate?.activeBaseUrl ?? '';

  @override
  List<ApiLogEntry> get logs => [
        ...?_delegate?.logs,
        ..._probeLogs,
      ];

  void _logProbe(String summary, {String path = '/'}) {
    _probeLogs.insert(
      0,
      ApiLogEntry(
        timestamp: DateTime.now(),
        method: 'DETECT',
        path: path,
        statusCode: 200,
        summary: summary,
      ),
    );
  }

  @override
  Future<void> login(RouterCredentials credentials) async {
    _probeLogs.clear();
    _delegate?.dispose();
    _delegate = null;

    final spec = RouterCatalog.byId(credentials.modelId);

    if (spec != null) {
      _logProbe('Selected model: ${spec.fullName} (${spec.family.name})');
      if (spec.family == RouterProtocolFamily.zteLuaV9) {
        final client = ZteH1601pClient(useNativeTransport: useNativeTransport);
        _delegate = client;
        await client.login(credentials);
        return;
      }
      if (spec.family == RouterProtocolFamily.huaweiAtp) {
        final client = Dg8045Client();
        _delegate = client;
        await client.login(credentials);
        return;
      }
      if (spec.family == RouterProtocolFamily.tpLinkArcherLuci) {
        final client = TpLinkArcherClient(
          spec: spec,
          useNativeTransport: useNativeTransport,
        );
        _delegate = client;
        await client.login(credentials);
        return;
      }
      if (spec.family == RouterProtocolFamily.zteLegacyWeb) {
        // Some H168N V3.1 / F660 revisions support ZTE Lua V9+; check quickly
        final probe = await ZteH1601pClient.probeHost(
          credentials.cleanHost,
          useNativeTransport: useNativeTransport,
        );
        if (probe.isZte) {
          final zte = ZteH1601pClient(
            useNativeTransport: useNativeTransport,
            preferredBaseUrl: probe.baseUrl,
          );
          _delegate = zte;
          await zte.login(credentials);
          return;
        }
      }
      final uni = UniversalRouterClient(
        spec: spec,
        useNativeTransport: useNativeTransport,
      );
      _delegate = uni;
      await uni.login(credentials);
      return;
    }

    RouterModel target = credentials.routerModel;
    String? detectedBaseUrl;
    if (target == RouterModel.auto) {
      // Probe ZTE Lua/XML and TP-Link Archer LuCI concurrently in Auto mode
      final results = await Future.wait([
        ZteH1601pClient.probeHost(
          credentials.cleanHost,
          useNativeTransport: useNativeTransport,
        ),
        TpLinkArcherClient.probeHost(
          credentials.cleanHost,
          useNativeTransport: useNativeTransport,
        ),
      ]);
      final zteProbe = results[0] as ({bool isZte, String? baseUrl});
      final tpProbe = results[1] as ({bool isTpLinkLuci, String? baseUrl});

      if (tpProbe.isTpLinkLuci) {
        _logProbe(
          'Auto-detected TP-Link Archer LuCI gateway (${tpProbe.baseUrl ?? credentials.cleanHost})',
          path: tpProbe.baseUrl ?? credentials.cleanHost,
        );
        final tpSpec = RouterCatalog.byId('tplink_archer_ax72')!;
        final client = TpLinkArcherClient(
          spec: tpSpec,
          useNativeTransport: useNativeTransport,
          preferredBaseUrl: tpProbe.baseUrl,
        );
        _delegate = client;
        await client.login(credentials);
        return;
      }

      detectedBaseUrl = zteProbe.baseUrl;
      if (zteProbe.isZte) {
        target = RouterModel.zteH1601p;
        _logProbe(
          'Auto-detected ZTE Lua/XML gateway (${zteProbe.baseUrl ?? credentials.cleanHost})',
          path: zteProbe.baseUrl ?? credentials.cleanHost,
        );
      } else {
        target = RouterModel.huaweiDg8045;
        _logProbe(
          'Auto-detected Huawei ATP gateway (${zteProbe.baseUrl ?? credentials.cleanHost})',
          path: zteProbe.baseUrl ?? credentials.cleanHost,
        );
      }
    } else {
      _logProbe('Manual router model selected: ${target.name}');
    }

    final client = target == RouterModel.zteH1601p
        ? ZteH1601pClient(
            useNativeTransport: useNativeTransport,
            preferredBaseUrl: detectedBaseUrl,
          )
        : Dg8045Client();

    _delegate = client;
    await client.login(credentials);
  }

  RouterClient get _active {
    final d = _delegate;
    if (d == null) {
      throw const RouterException(
        code: RouterErrorCode.expired,
        messageEn: 'Not connected to any router.',
        messageAr: 'غير متصل بأي راوتر حالياً.',
      );
    }
    return d;
  }

  @override
  Future<void> logout() => _delegate?.logout() ?? Future.value();

  @override
  Future<RouterSnapshot> fetchAll() => _active.fetchAll();

  @override
  Future<void> setDeviceBlocked(
    String mac,
    bool blocked, {
    String allowedFrom = '04:00',
    String allowedTo = '04:01',
  }) =>
      _active.setDeviceBlocked(
        mac,
        blocked,
        allowedFrom: allowedFrom,
        allowedTo: allowedTo,
      );

  @override
  Future<void> setDeviceBandPreference(
    String mac,
    DeviceBandPreference preference, {
    String? hostname,
  }) =>
      _active.setDeviceBandPreference(
        mac,
        preference,
        hostname: hostname,
      );

  @override
  Future<void> updateWifiSsid({
    required String id,
    required String ssid,
    required bool hidden,
    required String security,
    required bool isolate,
    String? newPassword,
    bool? ssidEnabled,
  }) =>
      _active.updateWifiSsid(
        id: id,
        ssid: ssid,
        hidden: hidden,
        security: security,
        isolate: isolate,
        newPassword: newPassword,
        ssidEnabled: ssidEnabled,
      );

  @override
  Future<void> updateWifiRadioAndSpeed({
    required String id,
    required String speedRate,
    required int channel,
    required String width,
    required int powerPct,
  }) =>
      _active.updateWifiRadioAndSpeed(
        id: id,
        speedRate: speedRate,
        channel: channel,
        width: width,
        powerPct: powerPct,
      );

  @override
  Future<void> setWifiRadioEnabled(bool enabled) =>
      _active.setWifiRadioEnabled(enabled);

  @override
  Future<void> setWifiBands({
    required bool enable24,
    required bool enable5,
  }) =>
      _active.setWifiBands(enable24: enable24, enable5: enable5);

  @override
  Future<void> updateDns({
    required String primaryDns,
    required String secondaryDns,
    required bool useIspDefault,
  }) =>
      _active.updateDns(
        primaryDns: primaryDns,
        secondaryDns: secondaryDns,
        useIspDefault: useIspDefault,
      );

  @override
  Future<void> setQosEnabled(bool enabled) => _active.setQosEnabled(enabled);

  @override
  Future<void> setGlobalSpeedCap(double? maxMbps) =>
      _active.setGlobalSpeedCap(maxMbps);

  @override
  Future<void> applyQosPresetMode(
    QosPresetMode mode, {
    String? priorityMac,
    double? totalLineMbps,
    List<String> onlineDeviceMacs = const [],
  }) =>
      _active.applyQosPresetMode(
        mode,
        priorityMac: priorityMac,
        totalLineMbps: totalLineMbps,
        onlineDeviceMacs: onlineDeviceMacs,
      );

  @override
  Future<void> setDeviceQos({
    required String mac,
    double? downloadMbps,
    double? uploadMbps,
    required DevicePriority priority,
    String? hostname,
  }) =>
      _active.setDeviceQos(
        mac: mac,
        downloadMbps: downloadMbps,
        uploadMbps: uploadMbps,
        priority: priority,
        hostname: hostname,
      );

  @override
  Future<void> saveParentalRule(ParentalRule rule) =>
      _active.saveParentalRule(rule);

  @override
  Future<void> deleteParentalRule(String ruleId) =>
      _active.deleteParentalRule(ruleId);

  @override
  Future<void> addGlobalBlockedUrl({
    required String name,
    required String url,
  }) =>
      _active.addGlobalBlockedUrl(name: name, url: url);

  @override
  Future<void> deleteGlobalBlockedUrl(String ruleId) =>
      _active.deleteGlobalBlockedUrl(ruleId);

  @override
  Future<void> reconnectPppoe() => _active.reconnectPppoe();

  @override
  Future<void> changeAdminPassword(String oldPassword, String newPassword) =>
      _active.changeAdminPassword(oldPassword, newPassword);

  @override
  Future<void> reboot() => _active.reboot();

  @override
  void clearLogs() {
    _probeLogs.clear();
    _delegate?.clearLogs();
  }

  @override
  void dispose() {
    _delegate?.dispose();
    _delegate = null;
  }
}
