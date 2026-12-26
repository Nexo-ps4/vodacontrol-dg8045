import '../models/router_models.dart';
import 'router_client.dart';

/// Interactive Demo Mode simulator matching a real Vodafone Egypt Huawei DG8045.
/// Allows testing every screen, speed limit, device block, Wi-Fi edit, and DNS preset offline.
class DemoRouterClient implements RouterClient {
  final List<ApiLogEntry> _logs = [];

  RouterInfo _info = const RouterInfo(
    model: 'DG8045',
    serialNumber: '21530344528SJA004912',
    softwareVersion: 'V100R019C205B023',
    hardwareVersion: 'VER.B',
    uptimeSeconds: 184260,
    memoryPercent: 48,
    cpuTempC: 51.5,
  );

  final DslStats _dsl = const DslStats(
    isUp: true,
    status: 'Up',
    modulation: 'VDSL2 Profile 17a',
    downCurrKbps: 35840,
    upCurrKbps: 4096,
    downMaxKbps: 74200,
    upMaxKbps: 18500,
    downSnrDb: 14.8,
    upSnrDb: 19.2,
    downAttenuationDb: 11.4,
    upAttenuationDb: 7.2,
  );

  WanInfo _wan = const WanInfo(
    id: 'InternetGatewayDevice.WANDevice.1.WANConnectionDevice.1.WANPPPConnection.1.',
    connected: true,
    connectionType: 'IP_Routed_PPP',
    ipv4Address: '197.45.118.204',
    gateway: '197.45.96.1',
    dnsServers: ['62.240.110.197', '62.240.110.198'],
    username: '0223456789@vodafone.com.eg',
  );

  final List<ConnectedDevice> _devices = [
    const ConnectedDevice(
      mac: 'A4:5E:60:C1:88:12',
      ip: '192.168.1.4',
      hostname: 'Galaxy-S24-Ultra',
      online: true,
      blocked: false,
      band: '5',
      rssiDbm: -48,
      downloadBytes: 1524000000,
      uploadBytes: 214000000,
      liveKbps: 640,
    ),
    const ConnectedDevice(
      mac: '3C:22:FB:90:44:A1',
      ip: '192.168.1.7',
      hostname: 'iPhone-15-Pro',
      online: true,
      blocked: false,
      band: '5',
      rssiDbm: -59,
      downloadBytes: 860000000,
      uploadBytes: 120000000,
      liveKbps: 185,
    ),
    const ConnectedDevice(
      mac: 'D8:BB:C1:42:09:FE',
      ip: '192.168.1.12',
      hostname: 'PlayStation-5',
      online: true,
      blocked: false,
      band: 'lan',
      downloadBytes: 5180000000,
      uploadBytes: 340000000,
      liveKbps: 2450,
    ),
    const ConnectedDevice(
      mac: '74:DA:38:11:BC:90',
      ip: '192.168.1.19',
      hostname: 'Samsung-SmartTV',
      online: true,
      blocked: false,
      band: '2.4',
      rssiDbm: -68,
      downloadBytes: 3120000000,
      uploadBytes: 95000000,
      liveKbps: 1120,
    ),
    const ConnectedDevice(
      mac: 'F0:18:98:77:21:CD',
      ip: '192.168.1.24',
      hostname: 'Redmi-Note-13',
      online: true,
      blocked: true,
      band: '2.4',
      rssiDbm: -74,
      downloadBytes: 410000000,
      uploadBytes: 42000000,
      liveKbps: 0,
    ),
    const ConnectedDevice(
      mac: 'BC:D0:74:33:E1:05',
      ip: '192.168.1.31',
      hostname: 'Work-Laptop',
      online: false,
      blocked: false,
      band: '2.4',
      downloadBytes: 690000000,
      uploadBytes: 180000000,
      liveKbps: 0,
    ),
  ];

  List<WifiSsidConfig> _wifi = [
    const WifiSsidConfig(
      id: 'InternetGatewayDevice.LANDevice.1.WLANConfiguration.1.',
      band: '2.4',
      ssid: 'Vodafone_Home_5G_Pro',
      radioEnabled: true,
      ssidEnabled: true,
      hidden: false,
      password: 'Voda@2026!Secure',
      security: 'WPAand11i',
      isolate: false,
      channel: 6,
      width: '20_40',
      powerPct: 100,
      standard: 'b/g/n',
      maxBitRate: '0',
      country: 'EG',
      wmm: true,
      maxClients: 32,
    ),
    const WifiSsidConfig(
      id: 'InternetGatewayDevice.LANDevice.1.WLANConfiguration.5.',
      band: '5',
      ssid: 'Vodafone_Home_5G',
      radioEnabled: true,
      ssidEnabled: true,
      hidden: false,
      password: 'Voda@2026!Secure',
      security: 'WPAand11i',
      isolate: false,
      channel: 36,
      width: '20_40',
      powerPct: 100,
      standard: 'a/n/ac',
      maxBitRate: '0',
      country: 'EG',
      wmm: true,
      maxClients: 32,
    ),
  ];

  bool _radio24 = true;
  bool _radio5 = true;

  DnsConfig _dns = const DnsConfig(
    primaryDns: '1.1.1.1',
    secondaryDns: '1.0.0.1',
    dhcpEnabled: true,
    startIp: '192.168.1.2',
    endIp: '192.168.1.254',
    routerLanIp: '192.168.1.1',
  );

  QosConfig _qos = const QosConfig(
    enabled: true,
    activeMode: QosPresetMode.balanced,
    schedulerAlgorithm: 'SP',
    priorityDeviceMac: 'D8:BB:C1:42:09:FE',
    deviceRules: [
      DeviceQosRule(
        mac: 'D8:BB:C1:42:09:FE',
        priority: DevicePriority.high,
      ),
      DeviceQosRule(
        mac: '74:DA:38:11:BC:90',
        downloadLimitMbps: 10.0,
        uploadLimitMbps: 2.0,
        priority: DevicePriority.normal,
      ),
    ],
    supported: true,
  );

  ParentalControlsState _parental = const ParentalControlsState(
    rules: [
      ParentalRule(
        id: 'IGD.PCTRL1',
        name: 'Kids Bedtime',
        mac: 'F0:18:98:77:21:CD',
        enabled: true,
        mode: ParentalFilterMode.blockInternet,
        weekMask: 124, // Sun..Thu
        startHour: 22,
        startMin: 0,
        endHour: 7,
        endMin: 0,
      ),
      ParentalRule(
        id: 'IGD.PCTRL2',
        name: 'No Social / Study Focus',
        mac: '74:DA:38:11:BC:90',
        enabled: true,
        mode: ParentalFilterMode.blacklistUrls,
        weekMask: 127,
        startHour: 16,
        startMin: 0,
        endHour: 20,
        endMin: 0,
        urls: ['tiktok.com', 'roblox.com'],
      ),
    ],
    globalBlockedUrls: [
      GlobalUrlFilterRule(
        id: 'IGD.URL1',
        name: 'TikTok Block',
        url: 'tiktok.com',
      ),
    ],
    supported: true,
  );

  @override
  bool get isDemo => true;

  @override
  String get activeBaseUrl => 'http://192.168.1.1 (DEMO)';

  @override
  List<ApiLogEntry> get logs => List.unmodifiable(_logs);

  void _record(String method, String path, String summary) {
    _logs.insert(
      0,
      ApiLogEntry(
        timestamp: DateTime.now(),
        method: method,
        path: path,
        statusCode: 200,
        summary: summary,
      ),
    );
  }

  @override
  Future<void> login(RouterCredentials credentials) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    _record('POST', '/api/system/user_login', 'Demo login OK (${credentials.username})');
  }

  @override
  Future<void> logout() async {
    _record('POST', '/api/system/user_logout', 'Demo session closed');
  }

  @override
  Future<RouterSnapshot> fetchAll() async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    _record('GET', '/api/ntwk/dslinfo + HostInfo + WlanBasic + QoS + Parental', 'Refreshed demo snapshot');
    return RouterSnapshot(
      info: _info,
      dsl: _dsl,
      wan: _wan,
      devices: List.unmodifiable(_devices),
      wifiNetworks: List.unmodifiable(_wifi),
      dns: _dns,
      qos: _qos,
      parentalControls: _parental,
      has5Ghz: true,
      radio24Enabled: _radio24,
      radio5Enabled: _radio5,
      fetchedAt: DateTime.now(),
    );
  }

  @override
  Future<void> setDeviceBlocked(
    String mac,
    bool blocked, {
    String allowedFrom = '04:00',
    String allowedTo = '04:01',
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final norm = mac.toUpperCase();
    final idx = _devices.indexWhere((d) => d.mac == norm);
    final isFull = allowedFrom == '04:00' && allowedTo == '04:01';
    if (idx >= 0) {
      _devices[idx] = _devices[idx].copyWith(
        blocked: blocked,
        blockSchedule: blocked && !isFull ? '$allowedFrom - $allowedTo' : null,
      );
    } else if (blocked) {
      _devices.add(ConnectedDevice(
        mac: norm,
        ip: '-',
        hostname: 'Manual Device',
        online: false,
        blocked: true,
        band: 'unknown',
        blockSchedule: isFull ? null : '$allowedFrom - $allowedTo',
      ));
    }
    _record('POST', '/api/ntwk/macfilter',
        '${blocked ? "Blocked" : "Unblocked"} $norm');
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
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _wifi = _wifi.map((w) {
      if (w.id != id) return w;
      return w.copyWith(
        ssid: ssid,
        hidden: hidden,
        security: security,
        isolate: isolate,
        password: (newPassword != null && newPassword.isNotEmpty)
            ? newPassword
            : w.password,
        ssidEnabled: ssidEnabled ?? w.ssidEnabled,
      );
    }).toList();
    _record('POST', '/api/ntwk/WlanBasic', 'AllSsidSettings saved ($ssid)');
  }

  @override
  Future<void> updateWifiRadioAndSpeed({
    required String id,
    required String speedRate,
    required int channel,
    required String width,
    required int powerPct,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final isDefault = speedRate == 'default' || speedRate == '0';
    final isB = ['1', '2', '5.5', '11'].contains(speedRate);
    _wifi = _wifi.map((w) {
      if (w.band == '5') return w;
      return w.copyWith(
        channel: channel,
        width: width,
        powerPct: powerPct,
        standard: isDefault ? 'b/g/n' : (isB ? 'b' : 'b/g'),
        maxBitRate: isDefault ? '0' : speedRate,
      );
    }).toList();
    _record('POST', '/api/ntwk/WlanBasic',
        'SendSettings: rate=$speedRate, ch=$channel, power=$powerPct%');
  }

  @override
  Future<void> setWifiRadioEnabled(bool enabled) async {
    await setWifiBands(enable24: enabled, enable5: enabled && _radio5);
  }

  @override
  Future<void> setWifiBands({
    required bool enable24,
    required bool enable5,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _radio24 = enable24;
    _radio5 = enable5;
    _wifi = _wifi.map((w) {
      return w.copyWith(radioEnabled: w.band == '5' ? enable5 : enable24);
    }).toList();
    _record('POST', '/api/ntwk/wlanradio',
        'Enable2G=$enable24, Enable5G=$enable5');
  }

  @override
  Future<void> updateDns({
    required String primaryDns,
    required String secondaryDns,
    required bool useIspDefault,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _dns = DnsConfig(
      primaryDns: useIspDefault ? '' : primaryDns,
      secondaryDns: useIspDefault ? '' : secondaryDns,
      dhcpEnabled: _dns.dhcpEnabled,
      startIp: _dns.startIp,
      endIp: _dns.endIp,
      routerLanIp: _dns.routerLanIp,
    );
    _record('POST', '/api/ntwk/lan_server',
        useIspDefault ? 'DNS reset to ISP' : 'DNS=$primaryDns,$secondaryDns');
  }

  @override
  Future<void> reconnectPppoe() async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    final lastOctet = 100 + (DateTime.now().second % 150);
    _wan = WanInfo(
      id: _wan.id,
      connected: true,
      connectionType: _wan.connectionType,
      ipv4Address: '197.45.120.$lastOctet',
      gateway: _wan.gateway,
      dnsServers: _wan.dnsServers,
      username: _wan.username,
    );
    _record('POST', '/api/ntwk/wan', 'pppreset -> new IP ${_wan.ipv4Address}');
  }

  @override
  Future<void> changeAdminPassword(
      String oldPassword, String newPassword) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    _record('POST', '/api/system/useraccount', 'Admin password updated (Demo)');
  }

  @override
  Future<void> reboot() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _info = RouterInfo(
      model: _info.model,
      serialNumber: _info.serialNumber,
      softwareVersion: _info.softwareVersion,
      hardwareVersion: _info.hardwareVersion,
      uptimeSeconds: 12,
      memoryPercent: 34,
      cpuTempC: 44.0,
    );
    _record('POST', '/api/service/reboot.cgi', 'Router reboot simulated');
  }

  @override
  Future<void> setDeviceBandPreference(
    String mac,
    DeviceBandPreference preference, {
    String? hostname,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final idx = _devices.indexWhere((d) => d.mac.toUpperCase() == mac.toUpperCase());
    if (idx >= 0) {
      final d = _devices[idx];
      final nextBand = preference == DeviceBandPreference.only5
          ? '5'
          : (preference == DeviceBandPreference.only24 ? '2.4' : d.band);
      _devices[idx] = d.copyWith(
        bandPreference: preference,
        band: d.band == 'lan' ? 'lan' : nextBand,
      );
    }
    _record('POST', 'wlan_macfilterrule_lua.lua',
        '$mac -> bandPreference=${preference.name}');
  }

  @override
  Future<void> setQosEnabled(bool enabled) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    _qos = _qos.copyWith(enabled: enabled);
    _record('POST', 'qos_basic_m.lua', 'QoS Enable=${enabled ? 1 : 0}');
  }

  @override
  Future<void> setGlobalSpeedCap(double? maxMbps) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final cap = (maxMbps != null && maxMbps > 0) ? maxMbps : null;
    _qos = _qos.copyWith(
      enabled: cap != null ? true : _qos.enabled,
      globalMaxMbps: cap,
      clearGlobalMax: cap == null,
    );
    _record('POST', 'qos_shaper_lua.lua',
        cap == null ? 'Global cap removed' : 'Global cap=${cap.toStringAsFixed(1)} Mbps');
  }

  @override
  Future<void> applyQosPresetMode(
    QosPresetMode mode, {
    String? priorityMac,
    double? totalLineMbps,
    List<String> onlineDeviceMacs = const [],
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final rules = List<DeviceQosRule>.from(_qos.deviceRules);

    if (mode == QosPresetMode.fairShare) {
      final targets = onlineDeviceMacs.isNotEmpty
          ? onlineDeviceMacs
          : _devices.where((d) => d.online && !d.blocked).map((d) => d.mac).toList();
      final total = (totalLineMbps != null && totalLineMbps > 1)
          ? totalLineMbps
          : (_qos.globalMaxMbps ?? (_dsl.downCurrMbps > 1 ? _dsl.downCurrMbps : 30.0));
      final perDown = targets.isNotEmpty
          ? double.parse((total / targets.length).clamp(1.0, 100.0).toStringAsFixed(1))
          : 5.0;
      final perUp = double.parse((perDown * 0.25).clamp(0.5, 20.0).toStringAsFixed(1));
      rules.clear();
      for (final m in targets) {
        rules.add(DeviceQosRule(
          mac: m.toUpperCase(),
          downloadLimitMbps: perDown,
          uploadLimitMbps: perUp,
          priority: DevicePriority.normal,
        ));
      }
      _qos = _qos.copyWith(
        enabled: true,
        activeMode: mode,
        schedulerAlgorithm: 'WFQ',
        clearPriorityDevice: true,
        deviceRules: rules,
      );
    } else if (mode == QosPresetMode.gaming) {
      final norm = priorityMac?.toUpperCase();
      if (norm != null && norm.isNotEmpty) {
        final idx = rules.indexWhere((r) => r.mac.toUpperCase() == norm);
        if (idx >= 0) {
          rules[idx] = rules[idx].copyWith(priority: DevicePriority.high);
        } else {
          rules.add(DeviceQosRule(mac: norm, priority: DevicePriority.high));
        }
      }
      _qos = _qos.copyWith(
        enabled: true,
        activeMode: mode,
        schedulerAlgorithm: 'SP',
        priorityDeviceMac: norm ?? _qos.priorityDeviceMac,
        deviceRules: rules,
      );
    } else if (mode == QosPresetMode.streaming) {
      final norm = priorityMac?.toUpperCase();
      if (norm != null && norm.isNotEmpty) {
        final idx = rules.indexWhere((r) => r.mac.toUpperCase() == norm);
        if (idx >= 0) {
          rules[idx] = rules[idx].copyWith(priority: DevicePriority.high);
        } else {
          rules.add(DeviceQosRule(mac: norm, priority: DevicePriority.high));
        }
      }
      _qos = _qos.copyWith(
        enabled: true,
        activeMode: mode,
        schedulerAlgorithm: 'WFQ',
        priorityDeviceMac: norm ?? _qos.priorityDeviceMac,
        deviceRules: rules,
      );
    } else {
      // balanced
      _qos = _qos.copyWith(
        activeMode: QosPresetMode.balanced,
        schedulerAlgorithm: 'WRR',
      );
    }
    _record('POST', 'qos_queue_lua.lua + qos_type_lua.lua',
        'Applied QoS mode=${mode.name}');
  }

  @override
  Future<void> setDeviceQos({
    required String mac,
    double? downloadMbps,
    double? uploadMbps,
    required DevicePriority priority,
    String? hostname,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final norm = mac.toUpperCase();
    final dl = (downloadMbps != null && downloadMbps > 0) ? downloadMbps : null;
    final ul = (uploadMbps != null && uploadMbps > 0) ? uploadMbps : null;
    final rules = List<DeviceQosRule>.from(_qos.deviceRules)
      ..removeWhere((r) => r.mac.toUpperCase() == norm);
    if (dl != null || ul != null || priority != DevicePriority.normal) {
      rules.add(DeviceQosRule(
        mac: norm,
        downloadLimitMbps: dl,
        uploadLimitMbps: ul,
        priority: priority,
      ));
    }
    _qos = _qos.copyWith(
      enabled: (dl != null || ul != null || priority != DevicePriority.normal)
          ? true
          : _qos.enabled,
      priorityDeviceMac: priority == DevicePriority.high
          ? norm
          : (_qos.priorityDeviceMac?.toUpperCase() == norm
              ? null
              : _qos.priorityDeviceMac),
      clearPriorityDevice: priority != DevicePriority.high &&
          _qos.priorityDeviceMac?.toUpperCase() == norm,
      deviceRules: rules,
    );
    _record('POST', 'qos_speed_lua.lua + qos_type_lua.lua',
        '$norm -> DL=${dl ?? "∞"}M UL=${ul ?? "∞"}M prio=${priority.name}');
  }

  @override
  Future<void> saveParentalRule(ParentalRule rule) async {
    await Future<void>.delayed(const Duration(milliseconds: 220));
    final list = List<ParentalRule>.from(_parental.rules);
    final id = rule.id.isEmpty
        ? 'IGD.PCTRL${DateTime.now().millisecondsSinceEpoch}'
        : rule.id;
    final updated = rule.copyWith(id: id, mac: rule.mac.toUpperCase());
    final idx = list.indexWhere((r) => r.id == id);
    if (idx >= 0) {
      list[idx] = updated;
    } else {
      list.add(updated);
    }
    _parental = _parental.copyWith(rules: list);
    _record('POST', 'firewall_parentctrl_lua.lua',
        'Saved parental rule ${updated.name} (${updated.mac})');
  }

  @override
  Future<void> deleteParentalRule(String ruleId) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final list = List<ParentalRule>.from(_parental.rules)
      ..removeWhere((r) => r.id == ruleId);
    _parental = _parental.copyWith(rules: list);
    _record('POST', 'firewall_parentctrl_lua.lua', 'Deleted rule $ruleId');
  }

  @override
  Future<void> addGlobalBlockedUrl({
    required String name,
    required String url,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final cleanUrl = url
        .trim()
        .replaceAll(RegExp(r'^https?://'), '')
        .split('/')
        .first
        .trim();
    final list = List<GlobalUrlFilterRule>.from(_parental.globalBlockedUrls);
    if (!list.any((u) => u.url.toLowerCase() == cleanUrl.toLowerCase())) {
      list.add(GlobalUrlFilterRule(
        id: 'IGD.URL${DateTime.now().millisecondsSinceEpoch}',
        name: name.trim().isEmpty ? cleanUrl : name.trim(),
        url: cleanUrl,
      ));
    }
    _parental = _parental.copyWith(globalBlockedUrls: list);
    _record('POST', 'firewall_urlfilter_m.lua', 'Blocked URL $cleanUrl');
  }

  @override
  Future<void> deleteGlobalBlockedUrl(String ruleId) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final list = List<GlobalUrlFilterRule>.from(_parental.globalBlockedUrls)
      ..removeWhere((u) => u.id == ruleId);
    _parental = _parental.copyWith(globalBlockedUrls: list);
    _record('POST', 'firewall_urlfilter_m.lua', 'Unblocked URL $ruleId');
  }

  @override
  void clearLogs() => _logs.clear();

  @override
  void dispose() {}
}
