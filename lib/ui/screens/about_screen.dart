import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_catalog.dart';
import '../widgets/vivid_widgets.dart';

class AboutScreen extends StatelessWidget {
  final AppController controller;

  const AboutScreen({super.key, required this.controller});

  static const String appVersion = 'v3.2.10';
  static const String telegramHandle = '@Maroon8';
  static const String telegramUrl = 'https://t.me/Maroon8';
  static const String githubUrl = 'https://github.com/Nexo-ps4/vodacontrol-dg8045';

  Future<void> _openOrCopy(
    BuildContext context,
    String url,
    String copyText,
  ) async {
    final s = controller.strings;
    final opened = await controller.openExternalUrl(url);
    if (!opened && context.mounted) {
      await Clipboard.setData(ClipboardData(text: copyText));
      if (context.mounted) {
        showVividSnack(context, '${s.copiedMsg}: $copyText');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = controller.strings;
    final scheme = Theme.of(context).colorScheme;

    final featureHighlights = <(IconData, String, Color)>[
      (
        Icons.speed_rounded,
        s.t(
          'تحكم كامل في السرعة وجودة الخدمة QoS (تحميل/رفع وأولوية لكل جهاز + Gaming & Streaming)',
          'Full QoS & Speed Control (per-device DL/UL caps, priority, Gaming & Streaming modes)',
        ),
        scheme.primary,
      ),
      (
        Icons.family_restroom_rounded,
        s.t(
          'الرقابة الأبوية الكاملة: جداول النوم والمذاكرة، حظر المواقع، ودرع حماية العائلة التلقائي',
          'Complete Parental Controls: bedtime/study schedules, website blocker & Family Safe Shield',
        ),
        VividPalette.emerald,
      ),
      (
        Icons.notifications_active_rounded,
        s.t(
          'مراقبة استهلاك البيانات لحظياً وإنذار فوري عند دخول أي جهاز جديد مع تاريخ الإضافة',
          'Live data usage monitor & instant intruder alarm for new devices with first-seen timestamps',
        ),
        VividPalette.crimson,
      ),
      (
        Icons.wifi_tethering_rounded,
        s.t(
          'إدارة شبكات Wi-Fi 6 (2.4G / 5G)، تخصيص التردد لكل جهاز، DNS بضغطة واحدة، ولوحة ويب مدمجة',
          'Wi-Fi 6 Dual-Band control, per-device band lock, 1-tap DNS profiles & built-in web admin panel',
        ),
        VividPalette.cyan,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.aboutTitle,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // 1. Material You App Identity Hero Card
          VividGradientCard(
            gradient: VividPalette.heroGradient,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.wifi_tethering_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.appTitle,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            s.t(
                              'إدارة ذكية وشاملة للراوتر بتصميم Material You',
                              'Smart Material You Router Controller',
                            ),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    const VividBadge(
                      label: appVersion,
                      color: Color(0xFF1A1C2E),
                      solid: true,
                      icon: Icons.verified_rounded,
                    ),
                    VividBadge(
                      label: s.t(
                        '${RouterCatalog.all.length} راوتر · ${RouterCatalog.brands.length} شركة',
                        '${RouterCatalog.all.length} Routers · ${RouterCatalog.brands.length} Brands',
                      ),
                      color: Colors.black.withValues(alpha: 0.28),
                      solid: true,
                      icon: Icons.router_rounded,
                    ),
                    const VividBadge(
                      label: 'Material You',
                      color: Color(0xFF00897B),
                      solid: true,
                      icon: Icons.palette_rounded,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 2. Developer Info Card (Sherif Hassan)
          SectionHeader(
            title: s.aboutDeveloperSection,
            accent: scheme.primary,
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Center(
                          child: Text(
                            'SH',
                            style: TextStyle(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.isAr
                                  ? 'شريف حسن  •  Sherif Hassan'
                                  : 'Sherif Hassan  •  شريف حسن',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              s.t(
                                'مطور تطبيقات مصري 🇪🇬',
                                'Egyptian App Developer 🇪🇬',
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: VividPalette.cyan.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(Icons.send_rounded,
                          color: VividPalette.cyan, size: 20),
                    ),
                    title: Text(
                      s.t('تيليجرام (للتواصل والدعم)', 'Telegram (Contact & Support)'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      telegramHandle,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: VividPalette.cyan,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: s.t('نسخ', 'Copy'),
                          onPressed: () {
                            Clipboard.setData(
                                const ClipboardData(text: telegramHandle));
                            showVividSnack(
                                context, '${s.copiedMsg}: $telegramHandle');
                          },
                          icon: const Icon(Icons.copy_rounded, size: 19),
                        ),
                        const Icon(Icons.open_in_new_rounded, size: 19),
                      ],
                    ),
                    onTap: () => _openOrCopy(context, telegramUrl, telegramHandle),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(Icons.code_rounded,
                          color: scheme.onSecondaryContainer, size: 20),
                    ),
                    title: Text(
                      s.t('صفحة المشروع على GitHub', 'GitHub Repository'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    subtitle: const Text(
                      'github.com/Nexo-ps4/vodacontrol-dg8045',
                      textDirection: TextDirection.ltr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5),
                    ),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 19),
                    onTap: () => _openOrCopy(context, githubUrl, githubUrl),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 3. Key Features Overview
          SectionHeader(
            title: s.aboutFeaturesSection,
            accent: VividPalette.emerald,
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: featureHighlights.map((item) {
                  final (icon, text, color) = item;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(icon, color: color, size: 19),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            text,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 4. Supported Brands & Technical Support Summary
          SectionHeader(
            title: s.aboutSupportSection,
            accent: VividPalette.amber,
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t(
                      'يدعم التطبيق ${RouterCatalog.all.length} موديل راوتر من ${RouterCatalog.brands.length} شركة عالمية مع اكتشاف تلقائي ولوحة ويب مدمجة:',
                      'Supports ${RouterCatalog.all.length} router models across ${RouterCatalog.brands.length} brands with auto-detection and a built-in web admin panel:',
                    ),
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: RouterCatalog.brands.map((brand) {
                      final count = RouterCatalog.filter(brand: brand).length;
                      return Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '$brand ($count)',
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.t(
                      'لاقتراح إضافة موديل راوتر جديد أو الإبلاغ عن مشكلة، تواصل مباشرة على تيليجرام @Maroon8.',
                      'To request a new router model or report an issue, reach out on Telegram @Maroon8.',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              s.t(
                'صُنع بحب في مصر • Router Wizard $appVersion',
                'Crafted in Egypt • Router Wizard $appVersion',
              ),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
