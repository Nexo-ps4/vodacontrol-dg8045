import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import '../widgets/vivid_widgets.dart';

class WifiTab extends StatefulWidget {
  final AppController controller;

  const WifiTab({super.key, required this.controller});

  @override
  State<WifiTab> createState() => _WifiTabState();
}

class _WifiTabState extends State<WifiTab> {
  int _selectedSsidIdx = 0;
  final _ssidCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _obscurePass = true;
  bool _hidden = false;
  bool _isolate = false;
  bool _ssidEnabled = true;
  String _security = 'WPAand11i';

  String _speedRate = 'default';
  int _channel = 0;
  String _width = '20_40';
  int _powerPct = 100;

  String? _loadedId;

  @override
  void dispose() {
    _ssidCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _syncFromNetwork(WifiSsidConfig w, {bool force = false}) {
    if (!force && _loadedId == w.id) return;
    _loadedId = w.id;
    _ssidCtrl.text = w.ssid;
    _passCtrl.text = w.passwordMasked ? '' : w.password;
    _hidden = w.hidden;
    _isolate = w.isolate;
    _ssidEnabled = w.ssidEnabled;
    _security = ['None', '11i', 'WPAand11i'].contains(w.security)
        ? w.security
        : 'WPAand11i';
    _speedRate = SpeedLimitPreset.allValidRates.contains(w.activeSpeedRate)
        ? w.activeSpeedRate
        : 'default';
    _channel = w.channel.clamp(0, 13);
    _width = ['20', '20_40', '40'].contains(w.width) ? w.width : '20_40';
    _powerPct = w.powerPct.clamp(20, 100);
  }

  Future<void> _saveSsid(WifiSsidConfig w) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.updateWifiSsid(
        id: w.id,
        ssid: _ssidCtrl.text.trim(),
        hidden: _hidden,
        security: _security,
        isolate: _isolate,
        newPassword: _passCtrl.text.isEmpty ? null : _passCtrl.text,
        ssidEnabled: _ssidEnabled,
      ),
    );
    if (!mounted) return;
    showVividSnack(context, err ?? s.wifiSavedMsg, isError: err != null);
  }

  Future<void> _applySpeedAndRadio(WifiSsidConfig w) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.updateWifiRadioAndSpeed(
        id: w.id,
        speedRate: _speedRate,
        channel: _channel,
        width: _width,
        powerPct: _powerPct,
      ),
    );
    if (!mounted) return;
    showVividSnack(context, err ?? s.speedAppliedMsg, isError: err != null);
  }

  @override
  Widget build(BuildContext context) {
    final snap = widget.controller.snapshot!;
    final s = widget.controller.strings;
    final networks = snap.wifiNetworks;

    if (networks.isEmpty) {
      return Center(
        child: Text(s.t('لم يتم العثور على إعدادات واي فاي',
            'No Wi-Fi networks reported by router')),
      );
    }

    if (_selectedSsidIdx >= networks.length) _selectedSsidIdx = 0;
    final active = networks[_selectedSsidIdx];
    _syncFromNetwork(active);

    return RefreshIndicator(
      color: VividPalette.crimson,
      onRefresh: () async {
        await widget.controller.refresh();
        final refreshed = widget.controller.snapshot?.wifiNetworks ?? [];
        if (refreshed.isNotEmpty && mounted) {
          setState(() {
            _syncFromNetwork(
              refreshed[_selectedSsidIdx.clamp(0, refreshed.length - 1)],
              force: true,
            );
          });
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // 1. Master Wi-Fi Radio Switch
          VividGradientCard(
            gradient: active.radioEnabled
                ? VividPalette.emeraldGradient
                : VividPalette.amberGradient,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    active.radioEnabled
                        ? Icons.wifi_rounded
                        : Icons.wifi_off_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.wifiMasterTitle,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        s.wifiMasterSub,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.88),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: active.radioEnabled,
                  activeThumbColor: Colors.white,
                  activeTrackColor: Colors.white.withValues(alpha: 0.35),
                  onChanged: widget.controller.isBusy
                      ? null
                      : (v) async {
                          final err = await widget.controller
                              .runAction((c) => c.setWifiRadioEnabled(v));
                          if (!context.mounted) return;
                          showVividSnack(
                            context,
                            err ??
                                (v
                                    ? s.t('تم تشغيل الواي فاي', 'Wi-Fi ON')
                                    : s.t('تم إيقاف الواي فاي', 'Wi-Fi OFF')),
                            isError: err != null,
                          );
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Multi-SSID Selector (if router has Guest / SSID2)
          if (networks.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(networks.length, (i) {
                  final n = networks[i];
                  final selected = i == _selectedSsidIdx;
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        Icons.wifi_rounded,
                        size: 16,
                        color: selected ? VividPalette.crimson : null,
                      ),
                      label: Text(
                          'SSID ${i + 1}: ${n.ssid.isEmpty ? "Guest" : n.ssid}'),
                      selected: selected,
                      selectedColor:
                          VividPalette.crimson.withValues(alpha: 0.22),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: selected ? VividPalette.crimson : null,
                      ),
                      onSelected: (_) {
                        setState(() {
                          _selectedSsidIdx = i;
                          _syncFromNetwork(networks[i], force: true);
                        });
                      },
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 14),
          ],

          // 2. SSID & Password Card
          SectionHeader(title: s.ssidSettings, accent: VividPalette.crimson),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (networks.length > 1)
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: _ssidEnabled,
                      activeTrackColor: VividPalette.emerald,
                      title: Text(
                        s.t('تفعيل هذه الشبكة', 'Enable this SSID'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      onChanged: (v) => setState(() => _ssidEnabled = v),
                    ),
                  TextField(
                    controller: _ssidCtrl,
                    decoration: InputDecoration(
                      labelText: s.ssidName,
                      prefixIcon: const Icon(Icons.wifi_tethering_rounded,
                          color: VividPalette.crimson),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (_security != 'None') ...[
                    TextField(
                      controller: _passCtrl,
                      obscureText: _obscurePass,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: s.wifiPass,
                        hintText: active.passwordMasked
                            ? s.wifiPassMaskedHint
                            : null,
                        prefixIcon: const Icon(Icons.key_rounded,
                            color: VividPalette.cyan),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_passCtrl.text.isNotEmpty)
                              IconButton(
                                tooltip: s.copyPassword,
                                onPressed: () {
                                  Clipboard.setData(
                                      ClipboardData(text: _passCtrl.text));
                                  showVividSnack(context, s.copiedMsg);
                                },
                                icon: const Icon(Icons.copy_rounded, size: 19),
                              ),
                            IconButton(
                              onPressed: () =>
                                  setState(() => _obscurePass = !_obscurePass),
                              icon: Icon(_obscurePass
                                  ? Icons.visibility_rounded
                                  : Icons.visibility_off_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  DropdownButtonFormField<String>(
                    initialValue: _security,
                    decoration: InputDecoration(
                      labelText: s.securityMode,
                      prefixIcon: const Icon(Icons.shield_rounded,
                          color: VividPalette.violet),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'WPAand11i',
                        child: Text(s.t('WPA/WPA2-PSK (موصى به)',
                            'WPA/WPA2-PSK (Recommended)')),
                      ),
                      DropdownMenuItem(
                        value: '11i',
                        child: Text(s.t('WPA2-PSK فقط (أقوى أمان)',
                            'WPA2-PSK Only (Strongest)')),
                      ),
                      DropdownMenuItem(
                        value: 'None',
                        child: Text(
                            s.t('مفتوحة بدون باسورد', 'Open (No Password)')),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _security = v);
                    },
                  ),
                  const SizedBox(height: 8),

                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _hidden,
                    activeTrackColor: VividPalette.crimson,
                    secondary: const Icon(Icons.visibility_off_rounded,
                        color: VividPalette.amber),
                    title: Text(s.hideSsid,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                    onChanged: (v) => setState(() => _hidden = v),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _isolate,
                    activeTrackColor: VividPalette.violet,
                    secondary: const Icon(Icons.security_rounded,
                        color: VividPalette.violet),
                    title: Text(s.apIsolation,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
                    onChanged: (v) => setState(() => _isolate = v),
                  ),
                  const SizedBox(height: 12),

                  FilledButton.icon(
                    onPressed: widget.controller.isBusy
                        ? null
                        : () => _saveSsid(active),
                    icon: const Icon(Icons.save_rounded),
                    label: Text(s.saveWifiBtn),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),

          // 3. Vivid Wi-Fi Speed Limiter (DG8045 Quota Saver)
          SectionHeader(
            title: s.speedLimiterTitle,
            accent: VividPalette.violet,
            trailing: VividBadge(
              label: _speedRate == 'default' ? 'MAX' : '${_speedRate}M',
              color: _speedRate == 'default'
                  ? VividPalette.emerald
                  : VividPalette.violet,
              icon: Icons.speed_rounded,
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.speedLimiterSub,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withValues(alpha: 0.72),
                    ),
                  ),
                  const SizedBox(height: 14),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.75,
                    ),
                    itemCount: SpeedLimitPreset.presets.length,
                    itemBuilder: (ctx, idx) {
                      final p = SpeedLimitPreset.presets[idx];
                      final selected = _speedRate == p.rateKey;
                      final color = p.rateKey == 'default'
                          ? VividPalette.emerald
                          : idx <= 2
                              ? VividPalette.amber
                              : idx <= 4
                                  ? VividPalette.cyan
                                  : VividPalette.violet;

                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => setState(() => _speedRate = p.rateKey),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: selected
                                ? color.withValues(alpha: 0.22)
                                : color.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? color
                                  : color.withValues(alpha: 0.25),
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.isAr ? p.titleAr : p.titleEn,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13.5,
                                        color: selected ? color : null,
                                      ),
                                    ),
                                  ),
                                  if (selected)
                                    Icon(Icons.check_circle_rounded,
                                        size: 16, color: color),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                s.isAr ? p.estSpeedAr : p.estSpeedEn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                ),
                              ),
                              Text(
                                s.isAr ? p.usageAr : p.usageEn,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.62),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),

                  // Exact PHY Rate Dropdown
                  DropdownButtonFormField<String>(
                    initialValue: _speedRate,
                    decoration: InputDecoration(
                      labelText: s.customRateLabel,
                      prefixIcon: const Icon(Icons.tune_rounded,
                          color: VividPalette.violet),
                    ),
                    items: SpeedLimitPreset.allValidRates.map((rate) {
                      return DropdownMenuItem(
                        value: rate,
                        child: Text(rate == 'default'
                            ? s.t('السرعة الكاملة (Auto / 802.11n)',
                                'Full Speed (Auto / 802.11n)')
                            : '$rate Mbps (802.11b/g)'),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _speedRate = v);
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // 4. Radio Power & Channel Card
          SectionHeader(title: s.radioAdvancedTitle, accent: VividPalette.cyan),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(s.txPower,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      VividBadge(
                        label: '$_powerPct%',
                        color: VividPalette.cyan,
                      ),
                    ],
                  ),
                  Slider(
                    value: _powerPct.toDouble(),
                    min: 20,
                    max: 100,
                    divisions: 4,
                    activeColor: VividPalette.cyan,
                    label: '$_powerPct%',
                    onChanged: (v) => setState(() => _powerPct = v.round()),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _channel,
                          decoration: InputDecoration(labelText: s.channelLabel),
                          items: [
                            DropdownMenuItem(
                                value: 0, child: Text(s.channelAuto)),
                            ...List.generate(
                              13,
                              (i) => DropdownMenuItem(
                                  value: i + 1, child: Text('CH ${i + 1}')),
                            ),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _channel = v);
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: _width,
                          decoration: InputDecoration(labelText: s.channelWidth),
                          items: const [
                            DropdownMenuItem(value: '20', child: Text('20 MHz')),
                            DropdownMenuItem(
                                value: '20_40', child: Text('20/40 MHz')),
                            DropdownMenuItem(value: '40', child: Text('40 MHz')),
                          ],
                          onChanged: (v) {
                            if (v != null) setState(() => _width = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      gradient: VividPalette.violetGradient,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ElevatedButton.icon(
                      onPressed: widget.controller.isBusy
                          ? null
                          : () => _applySpeedAndRadio(active),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: const Icon(Icons.bolt_rounded),
                      label: Text(
                        s.applySpeedRadioBtn,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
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
