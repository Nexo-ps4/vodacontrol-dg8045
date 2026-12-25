import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import '../widgets/vivid_widgets.dart';

enum _DeviceFilter { all, online, blocked, wifi, lan }

class DevicesTab extends StatefulWidget {
  final AppController controller;

  const DevicesTab({super.key, required this.controller});

  @override
  State<DevicesTab> createState() => _DevicesTabState();
}

class _DevicesTabState extends State<DevicesTab> {
  final _searchCtrl = TextEditingController();
  _DeviceFilter _filter = _DeviceFilter.all;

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

    return RefreshIndicator(
      color: VividPalette.crimson,
      onRefresh: () async => widget.controller.refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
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
            ...filtered.map((device) => _DeviceCard(
                  device: device,
                  icon: _iconForDevice(device),
                  controller: widget.controller,
                  showBandLock: snap.has5Ghz && device.band != 'lan',
                  onToggleBlock: () => _toggleBlock(device),
                  onSchedule: () => _openScheduleDialog(device),
                  onSelectBand: (pref) => _setBandPreference(device, pref),
                  onCopyMac: () {
                    Clipboard.setData(ClipboardData(text: device.mac));
                    showVividSnack(context, '${s.copiedMsg}: ${device.mac}');
                  },
                )),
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
  final IconData icon;
  final AppController controller;
  final bool showBandLock;
  final VoidCallback onToggleBlock;
  final VoidCallback onSchedule;
  final ValueChanged<DeviceBandPreference> onSelectBand;
  final VoidCallback onCopyMac;

  const _DeviceCard({
    required this.device,
    required this.icon,
    required this.controller,
    required this.showBandLock,
    required this.onToggleBlock,
    required this.onSchedule,
    required this.onSelectBand,
    required this.onCopyMac,
  });

  @override
  Widget build(BuildContext context) {
    final s = controller.strings;
    final accent = device.blocked
        ? VividPalette.rose
        : device.online
            ? VividPalette.emerald
            : Colors.grey;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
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
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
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
                const Spacer(),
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
                const SizedBox(width: 8),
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
