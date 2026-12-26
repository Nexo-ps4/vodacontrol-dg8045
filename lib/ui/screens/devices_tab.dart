import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import '../widgets/device_qos_sheet.dart';
import '../widgets/vivid_widgets.dart';
import 'parental_controls_screen.dart';

enum _DeviceFilter { all, online, blocked, wifi, lan }

enum _DeviceSort { standard, usage, newest }

class DevicesTab extends StatefulWidget {
  final AppController controller;

  const DevicesTab({super.key, required this.controller});

  @override
  State<DevicesTab> createState() => _DevicesTabState();
}

class _DevicesTabState extends State<DevicesTab> {
  final _searchCtrl = TextEditingController();
  _DeviceFilter _filter = _DeviceFilter.all;
  _DeviceSort _sort = _DeviceSort.standard;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  IconData _iconForDevice(ConnectedDevice d) {
    final n = d.hostname.toLowerCase();
    if (d.band == 'lan') {
      if (n.contains('playstation') || n.contains('ps4') || n.contains('ps5') || n.contains('xbox')) {
        return Icons.sports_esports_rounded;
      }
      return Icons.computer_rounded;
    }
    if (n.contains('tv') || n.contains('chromecast') || n.contains('roku')) {
      return Icons.tv_rounded;
    }
    if (n.contains('laptop') || n.contains('macbook') || n.contains('desktop') || n.contains('pc')) {
      return Icons.laptop_mac_rounded;
    }
    if (n.contains('ipad') || n.contains('tab')) {
      return Icons.tablet_mac_rounded;
    }
    return Icons.smartphone_rounded;
  }

  Future<void> _toggleBlock(ConnectedDevice device) async {
    final s = widget.controller.strings;
    final willBlock = !device.blocked;
    final err = await widget.controller.runAction(
      (c) => c.setDeviceBlocked(device.mac, willBlock),
    );
    if (!mounted) return;
    showVividSnack(
      context,
      err ?? (willBlock ? s.deviceBlockedMsg : s.deviceUnblockedMsg),
      isError: err != null,
    );
  }

  Future<void> _openScheduleDialog(ConnectedDevice device) async {
    final s = widget.controller.strings;
    TimeOfDay fromTime = const TimeOfDay(hour: 8, minute: 0);
    TimeOfDay toTime = const TimeOfDay(hour: 22, minute: 0);

    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    final result = await showDialog<({String from, String to})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(s.scheduleTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(device.displayName,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, color: VividPalette.cyan)),
              const SizedBox(height: 8),
              Text(s.scheduleDesc, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                            context: ctx, initialTime: fromTime);
                        if (picked != null) setLocal(() => fromTime = picked);
                      },
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text('${s.fromTime}\n${fmt(fromTime)}',
                          textAlign: TextAlign.center),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showTimePicker(
                            context: ctx, initialTime: toTime);
                        if (picked != null) setLocal(() => toTime = picked);
                      },
                      icon: const Icon(Icons.schedule_rounded, size: 18),
                      label: Text('${s.toTime}\n${fmt(toTime)}',
                          textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () =>
                    Navigator.pop(ctx, (from: '04:00', to: '04:01')),
                icon: const Icon(Icons.block_rounded, color: VividPalette.rose),
                label: Text(
                  s.block247,
                  style: const TextStyle(
                      color: VividPalette.rose, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(ctx, (from: fmt(fromTime), to: fmt(toTime))),
              child: Text(s.applySchedule),
            ),
          ],
        ),
      ),
    );

    if (result == null || !mounted) return;
    final err = await widget.controller.runAction(
      (c) => c.setDeviceBlocked(
        device.mac,
        true,
        allowedFrom: result.from,
        allowedTo: result.to,
      ),
    );
    if (!mounted) return;
    showVividSnack(
      context,
      err ?? s.deviceBlockedMsg,
      isError: err != null,
    );
  }

  Future<void> _openManualMacDialog() async {
    final s = widget.controller.strings;
    final macCtrl = TextEditingController();
    final mac = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.manualBlock),
        content: TextField(
          controller: macCtrl,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: s.enterMacLabel,
            prefixIcon: const Icon(Icons.fingerprint_rounded),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, macCtrl.text.trim()),
            child: Text(s.blockDevice),
          ),
        ],
      ),
    );
    macCtrl.dispose();
    if (mac == null || mac.isEmpty || !mounted) return;

    final cleanHex = mac.replaceAll(RegExp(r'[^0-9a-fA-F]'), '');
    if (cleanHex.length != 12) {
      showVividSnack(
        context,
        s.t('صيغة عنوان MAC غير صحيحة (يجب أن يكون 12 خانة)',
            'Invalid MAC address format (must be 12 hex characters)'),
        isError: true,
      );
      return;
    }

    final err = await widget.controller.runAction(
      (c) => c.setDeviceBlocked(mac, true),
    );
    if (!mounted) return;
    showVividSnack(
      context,
      err ?? s.deviceBlockedMsg,
      isError: err != null,
    );
  }

  Future<void> _setBandPreference(
    ConnectedDevice device,
    DeviceBandPreference pref,
  ) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.setDeviceBandPreference(
        device.mac,
        pref,
        hostname: device.displayName,
      ),
    );
    if (!mounted) return;
    showVividSnack(
      context,
      err ?? s.deviceBandUpdatedMsg(pref),
      isError: err != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.controller.snapshot!;
    final s = widget.controller.strings;
    final query = _searchCtrl.text.trim().toLowerCase();

    final filtered = snap.devices.where((d) {
      switch (_filter) {
        case _DeviceFilter.online:
          if (!d.online) return false;
        case _DeviceFilter.blocked:
          if (!d.blocked) return false;
        case _DeviceFilter.wifi:
          if (d.band == 'lan') return false;
        case _DeviceFilter.lan:
          if (d.band != 'lan') return false;
        case _DeviceFilter.all:
          break;
      }
      if (query.isEmpty) return true;
      return d.displayName.toLowerCase().contains(query) ||
          d.ip.toLowerCase().contains(query) ||
          d.mac.toLowerCase().contains(query);
    }).toList();

    if (_sort == _DeviceSort.usage) {
      filtered.sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
    } else if (_sort == _DeviceSort.newest) {
      filtered.sort((a, b) {
        final ta = a.firstSeen?.millisecondsSinceEpoch ?? 0;
        final tb = b.firstSeen?.millisecondsSinceEpoch ?? 0;
        return tb.compareTo(ta);
      });
    } else {
      filtered.sort((a, b) {
        if (a.isNewDevice != b.isNewDevice) return a.isNewDevice ? -1 : 1;
        return 0;
      });
    }

    final newDevices = widget.controller.unacknowledgedNewDevices;

    return RefreshIndicator(
      color: VividPalette.crimson,
      onRefresh: () async => widget.controller.refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // 0. Vivid New Device Intruder Alert Banner
          if (newDevices.isNotEmpty) ...[
            VividGradientCard(
              gradient: VividPalette.heroGradient,
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.notifications_active_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.intruderAlarmTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 13.5,
                          ),
                        ),
                        Text(
                          newDevices.map((d) => d.displayName).join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: widget.controller.acknowledgeAllNewDevices,
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.22),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                    ),
                    child: Text(
                      s.trustAllBtn,
                      style: const TextStyle(
                          fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Top Summary Strip + Manual Block Button
          Row(
            children: [
              Expanded(
                child: _CountBanner(
                  label: s.filterOnline,
                  count: snap.onlineCount,
                  color: VividPalette.emerald,
                  icon: Icons.wifi_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CountBanner(
                  label: s.filterBlocked,
                  count: snap.blockedCount,
                  color: VividPalette.rose,
                  icon: Icons.block_rounded,
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                onPressed: _openManualMacDialog,
                style: FilledButton.styleFrom(
                  backgroundColor: VividPalette.violet.withValues(alpha: 0.18),
                  foregroundColor: VividPalette.violet,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18)),
                ),
                icon: const Icon(Icons.add_moderator_rounded, size: 20),
                label: Text(
                  s.manualBlock,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Parental Controls Quick Launcher Card
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: VividPalette.violet.withValues(alpha: 0.45),
              ),
            ),
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              leading: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: VividPalette.violetGradient,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(Icons.family_restroom_rounded,
                    color: Colors.white, size: 22),
              ),
              title: Text(
                s.parentalTitle,
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
              ),
              subtitle: Text(
                s.parentalSubtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5),
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VividBadge(
                    label: '${snap.parentalControls.activeRulesCount}',
                    color: VividPalette.crimson,
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      ParentalControlsScreen(controller: widget.controller),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Top Data Consumers & Live Speed Monitor Card
          _TopConsumersCard(
            devices: snap.devices,
            controller: widget.controller,
          ),
          const SizedBox(height: 14),

          // Search Field
          TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: s.searchDevices,
              prefixIcon:
                  const Icon(Icons.search_rounded, color: VividPalette.cyan),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded),
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 12),

          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipItem(
                  label: '${s.filterAll} (${snap.devices.length})',
                  selected: _filter == _DeviceFilter.all,
                  color: VividPalette.crimson,
                  onTap: () => setState(() => _filter = _DeviceFilter.all),
                ),
                _FilterChipItem(
                  label: '${s.filterOnline} (${snap.onlineCount})',
                  selected: _filter == _DeviceFilter.online,
                  color: VividPalette.emerald,
                  onTap: () => setState(() => _filter = _DeviceFilter.online),
                ),
                _FilterChipItem(
                  label: '${s.filterBlocked} (${snap.blockedCount})',
                  selected: _filter == _DeviceFilter.blocked,
                  color: VividPalette.rose,
                  onTap: () => setState(() => _filter = _DeviceFilter.blocked),
                ),
                _FilterChipItem(
                  label: s.filterWifi,
                  selected: _filter == _DeviceFilter.wifi,
                  color: VividPalette.cyan,
                  onTap: () => setState(() => _filter = _DeviceFilter.wifi),
                ),
                _FilterChipItem(
                  label: s.filterLan,
                  selected: _filter == _DeviceFilter.lan,
                  color: VividPalette.violet,
                  onTap: () => setState(() => _filter = _DeviceFilter.lan),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Sort Chips (Default / Top Usage / Newest Added)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChipItem(
                  label: s.sortDefault,
                  selected: _sort == _DeviceSort.standard,
                  color: VividPalette.cyan,
                  onTap: () => setState(() => _sort = _DeviceSort.standard),
                ),
                _FilterChipItem(
                  label: s.sortByUsage,
                  selected: _sort == _DeviceSort.usage,
                  color: VividPalette.amber,
                  onTap: () => setState(() => _sort = _DeviceSort.usage),
                ),
                _FilterChipItem(
                  label: s.sortByNewest,
                  selected: _sort == _DeviceSort.newest,
                  color: VividPalette.violet,
                  onTap: () => setState(() => _sort = _DeviceSort.newest),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(Icons.devices_other_rounded,
                      size: 54, color: Colors.grey.withValues(alpha: 0.45)),
                  const SizedBox(height: 10),
                  Text(
                    s.noDevicesFound,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            )
          else
            ...filtered.map((device) {
              final qosRule = snap.qos.ruleForMac(device.mac);
              return _DeviceCard(
                device: device,
                qosRule: qosRule,
                icon: _iconForDevice(device),
                controller: widget.controller,
                showBandLock: snap.has5Ghz && device.band != 'lan',
                onToggleBlock: () => _toggleBlock(device),
                onSchedule: () => _openScheduleDialog(device),
                onSpeedPriority: () => showDeviceQosSheet(
                  context: context,
                  controller: widget.controller,
                  device: device,
                  existingRule: qosRule,
                ),
                onSelectBand: (pref) => _setBandPreference(device, pref),
                onTrustNew: () =>
                    widget.controller.acknowledgeDevice(device.mac),
                onCopyMac: () {
                  Clipboard.setData(ClipboardData(text: device.mac));
                  showVividSnack(context, '${s.copiedMsg}: ${device.mac}');
                },
              );
            }),
        ],
      ),
    );
  }
}

class _CountBanner extends StatelessWidget {
  final String label;
  final int count;
  final Color color;
  final IconData icon;

  const _CountBanner({
    required this.label,
    required this.count,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.40)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count',
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.w900,
                      fontSize: 17,
                    )),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipItem extends StatelessWidget {
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  const _FilterChipItem({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        selectedColor: color.withValues(alpha: 0.24),
        side: BorderSide(
          color: selected ? color : Colors.grey.withValues(alpha: 0.25),
        ),
        labelStyle: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 12.5,
          color: selected ? color : null,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  final ConnectedDevice device;
  final DeviceQosRule? qosRule;
  final IconData icon;
  final AppController controller;
  final bool showBandLock;
  final VoidCallback onToggleBlock;
  final VoidCallback onSchedule;
  final VoidCallback onSpeedPriority;
  final ValueChanged<DeviceBandPreference> onSelectBand;
  final VoidCallback onTrustNew;
  final VoidCallback onCopyMac;

  const _DeviceCard({
    required this.device,
    required this.qosRule,
    required this.icon,
    required this.controller,
    required this.showBandLock,
    required this.onToggleBlock,
    required this.onSchedule,
    required this.onSpeedPriority,
    required this.onSelectBand,
    required this.onTrustNew,
    required this.onCopyMac,
  });

  @override
  Widget build(BuildContext context) {
    final s = controller.strings;
    final accent = device.isNewDevice
        ? VividPalette.crimson
        : device.blocked
            ? VividPalette.rose
            : device.online
                ? VividPalette.emerald
                : Colors.grey;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: device.isNewDevice
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: const BorderSide(color: VividPalette.crimson, width: 1.6),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: accent.withValues(alpha: 0.4)),
                  ),
                  child: Icon(icon, color: accent, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              device.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (device.isNewDevice) ...[
                            const SizedBox(width: 6),
                            VividBadge(
                              label: s.newBadge,
                              color: VividPalette.crimson,
                              icon: Icons.notifications_active_rounded,
                            ),
                          ],
                          const SizedBox(width: 6),
                          SignalBars(
                            bars: device.signalBars,
                            isLan: device.band == 'lan',
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (device.ip.isNotEmpty && device.ip != '-')
                            Text(
                              device.ip,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: VividPalette.cyan,
                              ),
                            ),
                          InkWell(
                            onTap: onCopyMac,
                            child: Text(
                              device.mac,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontFamily: 'monospace',
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.65),
                              ),
                            ),
                          ),
                          if (device.rssiDbm != null)
                            Text(
                              '${device.rssiDbm} dBm',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurface
                                    .withValues(alpha: 0.55),
                              ),
                            ),
                        ],
                      ),
                      if (device.firstSeen != null) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 11.5,
                              color: device.isNewDevice
                                  ? VividPalette.amber
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.55),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                '${s.firstSeenLabel}: ${ConnectedDevice.formatDateTime(device.firstSeen!)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: device.isNewDevice
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  color: device.isNewDevice
                                      ? VividPalette.amber
                                      : Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.62),
                                ),
                              ),
                            ),
                            if (device.isNewDevice)
                              InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: onTrustNew,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: VividPalette.emerald
                                        .withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                        color: VividPalette.emerald
                                            .withValues(alpha: 0.5)),
                                  ),
                                  child: Text(
                                    s.trustDeviceBtn,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: VividPalette.emerald,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (device.hasTrafficStats) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: VividPalette.amber.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: VividPalette.amber.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.data_usage_rounded,
                        size: 15, color: VividPalette.amber),
                    const SizedBox(width: 6),
                    Text(
                      '↓ ${ConnectedDevice.formatBytes(device.downloadBytes ?? 0)}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: VividPalette.emerald,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '↑ ${ConnectedDevice.formatBytes(device.uploadBytes ?? 0)}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: VividPalette.cyan,
                      ),
                    ),
                    const Spacer(),
                    if ((device.liveKbps ?? 0) > 0.1)
                      VividBadge(
                        label: ConnectedDevice.formatLiveRate(device.liveKbps!),
                        color: VividPalette.amber,
                        icon: Icons.bolt_rounded,
                      ),
                  ],
                ),
              ),
            ],
            if (qosRule != null && qosRule!.isCustomized) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (qosRule!.priority == DevicePriority.high)
                    VividBadge(
                      label: s.qosPrioHigh,
                      color: VividPalette.crimson,
                      icon: Icons.rocket_launch_rounded,
                    ),
                  if (qosRule!.priority == DevicePriority.low)
                    VividBadge(
                      label: s.qosPrioLow,
                      color: VividPalette.amber,
                      icon: Icons.south_rounded,
                    ),
                  if (qosRule!.downloadLimitMbps != null &&
                      qosRule!.downloadLimitMbps! > 0)
                    VividBadge(
                      label:
                          '↓ ${qosRule!.downloadLimitMbps!.toStringAsFixed(qosRule!.downloadLimitMbps == qosRule!.downloadLimitMbps!.roundToDouble() ? 0 : 1)} Mbps',
                      color: VividPalette.emerald,
                      icon: Icons.speed_rounded,
                    ),
                  if (qosRule!.uploadLimitMbps != null &&
                      qosRule!.uploadLimitMbps! > 0)
                    VividBadge(
                      label:
                          '↑ ${qosRule!.uploadLimitMbps!.toStringAsFixed(qosRule!.uploadLimitMbps == qosRule!.uploadLimitMbps!.roundToDouble() ? 0 : 1)} Mbps',
                      color: VividPalette.cyan,
                      icon: Icons.upload_rounded,
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                VividBadge(
                  label: device.blocked
                      ? (device.blockSchedule != null
                          ? '${s.allowedWindow}: ${device.blockSchedule}'
                          : s.filterBlocked)
                      : device.online
                          ? (device.band == 'lan'
                              ? 'LAN'
                              : '${device.band} GHz')
                          : s.t('غير متصل', 'Offline'),
                  color: device.blocked
                      ? VividPalette.rose
                      : device.online
                          ? VividPalette.cyan
                          : Colors.grey,
                ),
                OutlinedButton.icon(
                  onPressed: controller.isBusy ? null : onSpeedPriority,
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    side: BorderSide(
                        color: VividPalette.amber.withValues(alpha: 0.65)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.speed_rounded,
                      size: 16, color: VividPalette.amber),
                  label: Text(
                    s.qosDeviceSpeedBtn,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: VividPalette.amber,
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: controller.isBusy ? null : onSchedule,
                  style: OutlinedButton.styleFrom(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    side: BorderSide(
                        color: VividPalette.violet.withValues(alpha: 0.5)),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.schedule_rounded,
                      size: 16, color: VividPalette.violet),
                  label: Text(
                    s.scheduleAccess,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: VividPalette.violet,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: controller.isBusy ? null : onToggleBlock,
                  style: FilledButton.styleFrom(
                    backgroundColor: device.blocked
                        ? VividPalette.emerald
                        : VividPalette.rose,
                    foregroundColor: device.blocked
                        ? const Color(0xFF042614)
                        : Colors.white,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: Icon(
                    device.blocked
                        ? Icons.lock_open_rounded
                        : Icons.block_rounded,
                    size: 16,
                  ),
                  label: Text(
                    device.blocked ? s.unblockDevice : s.blockDevice,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            if (showBandLock && !device.blocked) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: VividPalette.cyan.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: VividPalette.cyan.withValues(alpha: 0.22)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.cell_tower_rounded,
                            size: 14, color: VividPalette.cyan),
                        const SizedBox(width: 6),
                        Text(
                          s.deviceBandLockTitle,
                          style: const TextStyle(
                              fontSize: 11.5, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _DeviceBandPill(
                            label: s.deviceBandOnly24,
                            color: VividPalette.emerald,
                            selected: device.bandPreference ==
                                DeviceBandPreference.only24,
                            onTap: controller.isBusy
                                ? null
                                : () =>
                                    onSelectBand(DeviceBandPreference.only24),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _DeviceBandPill(
                            label: s.deviceBandBoth,
                            color: VividPalette.cyan,
                            selected: device.bandPreference ==
                                DeviceBandPreference.auto,
                            onTap: controller.isBusy
                                ? null
                                : () => onSelectBand(DeviceBandPreference.auto),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: _DeviceBandPill(
                            label: s.deviceBandOnly5,
                            color: VividPalette.violet,
                            selected: device.bandPreference ==
                                DeviceBandPreference.only5,
                            onTap: controller.isBusy
                                ? null
                                : () =>
                                    onSelectBand(DeviceBandPreference.only5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DeviceBandPill extends StatelessWidget {
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  const _DeviceBandPill({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.24) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color : color.withValues(alpha: 0.30),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
            color: selected ? color : null,
          ),
        ),
      ),
    );
  }
}

class _TopConsumersCard extends StatelessWidget {
  final List<ConnectedDevice> devices;
  final AppController controller;

  const _TopConsumersCard({
    required this.devices,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    final s = controller.strings;
    final withStats = devices.where((d) => d.hasTrafficStats && d.totalBytes > 0).toList()
      ..sort((a, b) => b.totalBytes.compareTo(a.totalBytes));
    final top = withStats.take(4).toList();
    final totalAll =
        withStats.fold<int>(0, (sum, d) => sum + d.totalBytes);
    final isLive = controller.liveMonitorEnabled;

    const barColors = [
      VividPalette.crimson,
      VividPalette.amber,
      VividPalette.cyan,
      VividPalette.violet,
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.leaderboard_rounded,
                    color: VividPalette.amber, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.topConsumersTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 14.5,
                    ),
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: controller.toggleLiveMonitor,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: (isLive ? VividPalette.emerald : VividPalette.cyan)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color:
                            (isLive ? VividPalette.emerald : VividPalette.cyan)
                                .withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isLive
                              ? Icons.sensors_rounded
                              : Icons.play_arrow_rounded,
                          size: 14,
                          color: isLive
                              ? VividPalette.emerald
                              : VividPalette.cyan,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isLive ? s.liveMonitorActive : s.liveMonitorBtn,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: isLive
                                ? VividPalette.emerald
                                : VividPalette.cyan,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (top.isEmpty)
              Text(
                s.usageNoteSingleBand,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context)
                      .colorScheme
                      .onSurface
                      .withValues(alpha: 0.68),
                ),
              )
            else
              ...List.generate(top.length, (i) {
                final d = top[i];
                final color = barColors[i % barColors.length];
                final pct = totalAll > 0 ? (d.totalBytes / totalAll) : 0.0;
                return Padding(
                  padding: EdgeInsets.only(bottom: i == top.length - 1 ? 0 : 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text(
                            '#${i + 1}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: color,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              d.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          if ((d.liveKbps ?? 0) > 0.1) ...[
                            Text(
                              '⚡ ${ConnectedDevice.formatLiveRate(d.liveKbps!)}',
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: VividPalette.amber,
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            ConnectedDevice.formatBytes(d.totalBytes),
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: pct.clamp(0.05, 1.0),
                          minHeight: 6,
                          backgroundColor: color.withValues(alpha: 0.14),
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
