// Data models for the VodaControl Router Controller
// (ZTE ZXHN H1601P Wi-Fi 6 + Huawei DG8045).

enum RouterModel {
  auto,
  zteH1601p,
  huaweiDg8045,
}

class RouterCredentials {
  final String host;
  final String username;
  final String password;
  final RouterModel routerModel;
  final String? modelId; // ID from RouterCatalog (or null / 'auto')

  const RouterCredentials({
    required this.host,
    required this.username,
    required this.password,
    this.routerModel = RouterModel.auto,
    this.modelId,
  });

  String get cleanHost {
    var h = host.trim();
    if (h.endsWith('/')) h = h.substring(0, h.length - 1);
    return h;
  }
}

enum RouterErrorCode {
  unreachable,
  badCredentials,
  locked,
  sessionBusy,
  expired,
  rejected,
  limitReached,
  unsupported,
  invalidInput,
}

class RouterException implements Exception {
  final RouterErrorCode code;
  final String messageEn;
  final String messageAr;
  final int? waitSeconds;
  final int? rawErrorCode;

  const RouterException({
    required this.code,
    required this.messageEn,
    required this.messageAr,
    this.waitSeconds,
    this.rawErrorCode,
  });

  String localized(bool isArabic) => isArabic ? messageAr : messageEn;

  @override
  String toString() => 'RouterException($code): $messageEn';
}

class RouterInfo {
  final String model;
  final String serialNumber;
  final String softwareVersion;
  final String hardwareVersion;
  final int uptimeSeconds;
  final int? memoryPercent;
  final double? cpuTempC;

  const RouterInfo({
    this.model = 'Huawei DG8045',
    this.serialNumber = '',
    this.softwareVersion = '',
    this.hardwareVersion = '',
    this.uptimeSeconds = 0,
    this.memoryPercent,
    this.cpuTempC,
  });
}

enum LineHealthLevel { excellent, good, fair, poor, down }

class DslStats {
  final bool isUp;
  final String status;
  final String modulation;
  final double downCurrKbps;
  final double upCurrKbps;
  final double downMaxKbps;
  final double upMaxKbps;
  final double? downSnrDb;
  final double? upSnrDb;
  final double? downAttenuationDb;
  final double? upAttenuationDb;

  const DslStats({
    this.isUp = false,
    this.status = 'Down',
    this.modulation = '',
    this.downCurrKbps = 0,
    this.upCurrKbps = 0,
    this.downMaxKbps = 0,
    this.upMaxKbps = 0,
    this.downSnrDb,
    this.upSnrDb,
    this.downAttenuationDb,
    this.upAttenuationDb,
  });

  double get downCurrMbps => downCurrKbps / 1024.0;
  double get upCurrMbps => upCurrKbps / 1024.0;
  double get downMaxMbps => downMaxKbps / 1024.0;
  double get upMaxMbps => upMaxKbps / 1024.0;

  LineHealthLevel get snrHealth {
    if (!isUp) return LineHealthLevel.down;
    final snr = downSnrDb;
    if (snr == null) return LineHealthLevel.good;
    if (snr >= 12) return LineHealthLevel.excellent;
    if (snr >= 9) return LineHealthLevel.good;
    if (snr >= 6) return LineHealthLevel.fair;
    return LineHealthLevel.poor;
  }

  LineHealthLevel get attenuationHealth {
    if (!isUp) return LineHealthLevel.down;
    final att = downAttenuationDb;
    if (att == null) return LineHealthLevel.good;
    if (att <= 15) return LineHealthLevel.excellent;
    if (att <= 28) return LineHealthLevel.good;
    if (att <= 40) return LineHealthLevel.fair;
    return LineHealthLevel.poor;
  }

  LineHealthLevel get overallHealth {
    if (!isUp) return LineHealthLevel.down;
    final s = snrHealth.index;
    final a = attenuationHealth.index;
    return LineHealthLevel.values[s > a ? s : a];
  }
}

class WanInfo {
  final String id;
  final bool connected;
  final String connectionType;
  final String ipv4Address;
  final String gateway;
  final List<String> dnsServers;
  final String username;

  const WanInfo({
    this.id = '',
    this.connected = false,
    this.connectionType = '',
    this.ipv4Address = '',
    this.gateway = '',
    this.dnsServers = const [],
    this.username = '',
  });

  bool get supportsPppReset =>
      id.isNotEmpty && connectionType.toUpperCase().contains('PPP');
}

class AccessRule {
  final String id;
  final String name;
  final bool enabled;
  final List<String> macs;
  final String dailyFrom;
  final String dailyTo;

  const AccessRule({
    required this.id,
    required this.name,
    required this.enabled,
    required this.macs,
    this.dailyFrom = '04:00',
    this.dailyTo = '04:01',
  });

  bool get isFullBlock => dailyFrom == '04:00' && dailyTo == '04:01';
}

enum DeviceBandPreference {
  auto,
  only24,
  only5,
}

class KnownDeviceRecord {
  final String mac;
  final String lastName;
  final DateTime firstSeen;
  final bool acknowledged;

  const KnownDeviceRecord({
    required this.mac,
    required this.lastName,
    required this.firstSeen,
    this.acknowledged = true,
  });

  KnownDeviceRecord copyWith({
    String? lastName,
    bool? acknowledged,
  }) {
    return KnownDeviceRecord(
      mac: mac,
      lastName: lastName ?? this.lastName,
      firstSeen: firstSeen,
      acknowledged: acknowledged ?? this.acknowledged,
    );
  }

  Map<String, dynamic> toJson() => {
        'mac': mac,
        'lastName': lastName,
        'firstSeen': firstSeen.toIso8601String(),
        'acknowledged': acknowledged,
      };

  factory KnownDeviceRecord.fromJson(Map<String, dynamic> json) {
    return KnownDeviceRecord(
      mac: (json['mac'] ?? '').toString().toUpperCase(),
      lastName: (json['lastName'] ?? '').toString(),
      firstSeen: DateTime.tryParse((json['firstSeen'] ?? '').toString()) ??
          DateTime.now(),
      acknowledged: json['acknowledged'] != false,
    );
  }
}

class ConnectedDevice {
  final String mac;
  final String ip;
  final String hostname;
  final bool online;
  final bool blocked;
  final String band; // '2.4', '5', 'lan', 'unknown'
  final int? rssiDbm;
  final String? blockSchedule; // e.g. '08:00 - 22:00' if scheduled
  final DeviceBandPreference bandPreference;
  final int? downloadBytes;
  final int? uploadBytes;
  final double? liveKbps; // KB/s live throughput delta
  final DateTime? firstSeen;
  final bool isNewDevice;

  const ConnectedDevice({
    required this.mac,
    required this.ip,
    required this.hostname,
    required this.online,
    required this.blocked,
    required this.band,
    this.rssiDbm,
    this.blockSchedule,
    this.bandPreference = DeviceBandPreference.auto,
    this.downloadBytes,
    this.uploadBytes,
    this.liveKbps,
    this.firstSeen,
    this.isNewDevice = false,
  });

  String get displayName =>
      hostname.trim().isEmpty || hostname == 'unknown' ? mac : hostname.trim();

  int get totalBytes => (downloadBytes ?? 0) + (uploadBytes ?? 0);
  bool get hasTrafficStats => downloadBytes != null || uploadBytes != null;

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024.0;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    final mb = kb / 1024.0;
    if (mb < 1024) return '${mb.toStringAsFixed(mb >= 100 ? 0 : 1)} MB';
    final gb = mb / 1024.0;
    return '${gb.toStringAsFixed(gb >= 10 ? 1 : 2)} GB';
  }

  static String formatLiveRate(double kbps) {
    if (kbps <= 0.1) return '0 KB/s';
    final mbps = (kbps * 8.0) / 1024.0;
    if (mbps >= 1.0) return '${mbps.toStringAsFixed(1)} Mbps';
    return '${kbps.toStringAsFixed(0)} KB/s';
  }

  static String formatDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$y-$mo-$d  $h:$mi';
  }

  /// Signal quality 0..4 bars based on RSSI dBm.
  int get signalBars {
    if (band == 'lan') return 4;
    final r = rssiDbm;
    if (r == null) return online ? 3 : 0;
    if (r >= -55) return 4;
    if (r >= -67) return 3;
    if (r >= -78) return 2;
    return 1;
  }

  ConnectedDevice copyWith({
    bool? blocked,
    String? blockSchedule,
    bool? online,
    String? band,
    DeviceBandPreference? bandPreference,
    int? downloadBytes,
    int? uploadBytes,
    double? liveKbps,
    DateTime? firstSeen,
    bool? isNewDevice,
  }) {
    return ConnectedDevice(
      mac: mac,
      ip: ip,
      hostname: hostname,
      online: online ?? this.online,
      blocked: blocked ?? this.blocked,
      band: band ?? this.band,
      rssiDbm: rssiDbm,
      blockSchedule: blockSchedule ?? this.blockSchedule,
      bandPreference: bandPreference ?? this.bandPreference,
      downloadBytes: downloadBytes ?? this.downloadBytes,
      uploadBytes: uploadBytes ?? this.uploadBytes,
      liveKbps: liveKbps ?? this.liveKbps,
      firstSeen: firstSeen ?? this.firstSeen,
      isNewDevice: isNewDevice ?? this.isNewDevice,
    );
  }
}

class WifiSsidConfig {
  final String id;
  final String band; // '2.4' or '5'
  final String ssid;
  final bool radioEnabled;
  final bool ssidEnabled;
  final bool hidden;
  final String password;
  final bool passwordMasked;
  final String security; // 'None', '11i', 'WPAand11i', 'WPA'
  final bool isolate;
  final int channel; // 0 = Auto, 1..13
  final String width; // '20', '20_40', '40'
  final int powerPct; // 20, 40, 60, 80, 100
  final String standard; // 'b/g/n', 'b/g', 'g/n', 'n', 'b', 'g'
  final String maxBitRate; // '0' or 'Auto' or '1'..'54'
  final String country;
  final bool wmm;
  final int? maxClients;
  final Map<String, dynamic> raw;

  const WifiSsidConfig({
    required this.id,
    this.band = '2.4',
    required this.ssid,
    this.radioEnabled = true,
    this.ssidEnabled = true,
    this.hidden = false,
    this.password = '',
    this.passwordMasked = false,
    this.security = 'WPAand11i',
    this.isolate = false,
    this.channel = 0,
    this.width = '20_40',
    this.powerPct = 100,
    this.standard = 'b/g/n',
    this.maxBitRate = '0',
    this.country = 'EG',
    this.wmm = true,
    this.maxClients,
    this.raw = const {},
  });

  bool get isEnabled => radioEnabled && ssidEnabled;

  /// Returns active speed limit rate ('1'..'54') or 'default' when running full 802.11n/ac/ax speed.
  String get activeSpeedRate {
    final s = standard.toLowerCase();
    if (s.contains('ax') ||
        s.contains('ac') ||
        s == 'b/g/n' ||
        s == 'b,g,n' ||
        s == 'g/n' ||
        s == 'n') {
      return 'default';
    }
    final cleaned = maxBitRate.trim();
    if (cleaned.isEmpty || cleaned == '0' || cleaned.toLowerCase() == 'auto') {
      return 'default';
    }
    return cleaned;
  }

  WifiSsidConfig copyWith({
    String? ssid,
    bool? radioEnabled,
    bool? ssidEnabled,
    bool? hidden,
    String? password,
    bool? passwordMasked,
    String? security,
    bool? isolate,
    int? channel,
    String? width,
    int? powerPct,
    String? standard,
    String? maxBitRate,
  }) {
    return WifiSsidConfig(
      id: id,
      band: band,
      ssid: ssid ?? this.ssid,
      radioEnabled: radioEnabled ?? this.radioEnabled,
      ssidEnabled: ssidEnabled ?? this.ssidEnabled,
      hidden: hidden ?? this.hidden,
      password: password ?? this.password,
      passwordMasked: passwordMasked ?? this.passwordMasked,
      security: security ?? this.security,
      isolate: isolate ?? this.isolate,
      channel: channel ?? this.channel,
      width: width ?? this.width,
      powerPct: powerPct ?? this.powerPct,
      standard: standard ?? this.standard,
      maxBitRate: maxBitRate ?? this.maxBitRate,
      country: country,
      wmm: wmm,
      maxClients: maxClients,
      raw: raw,
    );
  }
}

class SpeedLimitPreset {
  final String rateKey; // 'default', '1', '2', '5.5', '6', '11', '18', '24', '54'
  final String titleAr;
  final String titleEn;
  final String estSpeedAr;
  final String estSpeedEn;
  final String usageAr;
  final String usageEn;

  const SpeedLimitPreset({
    required this.rateKey,
    required this.titleAr,
    required this.titleEn,
    required this.estSpeedAr,
    required this.estSpeedEn,
    required this.usageAr,
    required this.usageEn,
  });

  static const List<SpeedLimitPreset> presets = [
    SpeedLimitPreset(
      rateKey: 'default',
      titleAr: 'السرعة الكاملة',
      titleEn: 'Full Speed',
      estSpeedAr: 'أقصى سرعة للخط (802.11n)',
      estSpeedEn: 'Max Line Speed (802.11n)',
      usageAr: 'بدون تقييد',
      usageEn: 'Unrestricted',
    ),
    SpeedLimitPreset(
      rateKey: '1',
      titleAr: 'توفير أقصى',
      titleEn: 'Ultra Saver',
      estSpeedAr: '~0.5 ميجا فعلي (1M PHY)',
      estSpeedEn: '~0.5 Mbps real (1M PHY)',
      usageAr: 'واتساب وتصفح خفيف',
      usageEn: 'Chat & light browsing',
    ),
    SpeedLimitPreset(
      rateKey: '2',
      titleAr: 'توفير عالي',
      titleEn: 'High Saver',
      estSpeedAr: '~1 ميجا فعلي (2M PHY)',
      estSpeedEn: '~1 Mbps real (2M PHY)',
      usageAr: 'تصفح وفيديو 360p',
      usageEn: 'Browsing & 360p video',
    ),
    SpeedLimitPreset(
      rateKey: '5.5',
      titleAr: 'توفير متوسط',
      titleEn: 'Medium Saver',
      estSpeedAr: '~2.5 ميجا فعلي (5.5M PHY)',
      estSpeedEn: '~2.5 Mbps real (5.5M PHY)',
      usageAr: 'يوتيوب 480p وسوشيال',
      usageEn: '480p video & social',
    ),
    SpeedLimitPreset(
      rateKey: '11',
      titleAr: 'متوازن للباقة',
      titleEn: 'Balanced',
      estSpeedAr: '~5 ميجا فعلي (11M PHY)',
      estSpeedEn: '~5 Mbps real (11M PHY)',
      usageAr: 'يوتيوب 720p وألعاب',
      usageEn: '720p HD & gaming',
    ),
    SpeedLimitPreset(
      rateKey: '24',
      titleAr: 'سريع وموفّر',
      titleEn: 'Fast Eco',
      estSpeedAr: '~11 ميجا فعلي (24M PHY)',
      estSpeedEn: '~11 Mbps real (24M PHY)',
      usageAr: 'فيديو 1080p بسلاسة',
      usageEn: 'Smooth 1080p HD',
    ),
    SpeedLimitPreset(
      rateKey: '54',
      titleAr: 'سرعة عالية',
      titleEn: 'High Speed',
      estSpeedAr: '~22 ميجا فعلي (54M PHY)',
      estSpeedEn: '~22 Mbps real (54M PHY)',
      usageAr: 'بث وتحميل سريع',
      usageEn: 'Streaming & fast downloads',
    ),
  ];

  static const List<String> allValidRates = [
    'default',
    '1',
    '2',
    '5.5',
    '6',
    '9',
    '11',
    '12',
    '18',
    '24',
    '36',
    '48',
    '54',
  ];
}

class DnsConfig {
  final String primaryDns;
  final String secondaryDns;
  final bool dhcpEnabled;
  final String startIp;
  final String endIp;
  final String routerLanIp;
  final Map<String, dynamic> raw;
  final String endpointUsed;

  const DnsConfig({
    this.primaryDns = '',
    this.secondaryDns = '',
    this.dhcpEnabled = true,
    this.startIp = '192.168.1.2',
    this.endIp = '192.168.1.254',
    this.routerLanIp = '192.168.1.1',
    this.raw = const {},
    this.endpointUsed = '/api/ntwk/lan_server',
  });
}

class DnsPreset {
  final String id;
  final String nameAr;
  final String nameEn;
  final String descAr;
  final String descEn;
  final String primary;
  final String secondary;
  final bool isDefaultIsp;

  const DnsPreset({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.descAr,
    required this.descEn,
    required this.primary,
    required this.secondary,
    this.isDefaultIsp = false,
  });

  static const List<DnsPreset> presets = [
    DnsPreset(
      id: 'isp',
      nameAr: 'افتراضي فودافون (تلقائي)',
      nameEn: 'Vodafone ISP Default',
      descAr: 'استخدام DNS الشركة التلقائي',
      descEn: 'Use automatic ISP DNS servers',
      primary: '',
      secondary: '',
      isDefaultIsp: true,
    ),
    DnsPreset(
      id: 'cloudflare',
      nameAr: 'Cloudflare فائق السرعة',
      nameEn: 'Cloudflare Ultra Fast',
      descAr: 'أسرع استجابة وتقليل البنغ للألعاب',
      descEn: 'Fastest lookup & lower gaming latency',
      primary: '1.1.1.1',
      secondary: '1.0.0.1',
    ),
    DnsPreset(
      id: 'cloudflare_family',
      nameAr: 'حماية العائلة (Cloudflare Family)',
      nameEn: 'Cloudflare Family Safe',
      descAr: 'حجب المواقع الإباحية والبرمجيات الخبيثة',
      descEn: 'Blocks adult content & malware automatically',
      primary: '1.1.1.3',
      secondary: '1.0.0.3',
    ),
    DnsPreset(
      id: 'adguard',
      nameAr: 'AdGuard مانع الإعلانات',
      nameEn: 'AdGuard Ad-Blocker',
      descAr: 'حجب الإعلانات والتتبع على كل أجهزة البيت',
      descEn: 'Blocks ads & trackers across all devices',
      primary: '94.140.14.14',
      secondary: '94.140.15.15',
    ),
    DnsPreset(
      id: 'adguard_family',
      nameAr: 'AdGuard حماية العائلة + منع إعلانات',
      nameEn: 'AdGuard Family + AdBlock',
      descAr: 'حجب الإعلانات والمحتوى غير اللائق معاً',
      descEn: 'Blocks ads, trackers & adult sites together',
      primary: '94.140.14.15',
      secondary: '94.140.15.16',
    ),
    DnsPreset(
      id: 'google',
      nameAr: 'Google Public DNS',
      nameEn: 'Google Public DNS',
      descAr: 'استقرار عالٍ وموثوقية عالمية',
      descEn: 'High reliability global DNS',
      primary: '8.8.8.8',
      secondary: '8.8.4.4',
    ),
    DnsPreset(
      id: 'opendns_family',
      nameAr: 'OpenDNS FamilyShield',
      nameEn: 'OpenDNS FamilyShield',
      descAr: 'فلترة عائلية قوية من Cisco',
      descEn: 'Strong Cisco family content filtering',
      primary: '208.67.222.123',
      secondary: '208.67.220.123',
    ),
  ];
}

enum QosPresetMode {
  balanced,
  gaming,
  streaming,
  fairShare,
}

enum DevicePriority {
  high,
  normal,
  low,
}

class DeviceQosRule {
  final String mac;
  final double? downloadLimitMbps; // null or <= 0 means unlimited
  final double? uploadLimitMbps; // null or <= 0 means unlimited
  final DevicePriority priority;
  final String? downloadPolicerId;
  final String? uploadPolicerId;
  final String? downloadRuleId;
  final String? uploadRuleId;
  final String? priorityRuleId;

  const DeviceQosRule({
    required this.mac,
    this.downloadLimitMbps,
    this.uploadLimitMbps,
    this.priority = DevicePriority.normal,
    this.downloadPolicerId,
    this.uploadPolicerId,
    this.downloadRuleId,
    this.uploadRuleId,
    this.priorityRuleId,
  });

  bool get hasLimits =>
      (downloadLimitMbps != null && downloadLimitMbps! > 0) ||
      (uploadLimitMbps != null && uploadLimitMbps! > 0);

  bool get isCustomized => hasLimits || priority != DevicePriority.normal;

  DeviceQosRule copyWith({
    double? downloadLimitMbps,
    bool clearDownload = false,
    double? uploadLimitMbps,
    bool clearUpload = false,
    DevicePriority? priority,
  }) {
    return DeviceQosRule(
      mac: mac,
      downloadLimitMbps:
          clearDownload ? null : (downloadLimitMbps ?? this.downloadLimitMbps),
      uploadLimitMbps:
          clearUpload ? null : (uploadLimitMbps ?? this.uploadLimitMbps),
      priority: priority ?? this.priority,
      downloadPolicerId: downloadPolicerId,
      uploadPolicerId: uploadPolicerId,
      downloadRuleId: downloadRuleId,
      uploadRuleId: uploadRuleId,
      priorityRuleId: priorityRuleId,
    );
  }
}

class QosConfig {
  final bool enabled;
  final QosPresetMode activeMode;
  final double? globalMaxMbps; // null or <= 0 means unlimited
  final String schedulerAlgorithm; // 'SP', 'WFQ', 'WRR'
  final String? priorityDeviceMac;
  final List<DeviceQosRule> deviceRules;
  final bool supported;

  const QosConfig({
    this.enabled = false,
    this.activeMode = QosPresetMode.balanced,
    this.globalMaxMbps,
    this.schedulerAlgorithm = 'SP',
    this.priorityDeviceMac,
    this.deviceRules = const [],
    this.supported = true,
  });

  DeviceQosRule? ruleForMac(String mac) {
    final norm = mac.toUpperCase();
    for (final r in deviceRules) {
      if (r.mac.toUpperCase() == norm) return r;
    }
    return null;
  }

  QosConfig copyWith({
    bool? enabled,
    QosPresetMode? activeMode,
    double? globalMaxMbps,
    bool clearGlobalMax = false,
    String? schedulerAlgorithm,
    String? priorityDeviceMac,
    bool clearPriorityDevice = false,
    List<DeviceQosRule>? deviceRules,
    bool? supported,
  }) {
    return QosConfig(
      enabled: enabled ?? this.enabled,
      activeMode: activeMode ?? this.activeMode,
      globalMaxMbps:
          clearGlobalMax ? null : (globalMaxMbps ?? this.globalMaxMbps),
      schedulerAlgorithm: schedulerAlgorithm ?? this.schedulerAlgorithm,
      priorityDeviceMac: clearPriorityDevice
          ? null
          : (priorityDeviceMac ?? this.priorityDeviceMac),
      deviceRules: deviceRules ?? this.deviceRules,
      supported: supported ?? this.supported,
    );
  }
}

enum ParentalFilterMode {
  blockInternet, // Blocks all internet during schedule (ZTE: NotAllowed)
  blacklistUrls, // Blocks specific URLs during schedule (ZTE: BlackList)
  whitelistUrls, // Allows ONLY specific URLs (ZTE: WhiteList)
}

class ParentalRule {
  final String id;
  final String name;
  final String mac;
  final bool enabled;
  final ParentalFilterMode mode;
  final int weekMask; // 7-bit mask: bit 6=Sun, 5=Mon, 4=Tue, 3=Wed, 2=Thu, 1=Fri, 0=Sat (127=all)
  final int startHour;
  final int startMin;
  final int endHour;
  final int endMin;
  final List<String> urls; // Up to 10 domains (URL0..URL9)

  const ParentalRule({
    this.id = '',
    required this.name,
    required this.mac,
    this.enabled = true,
    this.mode = ParentalFilterMode.blockInternet,
    this.weekMask = 127,
    this.startHour = 22,
    this.startMin = 0,
    this.endHour = 7,
    this.endMin = 0,
    this.urls = const [],
  });

  bool isDayEnabled(int dayIndex0SunTo6Sat) {
    final bit = 6 - dayIndex0SunTo6Sat.clamp(0, 6);
    return (weekMask & (1 << bit)) != 0;
  }

  static int toggleDayBit(int currentMask, int dayIndex0SunTo6Sat) {
    final bit = 6 - dayIndex0SunTo6Sat.clamp(0, 6);
    return currentMask ^ (1 << bit);
  }

  String get timeWindowLabel {
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(startHour)}:${pad(startMin)} - ${pad(endHour)}:${pad(endMin)}';
  }

  bool get isAllDay =>
      startHour == 0 && startMin == 0 && endHour == 23 && endMin == 59;

  ParentalRule copyWith({
    String? id,
    String? name,
    String? mac,
    bool? enabled,
    ParentalFilterMode? mode,
    int? weekMask,
    int? startHour,
    int? startMin,
    int? endHour,
    int? endMin,
    List<String>? urls,
  }) {
    return ParentalRule(
      id: id ?? this.id,
      name: name ?? this.name,
      mac: mac ?? this.mac,
      enabled: enabled ?? this.enabled,
      mode: mode ?? this.mode,
      weekMask: weekMask ?? this.weekMask,
      startHour: startHour ?? this.startHour,
      startMin: startMin ?? this.startMin,
      endHour: endHour ?? this.endHour,
      endMin: endMin ?? this.endMin,
      urls: urls ?? this.urls,
    );
  }
}

class GlobalUrlFilterRule {
  final String id;
  final String name;
  final String url;

  const GlobalUrlFilterRule({
    required this.id,
    required this.name,
    required this.url,
  });
}

class ParentalControlsState {
  final List<ParentalRule> rules;
  final List<GlobalUrlFilterRule> globalBlockedUrls;
  final bool supported;

  const ParentalControlsState({
    this.rules = const [],
    this.globalBlockedUrls = const [],
    this.supported = true,
  });

  int get activeRulesCount => rules.where((r) => r.enabled).length;

  ParentalControlsState copyWith({
    List<ParentalRule>? rules,
    List<GlobalUrlFilterRule>? globalBlockedUrls,
    bool? supported,
  }) {
    return ParentalControlsState(
      rules: rules ?? this.rules,
      globalBlockedUrls: globalBlockedUrls ?? this.globalBlockedUrls,
      supported: supported ?? this.supported,
    );
  }
}

class RouterSnapshot {
  final RouterInfo info;
  final DslStats dsl;
  final WanInfo wan;
  final List<ConnectedDevice> devices;
  final List<WifiSsidConfig> wifiNetworks;
  final DnsConfig dns;
  final QosConfig qos;
  final ParentalControlsState parentalControls;
  final bool has5Ghz;
  final bool radio24Enabled;
  final bool radio5Enabled;
  final DateTime fetchedAt;

  const RouterSnapshot({
    required this.info,
    required this.dsl,
    required this.wan,
    required this.devices,
    required this.wifiNetworks,
    required this.dns,
    this.qos = const QosConfig(),
    this.parentalControls = const ParentalControlsState(),
    this.has5Ghz = false,
    this.radio24Enabled = true,
    this.radio5Enabled = false,
    required this.fetchedAt,
  });

  int get onlineCount => devices.where((d) => d.online).length;
  int get blockedCount => devices.where((d) => d.blocked).length;
  WifiSsidConfig? get primaryWifi =>
      wifiNetworks.isNotEmpty ? wifiNetworks.first : null;
  WifiSsidConfig? get wifi24 => wifiNetworks
      .where((w) => w.band != '5')
      .cast<WifiSsidConfig?>()
      .firstOrNull;
  WifiSsidConfig? get wifi5 => wifiNetworks
      .where((w) => w.band == '5')
      .cast<WifiSsidConfig?>()
      .firstOrNull;

  RouterSnapshot copyWith({
    List<ConnectedDevice>? devices,
    QosConfig? qos,
    ParentalControlsState? parentalControls,
  }) {
    return RouterSnapshot(
      info: info,
      dsl: dsl,
      wan: wan,
      devices: devices ?? this.devices,
      wifiNetworks: wifiNetworks,
      dns: dns,
      qos: qos ?? this.qos,
      parentalControls: parentalControls ?? this.parentalControls,
      has5Ghz: has5Ghz,
      radio24Enabled: radio24Enabled,
      radio5Enabled: radio5Enabled,
      fetchedAt: fetchedAt,
    );
  }
}

class ApiLogEntry {
  final DateTime timestamp;
  final String method;
  final String path;
  final int? statusCode;
  final String summary;
  final bool isError;

  const ApiLogEntry({
    required this.timestamp,
    required this.method,
    required this.path,
    this.statusCode,
    required this.summary,
    this.isError = false,
  });
}
