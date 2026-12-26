import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import 'vivid_widgets.dart';

/// Opens a vivid modal bottom sheet to configure a specific device's
/// Download speed limit, Upload speed limit, and Network Priority (High/Normal/Low).
Future<void> showDeviceQosSheet({
  required BuildContext context,
  required AppController controller,
  required ConnectedDevice device,
  DeviceQosRule? existingRule,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _DeviceQosSheetBody(
      controller: controller,
      device: device,
      existingRule: existingRule,
    ),
  );
}

class _DeviceQosSheetBody extends StatefulWidget {
  final AppController controller;
  final ConnectedDevice device;
  final DeviceQosRule? existingRule;

  const _DeviceQosSheetBody({
    required this.controller,
    required this.device,
    required this.existingRule,
  });

  @override
  State<_DeviceQosSheetBody> createState() => _DeviceQosSheetBodyState();
}

class _DeviceQosSheetBodyState extends State<_DeviceQosSheetBody> {
  late bool _dlLimited;
  late double _dlMbps;
  late bool _ulLimited;
  late double _ulMbps;
  late DevicePriority _priority;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final r = widget.existingRule;
    _dlLimited = r?.downloadLimitMbps != null && r!.downloadLimitMbps! > 0;
    _dlMbps = _dlLimited ? r!.downloadLimitMbps!.clamp(0.5, 100.0) : 5.0;
    _ulLimited = r?.uploadLimitMbps != null && r!.uploadLimitMbps! > 0;
    _ulMbps = _ulLimited ? r!.uploadLimitMbps!.clamp(0.5, 30.0) : 2.0;
    _priority = r?.priority ?? DevicePriority.normal;
  }

  Future<void> _save({bool resetAll = false}) async {
    setState(() => _saving = true);
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.setDeviceQos(
        mac: widget.device.mac,
        downloadMbps: resetAll || !_dlLimited ? null : _dlMbps,
        uploadMbps: resetAll || !_ulLimited ? null : _ulMbps,
        priority: resetAll ? DevicePriority.normal : _priority,
        hostname: widget.device.displayName,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop();
    showVividSnack(
      context,
      err ?? s.qosSavedMsg,
      isError: err != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.strings;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? VividPalette.darkCard : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(
          color: VividPalette.violet.withValues(alpha: 0.35),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: VividPalette.violetGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.speed_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.qosDeviceDialogTitle,
                        style: const TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${widget.device.displayName} • ${widget.device.ip}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.68),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // 1. Download Limit
            _SpeedLimitEditor(
              title: s.qosDownloadLimit,
              icon: Icons.download_rounded,
              color: VividPalette.emerald,
              limited: _dlLimited,
              valueMbps: _dlMbps,
              minMbps: 0.5,
              maxMbps: 100.0,
              presets: const [1.0, 2.0, 5.0, 10.0, 20.0, 30.0],
              unlimitedLabel: s.qosUnlimited,
              onToggleLimited: (v) => setState(() => _dlLimited = v),
              onChanged: (v) => setState(() {
                _dlLimited = true;
                _dlMbps = double.parse(v.toStringAsFixed(1));
              }),
            ),
            const SizedBox(height: 14),

            // 2. Upload Limit
            _SpeedLimitEditor(
              title: s.qosUploadLimit,
              icon: Icons.upload_rounded,
              color: VividPalette.cyan,
              limited: _ulLimited,
              valueMbps: _ulMbps,
              minMbps: 0.5,
              maxMbps: 30.0,
              presets: const [0.5, 1.0, 2.0, 5.0, 10.0],
              unlimitedLabel: s.qosUnlimited,
              onToggleLimited: (v) => setState(() => _ulLimited = v),
              onChanged: (v) => setState(() {
                _ulLimited = true;
                _ulMbps = double.parse(v.toStringAsFixed(1));
              }),
            ),
            const SizedBox(height: 16),

            // 3. Device Priority
            Text(
              s.qosDevicePriorityLabel,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _PriorityPill(
                    label: s.qosPrioHigh,
                    icon: Icons.rocket_launch_rounded,
                    color: VividPalette.crimson,
                    selected: _priority == DevicePriority.high,
                    onTap: () =>
                        setState(() => _priority = DevicePriority.high),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PriorityPill(
                    label: s.qosPrioNormal,
                    icon: Icons.balance_rounded,
                    color: VividPalette.cyan,
                    selected: _priority == DevicePriority.normal,
                    onTap: () =>
                        setState(() => _priority = DevicePriority.normal),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PriorityPill(
                    label: s.qosPrioLow,
                    icon: Icons.south_rounded,
                    color: VividPalette.amber,
                    selected: _priority == DevicePriority.low,
                    onTap: () => setState(() => _priority = DevicePriority.low),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            Row(
              children: [
                if (widget.existingRule?.isCustomized == true) ...[
                  OutlinedButton.icon(
                    onPressed: _saving ? null : () => _save(resetAll: true),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 13),
                      side: BorderSide(
                          color: VividPalette.rose.withValues(alpha: 0.6)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.restart_alt_rounded,
                        size: 18, color: VividPalette.rose),
                    label: Text(
                      s.qosClearDeviceLimits,
                      style: const TextStyle(
                        color: VividPalette.rose,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _saving ? null : () => _save(),
                    style: FilledButton.styleFrom(
                      backgroundColor: VividPalette.violet,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_rounded),
                    label: Text(
                      s.save,
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedLimitEditor extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color color;
  final bool limited;
  final double valueMbps;
  final double minMbps;
  final double maxMbps;
  final List<double> presets;
  final String unlimitedLabel;
  final ValueChanged<bool> onToggleLimited;
  final ValueChanged<double> onChanged;

  const _SpeedLimitEditor({
    required this.title,
    required this.icon,
    required this.color,
    required this.limited,
    required this.valueMbps,
    required this.minMbps,
    required this.maxMbps,
    required this.presets,
    required this.unlimitedLabel,
    required this.onToggleLimited,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              VividBadge(
                label: limited
                    ? '${valueMbps.toStringAsFixed(valueMbps == valueMbps.roundToDouble() ? 0 : 1)} Mbps'
                    : unlimitedLabel,
                color: limited ? color : Colors.grey,
              ),
              const SizedBox(width: 6),
              Switch(
                value: limited,
                activeThumbColor: color,
                onChanged: onToggleLimited,
              ),
            ],
          ),
          if (limited) ...[
            Slider(
              value: valueMbps.clamp(minMbps, maxMbps),
              min: minMbps,
              max: maxMbps,
              divisions: ((maxMbps - minMbps) * 2).round(),
              activeColor: color,
              onChanged: onChanged,
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: presets.map((p) {
                final selected = (valueMbps - p).abs() < 0.05;
                final label =
                    '${p == p.roundToDouble() ? p.toInt() : p} Mbps';
                return ChoiceChip(
                  label: Text(label, textDirection: TextDirection.ltr),
                  selected: selected,
                  selectedColor: color.withValues(alpha: 0.25),
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? color : null,
                  ),
                  onSelected: (_) => onChanged(p),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

class _PriorityPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  const _PriorityPill({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
        decoration: BoxDecoration(
          color: selected
              ? color.withValues(alpha: 0.22)
              : Colors.grey.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : Colors.grey.withValues(alpha: 0.25),
            width: selected ? 1.8 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? color : Colors.grey, size: 19),
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: selected ? color : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
