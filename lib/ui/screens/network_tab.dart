import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import '../widgets/device_qos_sheet.dart';
import '../widgets/vivid_widgets.dart';

class NetworkTab extends StatefulWidget {
  final AppController controller;

  const NetworkTab({super.key, required this.controller});

  @override
  State<NetworkTab> createState() => _NetworkTabState();
}

class _NetworkTabState extends State<NetworkTab> {
  final _primaryCtrl = TextEditingController();
  final _secondaryCtrl = TextEditingController();
  bool _synced = false;
  bool _useIsp = false;
  bool _globalCapEnabled = false;
  double _globalCapMbps = 20.0;
  String? _selectedPriorityMac;

  @override
  void dispose() {
    _primaryCtrl.dispose();
    _secondaryCtrl.dispose();
    super.dispose();
  }

  void _syncState(RouterSnapshot snap, {bool force = false}) {
    if (!force && _synced) return;
    _synced = true;
    _primaryCtrl.text = snap.dns.primaryDns;
    _secondaryCtrl.text = snap.dns.secondaryDns;
    _useIsp = snap.dns.primaryDns.isEmpty;
    _globalCapEnabled =
        snap.qos.globalMaxMbps != null && snap.qos.globalMaxMbps! > 0;
    _globalCapMbps =
        _globalCapEnabled ? snap.qos.globalMaxMbps!.clamp(1.0, 100.0) : 20.0;
    _selectedPriorityMac = snap.qos.priorityDeviceMac;
  }

  Future<void> _toggleQos(bool enabled) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction((c) => c.setQosEnabled(enabled));
    if (!mounted) return;
    showVividSnack(context, err ?? s.qosSavedMsg, isError: err != null);
  }

  Future<void> _applyQosMode(QosPresetMode mode, RouterSnapshot snap) async {
    final s = widget.controller.strings;
    final onlineMacs = snap.devices
        .where((d) => d.online && !d.blocked)
        .map((d) => d.mac)
        .toList();
    final lineMbps = snap.qos.globalMaxMbps ??
        (snap.dsl.downCurrMbps > 1 ? snap.dsl.downCurrMbps : 30.0);
    final err = await widget.controller.runAction(
      (c) => c.applyQosPresetMode(
        mode,
        priorityMac: _selectedPriorityMac,
        totalLineMbps: lineMbps,
        onlineDeviceMacs: onlineMacs,
      ),
    );
    if (!mounted) return;
    if (err == null && widget.controller.snapshot != null) {
      setState(() => _syncState(widget.controller.snapshot!, force: true));
    }
    showVividSnack(context, err ?? s.qosSavedMsg, isError: err != null);
  }

  Future<void> _applyGlobalCap() async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.setGlobalSpeedCap(_globalCapEnabled ? _globalCapMbps : null),
    );
    if (!mounted) return;
    if (err == null && widget.controller.snapshot != null) {
      setState(() => _syncState(widget.controller.snapshot!, force: true));
    }
    showVividSnack(context, err ?? s.qosSavedMsg, isError: err != null);
  }

  Future<void> _applyPriorityDevice(String? mac, RouterSnapshot snap) async {
    final s = widget.controller.strings;
    setState(() => _selectedPriorityMac = mac);
    if (mac == null || mac.isEmpty) {
      final prev = snap.qos.priorityDeviceMac;
      if (prev != null && prev.isNotEmpty) {
        final existing = snap.qos.ruleForMac(prev);
        final err = await widget.controller.runAction(
          (c) => c.setDeviceQos(
            mac: prev,
            downloadMbps: existing?.downloadLimitMbps,
            uploadMbps: existing?.uploadLimitMbps,
            priority: DevicePriority.normal,
          ),
        );
        if (!mounted) return;
        showVividSnack(context, err ?? s.qosSavedMsg, isError: err != null);
      }
      return;
    }
    final existing = snap.qos.ruleForMac(mac);
    final dev = snap.devices
        .where((d) => d.mac.toUpperCase() == mac.toUpperCase())
        .firstOrNull;
    final err = await widget.controller.runAction(
      (c) => c.setDeviceQos(
        mac: mac,
        downloadMbps: existing?.downloadLimitMbps,
        uploadMbps: existing?.uploadLimitMbps,
        priority: DevicePriority.high,
        hostname: dev?.displayName,
      ),
    );
    if (!mounted) return;
    showVividSnack(context, err ?? s.qosSavedMsg, isError: err != null);
  }

  Future<void> _applyDns({
    required String primary,
    required String secondary,
    required bool useIsp,
  }) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.updateDns(
        primaryDns: primary,
        secondaryDns: secondary,
        useIspDefault: useIsp,
      ),
    );
    if (!mounted) return;
    if (err == null) {
      setState(() {
        _primaryCtrl.text = useIsp ? '' : primary;
        _secondaryCtrl.text = useIsp ? '' : secondary;
        _useIsp = useIsp;
      });
    }
    showVividSnack(context, err ?? s.dnsSavedMsg, isError: err != null);
  }

  IconData _presetIcon(String id) {
    if (id.contains('family') || id.contains('opendns')) {
      return Icons.family_restroom_rounded;
    }
    if (id.contains('adguard')) return Icons.shield_moon_rounded;
    if (id.contains('cloudflare')) return Icons.bolt_rounded;
    if (id.contains('google')) return Icons.public_rounded;
    return Icons.settings_backup_restore_rounded;
  }

  Color _presetColor(String id) {
    if (id.contains('family') || id.contains('opendns')) {
      return VividPalette.emerald;
    }
    if (id.contains('adguard')) return VividPalette.violet;
    if (id.contains('cloudflare')) return VividPalette.cyan;
    if (id.contains('google')) return VividPalette.electricBlue;
    return VividPalette.amber;
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.controller.snapshot!;
    final s = widget.controller.strings;
    final dns = snap.dns;
    final wan = snap.wan;
    final qos = snap.qos;
    _syncState(snap);

    final validPriorityMac = snap.devices.any(
            (d) => d.mac.toUpperCase() == (_selectedPriorityMac ?? '').toUpperCase())
        ? snap.devices
            .firstWhere((d) =>
                d.mac.toUpperCase() == (_selectedPriorityMac ?? '').toUpperCase())
            .mac
        : null;

    return RefreshIndicator(
      color: VividPalette.crimson,
      onRefresh: () async {
        await widget.controller.refresh();
        if (mounted && widget.controller.snapshot != null) {
          setState(() => _syncState(widget.controller.snapshot!, force: true));
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // 0. QoS & Speed Control Manager Suite
          SectionHeader(
            title: s.qosSectionTitle,
            accent: VividPalette.violet,
            trailing: VividBadge(
              label: qos.enabled ? 'QoS ON • ${qos.schedulerAlgorithm}' : 'QoS OFF',
              color: qos.enabled ? VividPalette.emerald : Colors.grey,
            ),
          ),

          // Master QoS Enable Card
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: qos.enabled
                    ? VividPalette.violet.withValues(alpha: 0.55)
                    : Theme.of(context).dividerColor.withValues(alpha: 0.2),
                width: qos.enabled ? 1.6 : 1,
              ),
            ),
            child: SwitchListTile(
              value: qos.enabled,
              activeThumbColor: VividPalette.violet,
              onChanged: widget.controller.isBusy ? null : _toggleQos,
              secondary: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: VividPalette.violetGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.tune_rounded,
                    color: Colors.white, size: 22),
              ),
              title: Text(
                s.qosEnableTitle,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
              ),
              subtitle: Text(
                s.qosEnableSub,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4 Smart Modes (Gaming / Streaming / Fair Share / Balanced)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome_rounded,
                          color: VividPalette.amber, size: 19),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.qosModesTitle,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _QosModeTile(
                          title: s.qosModeGaming,
                          subtitle: s.qosModeGamingSub,
                          icon: Icons.sports_esports_rounded,
                          color: VividPalette.crimson,
                          selected: qos.activeMode == QosPresetMode.gaming,
                          onTap: widget.controller.isBusy
                              ? null
                              : () => _applyQosMode(QosPresetMode.gaming, snap),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _QosModeTile(
                          title: s.qosModeStreaming,
                          subtitle: s.qosModeStreamingSub,
                          icon: Icons.live_tv_rounded,
                          color: VividPalette.violet,
                          selected: qos.activeMode == QosPresetMode.streaming,
                          onTap: widget.controller.isBusy
                              ? null
                              : () =>
                                  _applyQosMode(QosPresetMode.streaming, snap),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _QosModeTile(
                          title: s.qosModeFair,
                          subtitle: s.qosModeFairSub,
                          icon: Icons.balance_rounded,
                          color: VividPalette.emerald,
                          selected: qos.activeMode == QosPresetMode.fairShare,
                          onTap: widget.controller.isBusy
                              ? null
                              : () =>
                                  _applyQosMode(QosPresetMode.fairShare, snap),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _QosModeTile(
                          title: s.qosModeBalanced,
                          subtitle: s.qosModeBalancedSub,
                          icon: Icons.waves_rounded,
                          color: VividPalette.cyan,
                          selected: qos.activeMode == QosPresetMode.balanced,
                          onTap: widget.controller.isBusy
                              ? null
                              : () =>
                                  _applyQosMode(QosPresetMode.balanced, snap),
                        ),
                      ),
                    ],
                  ),
                  if (snap.devices.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String?>(
                      key: ValueKey('prio_${validPriorityMac ?? "none"}'),
                      initialValue: validPriorityMac,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: s.qosPriorityDevice,
                        prefixIcon: const Icon(Icons.rocket_launch_rounded,
                            color: VividPalette.crimson),
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(s.qosNoPriorityDevice),
                        ),
                        ...snap.devices.map(
                          (d) => DropdownMenuItem<String?>(
                            value: d.mac,
                            child: Text(
                              '${d.displayName} (${d.ip})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                      onChanged: widget.controller.isBusy
                          ? null
                          : (val) => _applyPriorityDevice(val, snap),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Global Network Max Speed Cap Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: VividPalette.amber.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.speed_rounded,
                            color: VividPalette.amber, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.qosGlobalCapTitle,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 14),
                            ),
                            Text(
                              s.qosGlobalCapSub,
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
                      ),
                      Switch(
                        value: _globalCapEnabled,
                        activeThumbColor: VividPalette.amber,
                        onChanged: (v) => setState(() => _globalCapEnabled = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: Text(s.qosUnlimited),
                        selected: !_globalCapEnabled,
                        selectedColor:
                            VividPalette.emerald.withValues(alpha: 0.24),
                        onSelected: (_) =>
                            setState(() => _globalCapEnabled = false),
                      ),
                      for (final p in const [5.0, 10.0, 15.0, 20.0, 30.0, 50.0])
                        ChoiceChip(
                          label: Text('${p.toInt()} Mbps',
                              textDirection: TextDirection.ltr),
                          selected: _globalCapEnabled &&
                              (_globalCapMbps - p).abs() < 0.2,
                          selectedColor:
                              VividPalette.amber.withValues(alpha: 0.24),
                          onSelected: (_) => setState(() {
                            _globalCapEnabled = true;
                            _globalCapMbps = p;
                          }),
                        ),
                    ],
                  ),
                  if (_globalCapEnabled) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Slider(
                            value: _globalCapMbps.clamp(1.0, 100.0),
                            min: 1.0,
                            max: 100.0,
                            divisions: 99,
                            activeColor: VividPalette.amber,
                            onChanged: (v) => setState(
                                () => _globalCapMbps = v.roundToDouble()),
                          ),
                        ),
                        VividBadge(
                          label: '${_globalCapMbps.toInt()} Mbps',
                          color: VividPalette.amber,
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed:
                        widget.controller.isBusy ? null : _applyGlobalCap,
                    style: FilledButton.styleFrom(
                      backgroundColor: VividPalette.amber,
                      foregroundColor: const Color(0xFF281600),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.check_circle_rounded, size: 19),
                    label: Text(
                      s.qosApplyGlobalCap,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (qos.deviceRules.any((r) => r.isCustomized)) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.qosActiveRulesTitle,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    const SizedBox(height: 8),
                    ...qos.deviceRules.where((r) => r.isCustomized).map((rule) {
                      final dev = snap.devices
                          .where((d) =>
                              d.mac.toUpperCase() == rule.mac.toUpperCase())
                          .firstOrNull;
                      final title = dev?.displayName ?? rule.mac;
                      final summaryParts = <String>[
                        if (rule.downloadLimitMbps != null &&
                            rule.downloadLimitMbps! > 0)
                          '↓ ${rule.downloadLimitMbps} Mbps',
                        if (rule.uploadLimitMbps != null &&
                            rule.uploadLimitMbps! > 0)
                          '↑ ${rule.uploadLimitMbps} Mbps',
                        if (rule.priority == DevicePriority.high) s.qosPrioHigh,
                        if (rule.priority == DevicePriority.low) s.qosPrioLow,
                      ];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: Icon(
                          rule.priority == DevicePriority.high
                              ? Icons.rocket_launch_rounded
                              : Icons.speed_rounded,
                          color: rule.priority == DevicePriority.high
                              ? VividPalette.crimson
                              : VividPalette.emerald,
                        ),
                        title: Text(
                          title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                        subtitle: Text(
                          summaryParts.join('  •  '),
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.tune_rounded,
                              color: VividPalette.violet),
                          onPressed: dev == null
                              ? null
                              : () => showDeviceQosSheet(
                                    context: context,
                                    controller: widget.controller,
                                    device: dev,
                                    existingRule: rule,
                                  ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),

          // 1. WAN & PPPoE IP Renewal
          SectionHeader(title: s.wanSectionTitle, accent: VividPalette.cyan),
          VividGradientCard(
            gradient: VividPalette.cyanGradient,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.public_rounded,
                        color: Colors.white, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            wan.ipv4Address.isNotEmpty
                                ? wan.ipv4Address
                                : s.statusOffline,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          if (wan.gateway.isNotEmpty)
                            Text(
                              '${s.gateway}: ${wan.gateway}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.88),
                                fontSize: 12.5,
                              ),
                            ),
                        ],
                      ),
                    ),
                    VividBadge(
                      label: wan.connected ? 'CONNECTED' : 'OFFLINE',
                      color: wan.connected
                          ? VividPalette.emerald
                          : VividPalette.amber,
                      solid: true,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: widget.controller.isBusy
                        ? null
                        : () async {
                            final err = await widget.controller
                                .runAction((c) => c.reconnectPppoe());
                            if (!context.mounted) return;
                            showVividSnack(
                              context,
                              err ?? s.reconnectSuccess,
                              isError: err != null,
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF063259),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.refresh_rounded),
                    label: Text(
                      s.reconnectPppBtn,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // 2. 1-Tap DNS Profiles
          SectionHeader(title: s.dnsTitle, accent: VividPalette.emerald),
          Text(
            s.dnsSub,
            style: TextStyle(
              fontSize: 12.5,
              color:
                  Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
          const SizedBox(height: 12),

          ...DnsPreset.presets.map((preset) {
            final isActive = preset.isDefaultIsp
                ? _useIsp
                : (!_useIsp && _primaryCtrl.text.trim() == preset.primary);
            final color = _presetColor(preset.id);

            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(
                  color: isActive
                      ? color
                      : Theme.of(context).dividerColor.withValues(alpha: 0.2),
                  width: isActive ? 2 : 1,
                ),
              ),
              child: ListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                leading: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(_presetIcon(preset.id), color: color),
                ),
                title: Text(
                  s.isAr ? preset.nameAr : preset.nameEn,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 14),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.isAr ? preset.descAr : preset.descEn,
                      style: const TextStyle(fontSize: 12),
                    ),
                    if (!preset.isDefaultIsp)
                      Text(
                        '${preset.primary}  •  ${preset.secondary}',
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                  ],
                ),
                trailing: isActive
                    ? Icon(Icons.check_circle_rounded, color: color, size: 26)
                    : FilledButton.tonal(
                        onPressed: widget.controller.isBusy
                            ? null
                            : () => _applyDns(
                                  primary: preset.primary,
                                  secondary: preset.secondary,
                                  useIsp: preset.isDefaultIsp,
                                ),
                        style: FilledButton.styleFrom(
                          backgroundColor: color.withValues(alpha: 0.16),
                          foregroundColor: color,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: Text(
                          s.t('تفعيل', 'Apply'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
              ),
            );
          }),
          const SizedBox(height: 12),

          // Custom DNS Form
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.t('إدخال DNS مخصص', 'Custom DNS Servers'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14.5),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _primaryCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: s.primaryDns,
                            hintText: '1.1.1.1',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _secondaryCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: s.secondaryDns,
                            hintText: '1.0.0.1',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: widget.controller.isBusy
                        ? null
                        : () => _applyDns(
                              primary: _primaryCtrl.text.trim(),
                              secondary: _secondaryCtrl.text.trim(),
                              useIsp: _primaryCtrl.text.trim().isEmpty,
                            ),
                    icon: const Icon(Icons.dns_rounded),
                    label: Text(s.applyDnsBtn),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 3. DHCP Info Card
          SectionHeader(title: s.dhcpInfoTitle, accent: VividPalette.violet),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.lan_rounded,
                        color: VividPalette.violet),
                    title: Text(s.routerIpLabel,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: Text(
                      dns.routerLanIp,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: VividPalette.cyan),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.swap_horiz_rounded,
                        color: VividPalette.emerald),
                    title: Text(s.ipPool,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: Text(
                      '${dns.startIp} - ${dns.endIp}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QosModeTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  const _QosModeTile({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.2)
              : color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.28),
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: selected ? 0.9 : 0.18),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    icon,
                    color: selected ? Colors.white : color,
                    size: 19,
                  ),
                ),
                const Spacer(),
                if (selected)
                  Icon(Icons.check_circle_rounded, color: color, size: 19),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 13,
                color: selected ? color : null,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.68),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

