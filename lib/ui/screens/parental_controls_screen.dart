import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import '../widgets/vivid_widgets.dart';

class ParentalControlsScreen extends StatefulWidget {
  final AppController controller;

  const ParentalControlsScreen({super.key, required this.controller});

  @override
  State<ParentalControlsScreen> createState() => _ParentalControlsScreenState();
}

class _ParentalControlsScreenState extends State<ParentalControlsScreen> {
  final _urlCtrl = TextEditingController();

  static const _quickSites = <(String label, String domain, Color color)>[
    ('TikTok', 'tiktok.com', VividPalette.crimson),
    ('YouTube', 'youtube.com', VividPalette.rose),
    ('Facebook', 'facebook.com', VividPalette.electricBlue),
    ('Instagram', 'instagram.com', VividPalette.violet),
    ('Snapchat', 'snapchat.com', VividPalette.amber),
    ('Roblox', 'roblox.com', VividPalette.cyan),
  ];

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _applyFamilyDns(String primary, String secondary,
      {bool useIsp = false}) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.updateDns(
        primaryDns: primary,
        secondaryDns: secondary,
        useIspDefault: useIsp,
      ),
    );
    if (!mounted) return;
    showVividSnack(context, err ?? s.dnsSavedMsg, isError: err != null);
  }

  Future<void> _toggleRule(ParentalRule rule, bool enabled) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.saveParentalRule(rule.copyWith(enabled: enabled)),
    );
    if (!mounted) return;
    showVividSnack(context, err ?? s.parentalSavedMsg, isError: err != null);
  }

  Future<void> _deleteRule(ParentalRule rule) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.deleteParentalRule(rule.id),
    );
    if (!mounted) return;
    showVividSnack(context, err ?? s.parentalDeletedMsg, isError: err != null);
  }

  Future<void> _blockGlobalUrl(String name, String domain) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.addGlobalBlockedUrl(name: name, url: domain),
    );
    if (!mounted) return;
    if (err == null) _urlCtrl.clear();
    showVividSnack(context, err ?? s.urlBlockedMsg, isError: err != null);
  }

  Future<void> _unblockGlobalUrl(GlobalUrlFilterRule rule) async {
    final s = widget.controller.strings;
    final err = await widget.controller.runAction(
      (c) => c.deleteGlobalBlockedUrl(rule.id),
    );
    if (!mounted) return;
    showVividSnack(context, err ?? s.urlUnblockedMsg, isError: err != null);
  }

  Future<void> _openRuleEditor({ParentalRule? existing}) async {
    final snap = widget.controller.snapshot;
    if (snap == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ParentalRuleEditorSheet(
        controller: widget.controller,
        devices: snap.devices,
        existing: existing,
      ),
    );
  }

  String _daysLabel(ParentalRule rule) {
    final s = widget.controller.strings;
    if (rule.weekMask == 127) return s.presetEveryDay;
    if (rule.weekMask == 124) return s.presetSchoolDays;
    final names = s.shortWeekDays;
    final picked = <String>[];
    for (var i = 0; i < 7; i++) {
      if (rule.isDayEnabled(i)) picked.add(names[i]);
    }
    return picked.isEmpty ? s.presetEveryDay : picked.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final snap = widget.controller.snapshot;
        final s = widget.controller.strings;
        if (snap == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        final pc = snap.parentalControls;
        final primaryDns = snap.dns.primaryDns.trim();
        final isAdGuardFamily = primaryDns == '94.140.14.15';
        final isCloudflareFamily = primaryDns == '1.1.1.3';
        final isOpenDnsFamily = primaryDns == '208.67.222.123';
        final shieldOn = isAdGuardFamily || isCloudflareFamily || isOpenDnsFamily;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              s.parentalTitle,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            actions: [
              IconButton(
                onPressed: widget.controller.isBusy
                    ? null
                    : () => widget.controller.refresh(),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: widget.controller.isBusy ? null : () => _openRuleEditor(),
            backgroundColor: VividPalette.crimson,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.add_moderator_rounded),
            label: Text(
              s.addParentalRuleBtn,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: RefreshIndicator(
            color: VividPalette.crimson,
            onRefresh: () => widget.controller.refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                // 1. Vivid Hero Card
                VividGradientCard(
                  gradient: VividPalette.violetGradient,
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
                            child: const Icon(
                              Icons.family_restroom_rounded,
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
                                  s.parentalTitle,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  s.parentalSubtitle,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    fontSize: 12,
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
                          VividBadge(
                            label:
                                '${s.t("قواعد نشطة", "Active Rules")}: ${pc.activeRulesCount}',
                            color: VividPalette.cyan,
                            solid: true,
                            icon: Icons.schedule_rounded,
                          ),
                          VividBadge(
                            label:
                                '${s.t("مواقع محجوبة", "Blocked Sites")}: ${pc.globalBlockedUrls.length}',
                            color: VividPalette.amber,
                            solid: true,
                            icon: Icons.web_asset_off_rounded,
                          ),
                          VividBadge(
                            label:
                                '${s.t("درع العائلة", "Family Shield")}: ${shieldOn ? s.familyShieldActive : s.familyShieldOff}',
                            color: shieldOn
                                ? VividPalette.emerald
                                : Colors.blueGrey,
                            solid: true,
                            icon: Icons.verified_user_rounded,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 2. Family Safe Shield (1-tap Adult & Ad Blocking DNS)
                SectionHeader(
                  title: s.familyShieldTitle,
                  accent: VividPalette.emerald,
                  trailing: VividBadge(
                    label: shieldOn ? s.familyShieldActive : s.familyShieldOff,
                    color: shieldOn ? VividPalette.emerald : Colors.grey,
                  ),
                ),
                Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(
                      color: shieldOn
                          ? VividPalette.emerald.withValues(alpha: 0.55)
                          : Theme.of(context).dividerColor.withValues(alpha: 0.2),
                      width: shieldOn ? 1.6 : 1,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s.familyShieldSub,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.72),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ChoiceChip(
                              avatar: const Icon(Icons.shield_moon_rounded,
                                  size: 16, color: VividPalette.emerald),
                              label: Text(s.t('AdGuard حماية العائلة + منع إعلانات',
                                  'AdGuard Family + AdBlock')),
                              selected: isAdGuardFamily,
                              selectedColor:
                                  VividPalette.emerald.withValues(alpha: 0.24),
                              onSelected: widget.controller.isBusy
                                  ? null
                                  : (_) => _applyFamilyDns(
                                      '94.140.14.15', '94.140.15.16'),
                            ),
                            ChoiceChip(
                              avatar: const Icon(Icons.bolt_rounded,
                                  size: 16, color: VividPalette.cyan),
                              label: Text(s.t(
                                  'Cloudflare حماية العائلة', 'Cloudflare Family')),
                              selected: isCloudflareFamily,
                              selectedColor:
                                  VividPalette.cyan.withValues(alpha: 0.24),
                              onSelected: widget.controller.isBusy
                                  ? null
                                  : (_) => _applyFamilyDns('1.1.1.3', '1.0.0.3'),
                            ),
                            ChoiceChip(
                              avatar: const Icon(Icons.security_rounded,
                                  size: 16, color: VividPalette.violet),
                              label: const Text('OpenDNS FamilyShield'),
                              selected: isOpenDnsFamily,
                              selectedColor:
                                  VividPalette.violet.withValues(alpha: 0.24),
                              onSelected: widget.controller.isBusy
                                  ? null
                                  : (_) => _applyFamilyDns(
                                      '208.67.222.123', '208.67.220.123'),
                            ),
                            if (shieldOn)
                              ActionChip(
                                avatar: const Icon(Icons.power_settings_new_rounded,
                                    size: 16, color: VividPalette.rose),
                                label: Text(s.t('إيقاف الدرع', 'Turn Off')),
                                onPressed: widget.controller.isBusy
                                    ? null
                                    : () => _applyFamilyDns('', '', useIsp: true),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // 3. Per-Device Parental Control Rules & Bedtime Schedules
                SectionHeader(
                  title: s.parentalRulesTitle,
                  accent: VividPalette.crimson,
                ),
                if (pc.rules.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(Icons.child_care_rounded,
                              size: 42, color: VividPalette.violet.withValues(alpha: 0.7)),
                          const SizedBox(height: 8),
                          Text(
                            s.noParentalRules,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...pc.rules.map((rule) {
                    final dev = snap.devices
                        .where((d) =>
                            d.mac.toUpperCase() == rule.mac.toUpperCase())
                        .firstOrNull;
                    final devTitle = dev?.displayName ?? rule.mac;
                    final modeColor = switch (rule.mode) {
                      ParentalFilterMode.blockInternet => VividPalette.crimson,
                      ParentalFilterMode.blacklistUrls => VividPalette.amber,
                      ParentalFilterMode.whitelistUrls => VividPalette.emerald,
                    };
                    final modeLabel = switch (rule.mode) {
                      ParentalFilterMode.blockInternet => s.modeBlockInternet,
                      ParentalFilterMode.blacklistUrls => s.modeBlacklistUrls,
                      ParentalFilterMode.whitelistUrls => s.modeWhitelistUrls,
                    };
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(
                          color: rule.enabled
                              ? modeColor.withValues(alpha: 0.48)
                              : Theme.of(context)
                                  .dividerColor
                                  .withValues(alpha: 0.2),
                          width: rule.enabled ? 1.5 : 1,
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: modeColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    rule.mode == ParentalFilterMode.blockInternet
                                        ? Icons.bedtime_rounded
                                        : Icons.language_rounded,
                                    color: modeColor,
                                    size: 21,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        rule.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 14.5),
                                      ),
                                      Text(
                                        '$devTitle  •  ${rule.mac}',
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
                                ),
                                Switch(
                                  value: rule.enabled,
                                  activeThumbColor: modeColor,
                                  onChanged: widget.controller.isBusy
                                      ? null
                                      : (v) => _toggleRule(rule, v),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                VividBadge(
                                  label: modeLabel,
                                  color: modeColor,
                                ),
                                VividBadge(
                                  label: rule.timeWindowLabel,
                                  color: VividPalette.cyan,
                                  icon: Icons.access_time_rounded,
                                ),
                                VividBadge(
                                  label: _daysLabel(rule),
                                  color: VividPalette.violet,
                                  icon: Icons.calendar_month_rounded,
                                ),
                              ],
                            ),
                            if (rule.urls.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: rule.urls
                                    .map((u) => Chip(
                                          visualDensity: VisualDensity.compact,
                                          label: Text(u,
                                              textDirection: TextDirection.ltr,
                                              style:
                                                  const TextStyle(fontSize: 11)),
                                        ))
                                    .toList(),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton.icon(
                                  onPressed: widget.controller.isBusy
                                      ? null
                                      : () => _openRuleEditor(existing: rule),
                                  icon: const Icon(Icons.edit_rounded, size: 16),
                                  label: Text(s.t('تعديل', 'Edit')),
                                ),
                                TextButton.icon(
                                  onPressed: widget.controller.isBusy
                                      ? null
                                      : () => _deleteRule(rule),
                                  style: TextButton.styleFrom(
                                      foregroundColor: VividPalette.rose),
                                  icon:
                                      const Icon(Icons.delete_rounded, size: 16),
                                  label: Text(s.t('حذف', 'Delete')),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 18),

                // 4. Global Website Blocker (Network-wide URL Filter)
                SectionHeader(
                  title: s.globalUrlBlockerTitle,
                  accent: VividPalette.amber,
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          s.globalUrlBlockerSub,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.7),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _quickSites.map((entry) {
                            final (label, domain, color) = entry;
                            final alreadyBlocked = pc.globalBlockedUrls.any(
                                (u) => u.url.toLowerCase() == domain);
                            return ActionChip(
                              avatar: Icon(
                                alreadyBlocked
                                    ? Icons.check_circle_rounded
                                    : Icons.block_rounded,
                                size: 16,
                                color: color,
                              ),
                              label: Text(label),
                              backgroundColor: alreadyBlocked
                                  ? color.withValues(alpha: 0.2)
                                  : null,
                              onPressed: widget.controller.isBusy || alreadyBlocked
                                  ? null
                                  : () => _blockGlobalUrl(label, domain),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _urlCtrl,
                                textDirection: TextDirection.ltr,
                                autocorrect: false,
                                enableSuggestions: false,
                                decoration: InputDecoration(
                                  hintText: s.addSiteHint,
                                  prefixIcon: const Icon(Icons.public_off_rounded,
                                      color: VividPalette.amber),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: widget.controller.isBusy
                                  ? null
                                  : () {
                                      final d = _urlCtrl.text.trim();
                                      if (d.isEmpty) return;
                                      _blockGlobalUrl(d, d);
                                    },
                              style: FilledButton.styleFrom(
                                backgroundColor: VividPalette.amber,
                                foregroundColor: const Color(0xFF281600),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 15),
                              ),
                              child: Text(
                                s.blockSiteBtn,
                                style: const TextStyle(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        if (pc.globalBlockedUrls.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          const Divider(height: 1),
                          ...pc.globalBlockedUrls.map((item) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                leading: const Icon(Icons.web_asset_off_rounded,
                                    color: VividPalette.rose, size: 20),
                                title: Text(item.url,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13)),
                                subtitle: item.name != item.url
                                    ? Text(item.name,
                                        style: const TextStyle(fontSize: 11.5))
                                    : null,
                                trailing: IconButton(
                                  icon: const Icon(Icons.close_rounded,
                                      color: VividPalette.rose),
                                  onPressed: widget.controller.isBusy
                                      ? null
                                      : () => _unblockGlobalUrl(item),
                                ),
                              )),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 5. Private DNS Tip Banner
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: VividPalette.cyan.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: VividPalette.cyan.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline_rounded,
                          color: VividPalette.cyan, size: 19),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.privateDnsTip,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ParentalRuleEditorSheet extends StatefulWidget {
  final AppController controller;
  final List<ConnectedDevice> devices;
  final ParentalRule? existing;

  const _ParentalRuleEditorSheet({
    required this.controller,
    required this.devices,
    this.existing,
  });

  @override
  State<_ParentalRuleEditorSheet> createState() =>
      _ParentalRuleEditorSheetState();
}

class _ParentalRuleEditorSheetState extends State<_ParentalRuleEditorSheet> {
  final _nameCtrl = TextEditingController();
  final _macCtrl = TextEditingController();
  final _urlInputCtrl = TextEditingController();

  late ParentalFilterMode _mode;
  late int _weekMask;
  late TimeOfDay _start;
  late TimeOfDay _end;
  late List<String> _urls;
  bool _saving = false;

  static const _quickDomains = [
    'tiktok.com',
    'youtube.com',
    'facebook.com',
    'instagram.com',
    'snapchat.com',
    'roblox.com',
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl.text = e?.name ?? 'Kids Bedtime';
    _macCtrl.text = e?.mac ??
        (widget.devices.isNotEmpty ? widget.devices.first.mac : '');
    _mode = e?.mode ?? ParentalFilterMode.blockInternet;
    _weekMask = e?.weekMask ?? 127;
    _start = TimeOfDay(hour: e?.startHour ?? 22, minute: e?.startMin ?? 0);
    _end = TimeOfDay(hour: e?.endHour ?? 7, minute: e?.endMin ?? 0);
    _urls = List<String>.from(e?.urls ?? const []);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _macCtrl.dispose();
    _urlInputCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime(bool isStart) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: isStart ? _start : _end,
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _start = picked;
        } else {
          _end = picked;
        }
      });
    }
  }

  void _toggleDomain(String domain) {
    setState(() {
      if (_urls.contains(domain)) {
        _urls.remove(domain);
      } else if (_urls.length < 10) {
        _urls.add(domain);
      }
    });
  }

  Future<void> _save() async {
    final s = widget.controller.strings;
    final mac = _macCtrl.text.trim();
    if (mac.isEmpty) {
      showVividSnack(
        context,
        s.t('يرجى اختيار جهاز أو إدخال عنوان MAC',
            'Please select a device or enter a MAC address'),
        isError: true,
      );
      return;
    }
    setState(() => _saving = true);
    final rule = ParentalRule(
      id: widget.existing?.id ?? '',
      name: _nameCtrl.text.trim().isEmpty ? 'ParentalRule' : _nameCtrl.text.trim(),
      mac: mac,
      enabled: widget.existing?.enabled ?? true,
      mode: _mode,
      weekMask: _weekMask == 0 ? 127 : _weekMask,
      startHour: _start.hour,
      startMin: _start.minute,
      endHour: _end.hour,
      endMin: _end.minute,
      urls: _mode == ParentalFilterMode.blockInternet ? const [] : _urls,
    );
    final err = await widget.controller.runAction(
      (c) => c.saveParentalRule(rule),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop();
    showVividSnack(context, err ?? s.parentalSavedMsg, isError: err != null);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dayLabels = s.shortWeekDays;
    final matchedMac = widget.devices.any(
            (d) => d.mac.toUpperCase() == _macCtrl.text.trim().toUpperCase())
        ? widget.devices
            .firstWhere((d) =>
                d.mac.toUpperCase() == _macCtrl.text.trim().toUpperCase())
            .mac
        : null;

    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? VividPalette.darkCard : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: VividPalette.crimson.withValues(alpha: 0.35)),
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
            const SizedBox(height: 14),
            Text(
              s.editParentalRuleTitle,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5),
            ),
            const SizedBox(height: 14),

            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: s.ruleNameLabel,
                prefixIcon: const Icon(Icons.label_rounded,
                    color: VividPalette.violet),
              ),
            ),
            const SizedBox(height: 12),

            if (widget.devices.isNotEmpty)
              DropdownButtonFormField<String>(
                key: ValueKey('dev_${matchedMac ?? "none"}'),
                initialValue: matchedMac,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: s.selectDeviceLabel,
                  prefixIcon: const Icon(Icons.devices_rounded,
                      color: VividPalette.cyan),
                ),
                items: widget.devices
                    .map((d) => DropdownMenuItem<String>(
                          value: d.mac,
                          child: Text(
                            '${d.displayName} (${d.ip})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _macCtrl.text = v);
                },
              )
            else
              TextField(
                controller: _macCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'MAC Address (AA:BB:CC:DD:EE:FF)',
                ),
              ),
            const SizedBox(height: 14),

            Text(
              s.filterModeLabel,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: Text(s.modeBlockInternet),
                  selected: _mode == ParentalFilterMode.blockInternet,
                  selectedColor: VividPalette.crimson.withValues(alpha: 0.24),
                  onSelected: (_) =>
                      setState(() => _mode = ParentalFilterMode.blockInternet),
                ),
                ChoiceChip(
                  label: Text(s.modeBlacklistUrls),
                  selected: _mode == ParentalFilterMode.blacklistUrls,
                  selectedColor: VividPalette.amber.withValues(alpha: 0.24),
                  onSelected: (_) =>
                      setState(() => _mode = ParentalFilterMode.blacklistUrls),
                ),
                ChoiceChip(
                  label: Text(s.modeWhitelistUrls),
                  selected: _mode == ParentalFilterMode.whitelistUrls,
                  selectedColor: VividPalette.emerald.withValues(alpha: 0.24),
                  onSelected: (_) =>
                      setState(() => _mode = ParentalFilterMode.whitelistUrls),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Quick Schedule Presets
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: Text(s.presetBedtime, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => setState(() {
                    _start = const TimeOfDay(hour: 22, minute: 0);
                    _end = const TimeOfDay(hour: 7, minute: 0);
                  }),
                ),
                ActionChip(
                  label: Text(s.presetStudy, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => setState(() {
                    _start = const TimeOfDay(hour: 16, minute: 0);
                    _end = const TimeOfDay(hour: 20, minute: 0);
                  }),
                ),
                ActionChip(
                  label: Text(s.presetAllDay, style: const TextStyle(fontSize: 11.5)),
                  onPressed: () => setState(() {
                    _start = const TimeOfDay(hour: 0, minute: 0);
                    _end = const TimeOfDay(hour: 23, minute: 59);
                  }),
                ),
              ],
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(true),
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text('${s.t("من", "From")} ${fmt(_start)}'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickTime(false),
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text('${s.t("إلى", "To")} ${fmt(_end)}'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: Text(
                    s.daysOfWeekLabel,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _weekMask = 124),
                  child: Text(s.presetSchoolDays,
                      style: const TextStyle(fontSize: 11.5)),
                ),
                TextButton(
                  onPressed: () => setState(() => _weekMask = 127),
                  child: Text(s.presetEveryDay,
                      style: const TextStyle(fontSize: 11.5)),
                ),
              ],
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(7, (i) {
                final bit = 6 - i;
                final active = (_weekMask & (1 << bit)) != 0;
                return FilterChip(
                  label: Text(dayLabels[i], style: const TextStyle(fontSize: 12)),
                  selected: active,
                  selectedColor: VividPalette.violet.withValues(alpha: 0.25),
                  onSelected: (_) => setState(
                    () => _weekMask = ParentalRule.toggleDayBit(_weekMask, i),
                  ),
                );
              }),
            ),

            if (_mode != ParentalFilterMode.blockInternet) ...[
              const SizedBox(height: 14),
              Text(
                '${s.t("المواقع (حتى 10 مواقع)", "Websites (up to 10)")} (${_urls.length}/10)',
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: _quickDomains.map((d) {
                  final sel = _urls.contains(d);
                  return FilterChip(
                    label: Text(d, textDirection: TextDirection.ltr),
                    selected: sel,
                    selectedColor: VividPalette.amber.withValues(alpha: 0.24),
                    onSelected: (_) => _toggleDomain(d),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _urlInputCtrl,
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      decoration: InputDecoration(
                        hintText: s.addSiteHint,
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    onPressed: () {
                      final d = _urlInputCtrl.text
                          .trim()
                          .replaceAll(RegExp(r'^https?://'), '')
                          .split('/')
                          .first;
                      if (d.isNotEmpty && !_urls.contains(d) && _urls.length < 10) {
                        setState(() {
                          _urls.add(d);
                          _urlInputCtrl.clear();
                        });
                      }
                    },
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              if (_urls.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: _urls
                      .map((u) => InputChip(
                            label: Text(u, textDirection: TextDirection.ltr),
                            onDeleted: () => setState(() => _urls.remove(u)),
                          ))
                      .toList(),
                ),
              ],
            ],

            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: VividPalette.crimson,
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
                style:
                    const TextStyle(fontWeight: FontWeight.w900, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
