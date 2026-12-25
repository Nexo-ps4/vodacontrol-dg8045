import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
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

  @override
  void dispose() {
    _primaryCtrl.dispose();
    _secondaryCtrl.dispose();
    super.dispose();
  }

  void _syncDns(DnsConfig dns, {bool force = false}) {
    if (!force && _synced) return;
    _synced = true;
    _primaryCtrl.text = dns.primaryDns;
    _secondaryCtrl.text = dns.secondaryDns;
    _useIsp = dns.primaryDns.isEmpty;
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
    _syncDns(dns);

    return RefreshIndicator(
      color: VividPalette.crimson,
      onRefresh: () async {
        await widget.controller.refresh();
        if (mounted && widget.controller.snapshot != null) {
          setState(() => _syncDns(widget.controller.snapshot!.dns, force: true));
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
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
