import '../models/router_models.dart';

/// Bilingual Arabic (RTL) and English (LTR) strings for VodaControl DG8045.
class AppStrings {
  final bool isAr;
  const AppStrings(this.isAr);

  String t(String ar, String en) => isAr ? ar : en;

  // Brand & Login
  String get appTitle => 'Router Wizard';
  String get appSubtitle => t(
      'تحكم ذكي وشامل في أكثر من 63 راوتر (ZTE · Huawei · Zyxel · TP-Link · D-Link · Nokia والمزيد)',
      'Smart Control for 63+ Routers (ZTE · Huawei · Zyxel · TP-Link · D-Link · Nokia & more)');
  String get routerModelLabel => t('موديل الراوتر (63 موديل)', 'Router Model (63 Models)');
  String get routerModelAuto => t('اكتشاف تلقائي', 'Auto Detect');
  String get pickRouterTitle => t('اختر موديل الراوتر', 'Select Router Model');
  String get searchRouterHint => t('ابحث بالاسم أو الموديل (مثال: H188A, HG630, VMG...)', 'Search brand or model (e.g. H188A, HG630, VMG...)');
  String get allBrandsLabel => t('الكل', 'All');
  String get openWebPanelTitle => t('فتح لوحة الراوتر الكاملة داخل التطبيق', 'Open Full Router Web Admin Panel');
  String get openWebPanelSub => t('تحكم كامل في صفحة الراوتر مباشرة بدون أخطاء شهادة الأمان', 'Access full router web UI directly with SSL bypass');
  String get routerIpLabel => t('عنوان الراوتر (IP)', 'Router IP Address');
  String get usernameLabel => t('اسم المستخدم', 'Username');
  String get passwordLabel => t('كلمة مرور صفحة الراوتر', 'Router Admin Password');
  String get passwordHint =>
      t('مكتوبة على الملصق خلف الراوتر', 'Printed on the sticker behind your router');
  String get rememberMe => t('تذكّر بيانات الدخول', 'Remember credentials');
  String get connectBtn => t('اتصال بالراوتر', 'Connect to Router');
  String get connecting => t('جاري الاتصال...', 'Connecting...');
  String get demoBtn => t('تجربة التطبيق بدون راوتر (وضع التجربة)', 'Try Interactive Demo Mode');
  String get demoBadge => t('وضع التجربة', 'DEMO MODE');
  String get wifiTip => t(
      'تأكد من اتصالك بشبكة واي فاي الراوتر أولاً',
      'Make sure your phone is connected to your router Wi-Fi first');

  // Navigation Tabs
  String get tabDashboard => t('الرئيسية', 'Dashboard');
  String get tabDevices => t('الأجهزة', 'Devices');
  String get tabWifi => t('الواي فاي', 'Wi-Fi');
  String get tabNetwork => t('الشبكة', 'Network');
  String get tabTools => t('الأدوات', 'Tools');

  // Dashboard
  String get dslLineSpeed => t('سرعة خط الـ VDSL / DSL', 'DSL Line Speed');
  String get download => t('التحميل', 'Download');
  String get upload => t('الرفع', 'Upload');
  String get maxAttainable => t('أقصى سرعة يتحملها الخط', 'Max Attainable');
  String get lineHealth => t('جودة وحالة الخط', 'Line Quality & Health');
  String get snrMargin => t('هامش التشويش (SNR)', 'SNR Margin');
  String get attenuation => t('التشويش/البُعد (Attenuation)', 'Line Attenuation');
  String get modulation => t('نوع الإشارة', 'Modulation');
  String get statusOnline => t('متصل بالإنترنت', 'Internet Online');
  String get statusOffline => t('غير متصل', 'Disconnected');
  String get uptime => t('مدة التشغيل', 'Uptime');
  String get ramUsage => t('الذاكرة', 'RAM');
  String get cpuTemp => t('الحرارة', 'Temp');
  String get quickActions => t('تحكم سريع', 'Quick Actions');
  String get renewIp => t('تغيير الـ IP', 'Renew IP');
  String get rebootRouter => t('ريستارت الراوتر', 'Reboot Router');
  String get wifiToggle => t('الواي فاي', 'Wi-Fi Radio');
  String get speedControl => t('تحديد السرعة', 'Speed Limit');
  String get connectedDevices => t('الأجهزة المتصلة', 'Connected Devices');
  String get blockedDevices => t('أجهزة محظورة', 'Blocked Devices');
  String get routerDetails => t('بيانات الراوتر والاتصال', 'Router & WAN Details');
  String get publicIp => t('الـ IP العام', 'Public IP');
  String get gateway => t('البوابة (Gateway)', 'Gateway');
  String get firmware => t('إصدار السوفت وير', 'Firmware');
  String get serial => t('السيريال', 'Serial');
  String get pppUser => t('حساب الخدمة', 'PPPoE Account');

  String healthLabel(LineHealthLevel level) {
    switch (level) {
      case LineHealthLevel.excellent:
        return t('ممتاز', 'Excellent');
      case LineHealthLevel.good:
        return t('جيد جداً', 'Very Good');
      case LineHealthLevel.fair:
        return t('متوسط', 'Fair');
      case LineHealthLevel.poor:
        return t('ضعيف', 'Poor');
      case LineHealthLevel.down:
        return t('مفصول', 'Down');
    }
  }

  String healthAdvice(LineHealthLevel level) {
    switch (level) {
      case LineHealthLevel.excellent:
        return t('إشارة الخط نقية جداً وثابتة لأعلى سرعة بدون تقطيع.',
            'Clean and rock-solid signal for peak speeds with zero drops.');
      case LineHealthLevel.good:
        return t('جودة الخط جيدة ومستقرة للاستخدام والألعاب.',
            'Stable line quality, great for streaming and gaming.');
      case LineHealthLevel.fair:
        return t('الخط مقبول لكن قد يحدث تقطيع بسيط وقت الضغط. راجع السلك والاسبليتر.',
            'Acceptable line; occasional drops possible. Check cable & splitter.');
      case LineHealthLevel.poor:
        return t('تشويش عالي على الخط! افحص الوصلات الداخلية أو تواصل مع فودافون.',
            'High noise on the line! Inspect indoor wiring or contact Vodafone.');
      case LineHealthLevel.down:
        return t('كابل التليفون مفصول أو لا توجد إشارة DSL حالياً.',
            'Telephone cable unplugged or no DSL sync detected.');
    }
  }

  // Devices
  String get searchDevices => t('ابحث بالاسم أو الـ IP أو MAC...', 'Search by name, IP, or MAC...');
  String get filterAll => t('الكل', 'All');
  String get filterOnline => t('متصل الآن', 'Online');
  String get filterBlocked => t('محظور', 'Blocked');
  String get filterWifi => t('واي فاي', 'Wi-Fi');
  String get filterLan => t('كابل LAN', 'Ethernet');
  String get blockDevice => t('حظر', 'Block');
  String get unblockDevice => t('فك الحظر', 'Unblock');
  String get scheduleAccess => t('جدولة وقت', 'Schedule');
  String get manualBlock => t('حظر MAC يدوي', 'Block MAC');
  String get noDevicesFound => t('لا توجد أجهزة مطابقة', 'No matching devices found');
  String get deviceBlockedMsg => t('تم حظر الجهاز بنجاح', 'Device blocked successfully');
  String get deviceUnblockedMsg => t('تم فك الحظر عن الجهاز', 'Device unblocked successfully');
  String get scheduleTitle => t('جدولة ساعات السماح بالإنترنت', 'Allowed Internet Schedule');
  String get scheduleDesc => t(
      'اختر الفترة اليومية التي يُسمح فيها لهذا الجهاز بالإنترنت (وخارجها يكون محظوراً):',
      'Pick the daily hours this device is allowed online (blocked outside these hours):');
  String get fromTime => t('من الساعة', 'From');
  String get toTime => t('إلى الساعة', 'To');
  String get block247 => t('حظر دائم 24 ساعة', 'Block 24/7');
  String get applySchedule => t('تطبيق الجدول', 'Apply Schedule');
  String get enterMacLabel => t('عنوان الـ MAC (مثال: AA:BB:CC:11:22:33)', 'MAC Address (e.g. AA:BB:CC:11:22:33)');
  String get allowedWindow => t('مسموح', 'Allowed');
  String get deviceBandLockTitle => t('تخصيص التردد للجهاز:', 'Device Band Lock:');
  String get deviceBandOnly24 => t('2.4G فقط', '2.4G Only');
  String get deviceBandBoth => t('الاتنين', 'Both');
  String get deviceBandOnly5 => t('5G فقط', '5G Only');
  String deviceBandUpdatedMsg(DeviceBandPreference pref) {
    switch (pref) {
      case DeviceBandPreference.only24:
        return t('تم قصر الجهاز على شبكة 2.4 GHz فقط',
            'Device locked to 2.4 GHz only');
      case DeviceBandPreference.only5:
        return t('تم قصر الجهاز على شبكة 5 GHz فقط',
            'Device locked to 5 GHz only');
      case DeviceBandPreference.auto:
        return t('تم السماح للجهاز بالترددين (2.4 + 5 GHz)',
            'Device allowed on both 2.4 & 5 GHz');
    }
  }

  // Data Usage Ranking & New Device Intruder Alarm
  String get topConsumersTitle =>
      t('الأكثر استهلاكاً للباقة', 'Top Data Consumers');
  String get liveMonitorBtn => t('مراقبة حية', 'Live');
  String get liveMonitorActive => t('مباشر (6 ث)', 'Live (6s)');
  String get sortDefault => t('الافتراضي', 'Default');
  String get sortByUsage => t('الأكثر سحباً', 'Top Usage');
  String get sortByNewest => t('الأحدث إضافة', 'Newest');
  String get firstSeenLabel => t('تاريخ الإضافة', 'Added');
  String get newBadge => t('جديد', 'NEW');
  String get trustDeviceBtn => t('اعتماد', 'Trust');
  String get trustAllBtn => t('اعتماد الكل', 'Trust All');
  String get blockNowBtn => t('حظر فوراً', 'Block Now');
  String get intruderAlarmTitle =>
      t('إنذار: جهاز جديد على الشبكة!', 'Alert: New Device Joined!');
  String get intruderAlarmSub => t(
      'تم اكتشاف اتصال جهاز غير مسجّل من قبل على الراوتر:',
      'An unrecognized device was detected on your network:');
  String get alarmToggleTitle =>
      t('إنذار الأجهزة الجديدة (صوت وتنبيه)', 'New Device Intruder Alarm');
  String get alarmToggleSub => t(
      'إطلاق تنبيه صوتي ورسالة عند دخول أي جهاز جديد للشبكة',
      'Play alert sound & popup when any unknown device connects');
  String get testAlarmBtn => t('تجربة الإنذار', 'Test Alarm');
  String get resetKnownBtn => t('تحديث السجل الحالي كأجهزة معروفة', 'Re-baseline Known Devices');
  String get resetKnownDoneMsg => t(
      'تم حفظ الأجهزة الحالية كأجهزة معروفة',
      'Current devices saved as trusted baseline');
  String get usageNoteSingleBand => t(
      'إحصائيات الاستهلاك لكل جهاز متاحة تلقائياً على راوتر ZTE H1601P (شغّل المراقبة الحية لحساب السرعة اللحظية).',
      'Per-device usage stats appear automatically on ZTE H1601P (turn on Live to measure real-time speed).');

  // Wi-Fi, Band Switcher (2.4 / 5 GHz) & Speed Limiter
  String get bandSwitcherTitle => t('التحويل بين تردد 2.4GHz و 5GHz', '2.4 GHz ↔ 5 GHz Band Switcher');
  String get band24Only => t('2.4 GHz فقط', '2.4 GHz Only');
  String get band5Only => t('5 GHz فقط', '5 GHz Only');
  String get bandDual => t('الاثنين معاً', 'Dual Band');
  String get bandUpdatedMsg => t('تم تحديث تردد الواي فاي بنجاح', 'Wi-Fi frequency band updated');
  String get singleBandHardwareNote => t(
      'ملاحظة: راوتر DG8045 العادي يدعم تردد 2.4GHz فقط من الهاردوير (Single-Band). التحويل لـ 5GHz يعمل تلقائياً على الراوترات ثنائية التردد (Dual-Band).',
      'Note: Standard DG8045 hardware is Single-Band (2.4 GHz only). 5 GHz switching activates automatically on Dual-Band Huawei routers.');
  String get applySpeedNowBtn => t('تطبيق السرعة المحددة الآن', 'Apply Selected Speed Now');
  String get wifiMasterTitle => t('تشغيل شبكة الواي فاي', 'Wi-Fi Radio Power');
  String get wifiMasterSub => t('تشغيل أو إيقاف إشارة الواي فاي بالكامل', 'Turn wireless signal on or off');
  String get ssidSettings => t('إعدادات اسم وباسورد الشبكة', 'Network Name & Password');
  String get ssidName => t('اسم الشبكة (SSID)', 'Network Name (SSID)');
  String get wifiPass => t('كلمة مرور الواي فاي', 'Wi-Fi Password');
  String get wifiPassMaskedHint => t('اتركه فارغاً للإبقاء على الباسورد الحالي', 'Leave empty to keep current password');
  String get hideSsid => t('إخفاء اسم الشبكة (Hidden SSID)', 'Hide Network Name (Hidden SSID)');
  String get apIsolation => t('عزل الأجهزة عن بعضها (AP Isolation)', 'Client Isolation (AP Isolation)');
  String get securityMode => t('نوع التشفير والحماية', 'Security Mode');
  String get saveWifiBtn => t('حفظ إعدادات الشبكة', 'Save Wi-Fi Settings');
  String get wifiSavedMsg => t('تم حفظ إعدادات الواي فاي بنجاح', 'Wi-Fi settings saved successfully');
  String get copyPassword => t('نسخ الباسورد', 'Copy Password');
  String get copiedMsg => t('تم النسخ إلى الحافظة', 'Copied to clipboard');
  String get speedLimiterTitle => t('تحديد سرعة الواي فاي (توفير الباقة)', 'Wi-Fi Speed Limiter (Data Saver)');
  String get speedLimiterSub => t(
      'يضبط أقصى سرعة بث للواي فاي لتقليل استهلاك الباقة الشهرية على راوتر DG8045',
      'Caps Wi-Fi transmission rate to save monthly quota on Huawei DG8045');
  String get radioAdvancedTitle => t('قوة الإشارة والقناة (Radio & Channel)', 'Signal Power & Channel');
  String get txPower => t('قوة إشارة الواي فاي', 'Transmit Power');
  String get channelLabel => t('القناة (Channel)', 'Wi-Fi Channel');
  String get channelAuto => t('تلقائي (Auto)', 'Auto');
  String get channelWidth => t('عرض القناة', 'Channel Width');
  String get applySpeedRadioBtn => t('تطبيق السرعة وإعدادات الإشارة', 'Apply Speed & Radio Settings');
  String get speedAppliedMsg => t(
      'تم تطبيق السرعة الجديدة! قد يفصل الواي فاي لثوانٍ ويعيد الاتصال تلقائياً.',
      'Speed & radio settings applied! Wi-Fi may reconnect briefly.');
  String get customRateLabel => t('اختيار سرعة دقيقة (PHY Rate)', 'Exact Rate (PHY Mbps)');

  // Network & DNS
  String get dnsTitle => t('تغيير الـ DNS (حماية / منع إعلانات / ألعاب)', 'DNS Profiles (Safety / AdBlock / Gaming)');
  String get dnsSub => t('اختر بروفايل DNS جاهز أو أدخل عناوين مخصصة للراوتر', 'Pick a 1-tap DNS profile or enter custom servers');
  String get primaryDns => t('DNS أساسي', 'Primary DNS');
  String get secondaryDns => t('DNS بديل', 'Secondary DNS');
  String get applyDnsBtn => t('تطبيق إعدادات الـ DNS', 'Apply DNS Settings');
  String get dnsSavedMsg => t('تم تحديث إعدادات الـ DNS بنجاح', 'DNS settings updated successfully');
  String get wanSectionTitle => t('اتصال الإنترنت (WAN / PPPoE)', 'Internet Connection (WAN / PPPoE)');
  String get reconnectPppBtn => t('تجديد الـ IP وإعادة اتصال الإنترنت', 'Renew Public IP (PPPoE Reconnect)');
  String get reconnectSuccess => t('تم إرسال أمر تجديد الـ IP بنجاح', 'PPPoE reconnect triggered successfully');
  String get dhcpInfoTitle => t('توزيع العناوين الداخلية (DHCP)', 'Local Network & DHCP');
  String get ipPool => t('نطاق العناوين', 'DHCP IP Range');

  // QoS & Speed Control Suite
  String get qosSectionTitle => t('التحكم في جودة الخدمة والسرعة (QoS)', 'QoS & Speed Manager');
  String get qosEnableTitle => t('تفعيل جودة الخدمة QoS', 'Enable QoS Engine');
  String get qosEnableSub => t('تنظيم حركة البيانات وتقليل التقطيع والـ Ping', 'Prioritize traffic & prevent lag spikes');
  String get qosSavedMsg => t('تم تطبيق إعدادات QoS بنجاح', 'QoS settings applied successfully');
  String get qosModesTitle => t('الأوضاع الذكية وتوزيع السرعة', 'Smart Modes & Bandwidth Split');
  String get qosModeGaming => t('وضع الألعاب Gaming', 'Gaming Mode');
  String get qosModeGamingSub => t('تقليل التأخير (Ping) وأولوية قصوى', 'Lowest latency & strict priority');
  String get qosModeStreaming => t('وضع البث Streaming', 'Streaming Mode');
  String get qosModeStreamingSub => t('مشاهدة فيديو مستقرة بدون تقطيع', 'Smooth HD/4K video playback');
  String get qosModeFair => t('توزيع عادل بين الأجهزة', 'Fair Speed Split');
  String get qosModeFairSub => t('تقسيم سرعة الخط بالتساوي تلقائياً', 'Split line speed evenly per device');
  String get qosModeBalanced => t('الوضع المتوازن', 'Balanced Mode');
  String get qosModeBalancedSub => t('توزيع طبيعي بدون قيود إضافية', 'Default traffic without caps');
  String get qosPriorityDevice => t('إعطاء أولوية لجهاز معين', 'Priority Device');
  String get qosNoPriorityDevice => t('بدون جهاز محدد (كل الأجهزة)', 'None (All Devices)');
  String get qosGlobalCapTitle => t('تحديد سرعة قصوى للشبكة بالكامل', 'Global Network Max Speed Cap');
  String get qosGlobalCapSub => t('ضبط حد أقصى للإنترنت على الراوتر بالكامل لتوفير الباقة', 'Cap total router bandwidth to save monthly quota');
  String get qosUnlimited => t('غير محدودة', 'Unlimited');
  String get qosApplyGlobalCap => t('تطبيق الحد الأقصى للشبكة', 'Apply Global Speed Cap');
  String get qosDeviceSpeedBtn => t('السرعة والأولوية', 'Speed & Priority');
  String get qosDeviceDialogTitle => t('تحديد سرعة وأولوية الجهاز', 'Device Speed & Priority');
  String get qosDownloadLimit => t('سرعة التحميل القصوى (Download)', 'Max Download Speed');
  String get qosUploadLimit => t('سرعة الرفع القصوى (Upload)', 'Max Upload Speed');
  String get qosDevicePriorityLabel => t('أولوية الجهاز على الشبكة', 'Network Priority');
  String get qosPrioHigh => t('أولوية عالية', 'High Priority');
  String get qosPrioNormal => t('عادية', 'Normal');
  String get qosPrioLow => t('منخفضة', 'Low Priority');
  String get qosActiveRulesTitle => t('الأجهزة المحددة سرعتها أو أولويتها', 'Active Device Speed & Priority Rules');
  String get qosClearDeviceLimits => t('إلغاء القيود', 'Reset Limits');
  String get copyDiagnosticsBtn => t('نسخ سجل التشخيص', 'Copy Diagnostics');
  String get diagnosticsCopiedMsg => t('تم نسخ سجل تشخيص الاتصال', 'Diagnostics log copied');

  // Parental Controls
  String get parentalTitle => t('الرقابة الأبوية', 'Parental Controls');
  String get parentalSubtitle => t(
      'جداول النوم والمذاكرة، حظر المواقع، ودرع حماية العائلة',
      'Bedtime schedules, website blocker & family shield');
  String get familyShieldTitle => t('درع حماية العائلة التلقائي', 'Family Safe Shield (Auto Adult Block)');
  String get familyShieldSub => t(
      'حجب المواقع الإباحية والضارة والإعلانات تلقائياً على كل أجهزة البيت',
      'Automatically blocks adult sites, malware & ads on all home devices');
  String get familyShieldActive => t('مفعّل', 'ACTIVE');
  String get familyShieldOff => t('غير مفعّل', 'OFF');
  String get parentalRulesTitle => t('قواعد الأجهزة وجداول الوقت', 'Device Rules & Bedtime Schedules');
  String get addParentalRuleBtn => t('إضافة قاعدة جديدة', 'Add Parental Rule');
  String get editParentalRuleTitle => t('إعداد قاعدة الرقابة الأبوية', 'Configure Parental Rule');
  String get ruleNameLabel => t('اسم القاعدة (مثلاً: وقت نوم الأطفال)', 'Rule Name (e.g. Kids Bedtime)');
  String get selectDeviceLabel => t('اختر الجهاز', 'Select Device');
  String get filterModeLabel => t('نوع القاعدة', 'Rule Mode');
  String get modeBlockInternet => t('إيقاف الإنترنت', 'Pause Internet');
  String get modeBlacklistUrls => t('حظر مواقع محددة', 'Block Websites');
  String get modeWhitelistUrls => t('السماح بمواقع فقط', 'Allow Only Sites');
  String get daysOfWeekLabel => t('أيام الأسبوع', 'Days of Week');
  String get presetSchoolDays => t('أيام الدراسة (أحد–خميس)', 'School Days (Sun–Thu)');
  String get presetEveryDay => t('كل الأيام', 'Every Day');
  String get presetBedtime => t('وقت النوم (22:00–07:00)', 'Bedtime (22:00–07:00)');
  String get presetStudy => t('وقت المذاكرة (16:00–20:00)', 'Study (16:00–20:00)');
  String get presetAllDay => t('طوال اليوم (24/7)', 'All Day (24/7)');
  String get globalUrlBlockerTitle => t('حظر مواقع على الشبكة بالكامل', 'Global Website Blocker');
  String get globalUrlBlockerSub => t(
      'امنع مواقع أو منصات محددة من الفتح على جميع أجهزة البيت',
      'Block specific websites or platforms across all home devices');
  String get addSiteHint => t('مثال: tiktok.com أو roblox.com', 'e.g. tiktok.com or roblox.com');
  String get blockSiteBtn => t('حظر الموقع', 'Block Site');
  String get noParentalRules => t(
      'لا توجد قواعد رقابة أبوية بعد. اضغط «إضافة قاعدة جديدة» للبدء.',
      'No parental rules yet. Tap "Add Parental Rule" to create one.');
  String get parentalSavedMsg => t('تم حفظ قاعدة الرقابة الأبوية بنجاح', 'Parental rule saved successfully');
  String get parentalDeletedMsg => t('تم حذف القاعدة بنجاح', 'Rule deleted successfully');
  String get urlBlockedMsg => t('تم حظر الموقع بنجاح', 'Website blocked successfully');
  String get urlUnblockedMsg => t('تم إلغاء حظر الموقع', 'Website unblocked');
  String get privateDnsTip => t(
      'ملاحظة: جداول الوقت ودرع حماية العائلة تعمل على جميع الأجهزة. لأفضل نتيجة مع حظر المواقع، يُنصح بإيقاف Private DNS على هاتف الطفل.',
      'Tip: Time schedules & Family Shield work on all devices. For best URL blocking results, disable Private DNS on the child\'s phone.');
  List<String> get shortWeekDays => isAr
      ? const ['أحد', 'اثن', 'ثلا', 'أرب', 'خمي', 'جمع', 'سبت']
      : const ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  // Tools
  String get appearanceLang => t('اللغة والمظهر (Material You)', 'Language & Material You');
  String get languageLabel => t('اللغة', 'Language');
  String get darkThemeLabel => t('الوضع الليلي Material You', 'Material You Dark Mode');
  String get materialYouPaletteLabel => t('لوحة ألوان Material You', 'Material You Color Palette');
  String get routerActions => t('صيانة الراوتر والأمان', 'Router Maintenance & Security');
  String get changeAdminPass => t('تغيير باسورد صفحة الراوتر', 'Change Router Admin Password');
  String get oldPass => t('كلمة المرور الحالية', 'Current Password');
  String get newPass => t('كلمة المرور الجديدة', 'New Password');
  String get confirmPass => t('تأكيد كلمة المرور الجديدة', 'Confirm New Password');
  String get passMismatch => t('كلمتا المرور غير متطابقتين', 'Passwords do not match');
  String get passChangedMsg => t('تم تغيير كلمة مرور الراوتر بنجاح', 'Admin password updated successfully');
  String get rebootConfirmTitle => t('إعادة تشغيل الراوتر؟', 'Reboot Router?');
  String get rebootConfirmBody => t(
      'سينقطع الإنترنت والواي فاي لمدة دقيقة إلى دقيقتين حتى يعيد الراوتر التشغيل.',
      'Internet and Wi-Fi will disconnect for 1–2 minutes while the router restarts.');
  String get rebootSentMsg => t('جاري إعادة تشغيل الراوتر...', 'Router is rebooting...');
  String get apiLogsTitle => t('سجل الاتصال والتشخيص (API Logs)', 'Connection & API Diagnostics');
  String get clearLogs => t('مسح السجل', 'Clear');
  String get logoutBtn => t('تسجيل الخروج', 'Disconnect / Logout');
  String get aboutTitle => t('عن التطبيق والمطور', 'About App & Developer');
  String get aboutShort => t('حول', 'About');
  String get aboutDeveloperSection => t('المطور والتواصل', 'Developer & Contact');
  String get aboutFeaturesSection => t('مميزات Router Wizard', 'Router Wizard Highlights');
  String get aboutSupportSection => t('الراوترات المدعومة والدعم', 'Supported Routers & Support');
  String get cancel => t('إلغاء', 'Cancel');
  String get confirm => t('تأكيد', 'Confirm');
  String get save => t('حفظ', 'Save');
  String get refresh => t('تحديث', 'Refresh');

  String formatUptime(int seconds) {
    if (seconds <= 0) return '-';
    final d = seconds ~/ 86400;
    final h = (seconds % 86400) ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (isAr) {
      final parts = <String>[];
      if (d > 0) parts.add('$d يوم');
      if (h > 0) parts.add('$h س');
      parts.add('$m د');
      return parts.join(' و ');
    }
    final parts = <String>[];
    if (d > 0) parts.add('${d}d');
    if (h > 0) parts.add('${h}h');
    parts.add('${m}m');
    return parts.join(' ');
  }
}
