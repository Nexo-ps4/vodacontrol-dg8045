import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../widgets/vivid_widgets.dart';
import 'parental_controls_screen.dart';

class DashboardTab extends StatelessWidget {
  final AppController controller;
  final void Function(int tabIndex) onNavigateTab;

  const DashboardTab({
    super.key,
    required this.controller,
    required this.onNavigateTab,
  });

  Future<void> _confirmReboot(BuildContext context) async {
    final s = controller.strings;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.restart_alt_rounded, color: VividPalette.rose),
            const SizedBox(width: 8),
            Expanded(child: Text(s.rebootConfirmTitle)),
          ],
        ),
        content: Text(s.rebootConfirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final err = await controller.runAction(
      (c) => c.reboot(),
      refreshAfter: controller.isDemo,
    );
    if (!context.mounted) return;
    if (err != null) {
      showVividSnack(context, err, isError: true);
    } else {
      showVividSnack(context, s.rebootSentMsg);
      if (!controller.isDemo) {
        await controller.disconnect();
      }
    }
  }

  Future<void> _renewIp(BuildContext context) async {
    final s = controller.strings;
    final err = await controller.runAction((c) => c.reconnectPppoe());
    if (!context.mounted) return;
    showVividSnack(
      context,
      err ?? s.reconnectSuccess,
      isError: err != null,
    );
  }

  Future<void> _toggleWifi(BuildContext context, bool currentEnabled) async {
    final s = controller.strings;
    final err = await controller
        .runAction((c) => c.setWifiRadioEnabled(!currentEnabled));
    if (!context.mounted) return;
    showVividSnack(
      context,
      err ??
          (!currentEnabled
              ? s.t('تم تشغيل الواي فاي', 'Wi-Fi turned ON')
              : s.t('تم إيقاف الواي فاي', 'Wi-Fi turned OFF')),
      isError: err != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = controller.snapshot!;
    final s = controller.strings;
    final dsl = snap.dsl;
    final wan = snap.wan;
    final info = snap.info;
    final primaryWifi = snap.primaryWifi;
    final wifiOn = primaryWifi?.radioEnabled ?? true;
    final overallHealth = dsl.overallHealth;
    final hColor = healthColor(overallHealth);

    return RefreshIndicator(
      color: VividPalette.crimson,
      onRefresh: () async {
        final err = await controller.refresh();
        if (err != null && context.mounted) {
          showVividSnack(context, err, isError: true);
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // 1. Vivid Hero Status Card
          VividGradientCard(
            gradient: VividPalette.heroGradient,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.router_rounded,
                          color: Colors.white, size: 26),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            info.model,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            wan.ipv4Address.isNotEmpty
                                ? 'WAN: ${wan.ipv4Address}'
                                : controller.activeBaseUrl,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    VividBadge(
                      label: (wan.connected || dsl.isUp)
                          ? s.statusOnline
                          : s.statusOffline,
                      color: (wan.connected || dsl.isUp)
                          ? VividPalette.emerald
                          : VividPalette.amber,
                      solid: true,
                      icon: (wan.connected || dsl.isUp)
                          ? Icons.check_circle_rounded
                          : Icons.warning_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _HeroMetric(
                      label: s.connectedDevices,
                      value: '${snap.onlineCount}',
                      icon: Icons.devices_rounded,
                      onTap: () => onNavigateTab(1),
                    ),
                    const SizedBox(width: 10),
                    _HeroMetric(
                      label: s.blockedDevices,
                      value: '${snap.blockedCount}',
                      icon: Icons.block_rounded,
                      onTap: () => onNavigateTab(1),
                    ),
                    const SizedBox(width: 10),
                    _HeroMetric(
                      label: s.uptime,
                      value: s.formatUptime(info.uptimeSeconds),
                      icon: Icons.timer_rounded,
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!controller.isDemo &&
              snap.devices.isEmpty &&
              dsl.downCurrKbps == 0) ...[
            const SizedBox(height: 12),
            Card(
              color: VividPalette.amber.withValues(alpha: 0.12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: VividPalette.amber.withValues(alpha: 0.5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.troubleshoot_rounded,
                            color: VividPalette.amber),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.t(
                              'لم يتم قراءة بيانات الراوتر بالكامل بعد',
                              'Router telemetry looks empty',
                            ),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t(
                        'تأكد من إغلاق أي متصفح مفتوح على 192.168.1.1 واضغط تحديث، أو انسخ سجل التشخيص لإرساله لنا.',
                        'Close any browser tab open on 192.168.1.1 and tap Refresh, or copy diagnostics.',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(
                                text: controller.buildDiagnosticsReport(),
                              ));
                              showVividSnack(context, s.diagnosticsCopiedMsg);
                            },
                            icon: const Icon(Icons.copy_all_rounded, size: 17),
                            label: Text(s.copyDiagnosticsBtn),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: controller.isBusy
                              ? null
                              : () async {
                                  final err = await controller.refresh();
                                  if (err != null && context.mounted) {
                                    showVividSnack(context, err, isError: true);
                                  }
                                },
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: Text(s.refresh),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),

          // 2. DSL Speed Card
          SectionHeader(
            title: s.dslLineSpeed,
            accent: VividPalette.cyan,
            trailing: dsl.modulation.isNotEmpty
                ? VividBadge(
                    label: dsl.modulation,
                    color: VividPalette.cyan,
                  )
                : null,
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  _SpeedRow(
                    icon: Icons.arrow_downward_rounded,
                    color: VividPalette.cyan,
                    label: s.download,
                    currentMbps: dsl.downCurrMbps,
                    maxMbps: dsl.downMaxMbps,
                    maxLabel: s.maxAttainable,
                    gradient: VividPalette.cyanGradient,
                  ),
                  const SizedBox(height: 18),
                  _SpeedRow(
                    icon: Icons.arrow_upward_rounded,
                    color: VividPalette.violet,
                    label: s.upload,
                    currentMbps: dsl.upCurrMbps,
                    maxMbps: dsl.upMaxMbps,
                    maxLabel: s.maxAttainable,
                    gradient: VividPalette.violetGradient,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 3. Line Quality & Health Card
          SectionHeader(
            title: s.lineHealth,
            accent: hColor,
            trailing: VividBadge(
              label: s.healthLabel(overallHealth),
              color: hColor,
              icon: Icons.monitor_heart_rounded,
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _SignalMetricTile(
                          title: s.snrMargin,
                          downVal: dsl.downSnrDb != null
                              ? '${dsl.downSnrDb!.toStringAsFixed(1)} dB'
                              : '-',
                          upVal: dsl.upSnrDb != null
                              ? '${dsl.upSnrDb!.toStringAsFixed(1)} dB'
                              : '-',
                          color: healthColor(dsl.snrHealth),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SignalMetricTile(
                          title: s.attenuation,
                          downVal: dsl.downAttenuationDb != null
                              ? '${dsl.downAttenuationDb!.toStringAsFixed(1)} dB'
                              : '-',
                          upVal: dsl.upAttenuationDb != null
                              ? '${dsl.upAttenuationDb!.toStringAsFixed(1)} dB'
                              : '-',
                          color: healthColor(dsl.attenuationHealth),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: hColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: hColor.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.auto_awesome_rounded, color: hColor, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            s.healthAdvice(overallHealth),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 4. Quick Actions Grid
          SectionHeader(title: s.quickActions, accent: VividPalette.crimson),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.55,
            children: [
              _QuickActionTile(
                title: s.wifiToggle,
                subtitle: wifiOn
                    ? s.t('مفتوح حالياً', 'Currently ON')
                    : s.t('مغلق حالياً', 'Currently OFF'),
                icon: wifiOn ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                gradient: wifiOn
                    ? VividPalette.emeraldGradient
                    : VividPalette.amberGradient,
                onTap: () => _toggleWifi(context, wifiOn),
              ),
              _QuickActionTile(
                title: s.speedControl,
                subtitle: (primaryWifi == null ||
                        primaryWifi.activeSpeedRate == 'default')
                    ? s.t('السرعة الكاملة', 'Full Speed')
                    : '${primaryWifi.activeSpeedRate}M PHY',
                icon: Icons.speed_rounded,
                gradient: VividPalette.violetGradient,
                onTap: () => onNavigateTab(2),
              ),
              _QuickActionTile(
                title: s.parentalTitle,
                subtitle:
                    '${snap.parentalControls.activeRulesCount} ${s.t("قواعد نشطة", "active rules")}',
                icon: Icons.family_restroom_rounded,
                gradient: VividPalette.heroGradient,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        ParentalControlsScreen(controller: controller),
                  ),
                ),
              ),
              _QuickActionTile(
                title: s.t('جودة الخدمة QoS', 'QoS & Modes'),
                subtitle: snap.qos.enabled
                    ? 'ON • ${snap.qos.schedulerAlgorithm}'
                    : s.t('Gaming / Streaming', 'Gaming / Streaming'),
                icon: Icons.tune_rounded,
                gradient: VividPalette.violetGradient,
                onTap: () => onNavigateTab(3),
              ),
              _QuickActionTile(
                title: s.renewIp,
                subtitle: wan.ipv4Address.isNotEmpty ? wan.ipv4Address : 'PPPoE',
                icon: Icons.public_rounded,
                gradient: VividPalette.cyanGradient,
                onTap: () => _renewIp(context),
              ),
              _QuickActionTile(
                title: s.rebootRouter,
                subtitle: s.t('إعادة تشغيل', 'Restart now'),
                icon: Icons.restart_alt_rounded,
                gradient: VividPalette.amberGradient,
                onTap: () => _confirmReboot(context),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 5. Router & WAN Details
          SectionHeader(title: s.routerDetails, accent: VividPalette.violet),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (info.memoryPercent != null || info.cpuTempC != null) ...[
                    Row(
                      children: [
                        if (info.memoryPercent != null)
                          Expanded(
                            child: _MiniVitalChip(
                              icon: Icons.memory_rounded,
                              label: s.ramUsage,
                              value: '${info.memoryPercent}%',
                              color: VividPalette.violet,
                            ),
                          ),
                        if (info.memoryPercent != null && info.cpuTempC != null)
                          const SizedBox(width: 10),
                        if (info.cpuTempC != null)
                          Expanded(
                            child: _MiniVitalChip(
                              icon: Icons.thermostat_rounded,
                              label: s.cpuTemp,
                              value: '${info.cpuTempC!.toStringAsFixed(1)}°C',
                              color: VividPalette.amber,
                            ),
                          ),
                      ],
                    ),
                    const Divider(height: 22),
                  ],
                  _InfoRow(label: s.publicIp, value: wan.ipv4Address),
                  _InfoRow(label: s.gateway, value: wan.gateway),
                  _InfoRow(
                    label: 'DNS',
                    value: wan.dnsServers.join(', '),
                  ),
                  _InfoRow(label: s.pppUser, value: wan.username),
                  _InfoRow(label: s.firmware, value: info.softwareVersion),
                  _InfoRow(label: s.serial, value: info.serialNumber),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  const _HeroMetric({
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: Colors.white, size: 17),
              const SizedBox(height: 6),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.82),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpeedRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final double currentMbps;
  final double maxMbps;
  final String maxLabel;
  final Gradient gradient;

  const _SpeedRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.currentMbps,
    required this.maxMbps,
    required this.maxLabel,
    required this.gradient,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
            ),
            Text(
              '${currentMbps.toStringAsFixed(1)} Mbps',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w900,
                fontSize: 18,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        SpeedProgressBar(
          currentMbps: currentMbps,
          maxMbps: maxMbps,
          gradient: gradient,
        ),
        const SizedBox(height: 6),
        Text(
          '$maxLabel: ${maxMbps.toStringAsFixed(1)} Mbps',
          style: TextStyle(
            fontSize: 11.5,
            color:
                Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.62),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SignalMetricTile extends StatelessWidget {
  final String title;
  final String downVal;
  final String upVal;
  final Color color;

  const _SignalMetricTile({
    required this.title,
    required this.downVal,
    required this.upVal,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.arrow_downward_rounded, size: 14, color: color),
              const SizedBox(width: 4),
              Text(
                downVal,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Icon(Icons.arrow_upward_rounded,
                  size: 13,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.6)),
              const SizedBox(width: 4),
              Text(
                upVal,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Gradient gradient;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.65),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniVitalChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _MiniVitalChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withValues(alpha: 0.7),
                  )),
              Text(value,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: color,
                  )),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Theme.of(context)
                  .colorScheme
                  .onSurface
                  .withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
