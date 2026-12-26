import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_catalog.dart';
import '../../models/router_models.dart';
import '../widgets/vivid_widgets.dart';
import 'about_screen.dart';

class LoginScreen extends StatefulWidget {
  final AppController controller;

  const LoginScreen({super.key, required this.controller});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final TextEditingController _hostCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _passCtrl;
  bool _obscurePassword = true;
  bool _syncedPrefs = false;

  @override
  void initState() {
    super.initState();
    _hostCtrl = TextEditingController(text: widget.controller.savedHost);
    _userCtrl = TextEditingController(text: widget.controller.savedUser);
    _passCtrl = TextEditingController(text: widget.controller.savedPass);
    widget.controller.addListener(_syncFromPrefs);
  }

  void _syncFromPrefs() {
    if (_syncedPrefs || !widget.controller.prefsLoaded) return;
    if (_hostCtrl.text == '192.168.1.1' &&
        widget.controller.savedHost != '192.168.1.1') {
      _hostCtrl.text = widget.controller.savedHost;
    }
    if (_userCtrl.text == 'vodafone' &&
        widget.controller.savedUser.isNotEmpty) {
      _userCtrl.text = widget.controller.savedUser;
    }
    if (_passCtrl.text.isEmpty && widget.controller.savedPass.isNotEmpty) {
      _passCtrl.text = widget.controller.savedPass;
    }
    _syncedPrefs = true;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromPrefs);
    _hostCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _openRouterPicker() async {
    final chosenId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _RouterCatalogPickerSheet(
        controller: widget.controller,
        selectedId: widget.controller.savedModelId,
      ),
    );
    if (chosenId == null || !mounted) return;
    await widget.controller.setSelectedModelId(chosenId);
    final spec = RouterCatalog.byId(chosenId);
    if (spec != null && mounted) {
      setState(() {
        if (_hostCtrl.text.trim().isEmpty ||
            _hostCtrl.text.trim() == '192.168.1.1' ||
            _hostCtrl.text.trim() == '192.168.100.1') {
          _hostCtrl.text = spec.defaultIp;
        }
        if (spec.defaultUsernames.isNotEmpty &&
            !spec.defaultUsernames.contains(_userCtrl.text.trim())) {
          _userCtrl.text = spec.defaultUsernames.first;
        }
      });
    }
  }

  Future<void> _handleConnect() async {
    final s = widget.controller.strings;
    final host = _hostCtrl.text.trim();
    final user = _userCtrl.text.trim();
    final pass = _passCtrl.text;

    if (host.isEmpty || user.isEmpty || pass.isEmpty) {
      showVividSnack(
        context,
        s.t('يرجى إدخال عنوان الراوتر واسم المستخدم وكلمة المرور',
            'Please enter router IP, username, and password'),
        isError: true,
      );
      return;
    }

    final err = await widget.controller.connectReal(
      RouterCredentials(
        host: host,
        username: user,
        password: pass,
        routerModel: widget.controller.savedRouterModel,
        modelId: widget.controller.savedModelId,
      ),
    );
    if (err != null && mounted) {
      showVividSnack(context, err, isError: true);
    }
  }

  Future<void> _handleDemo() async {
    final err = await widget.controller.connectDemo();
    if (err != null && mounted) {
      showVividSnack(context, err, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.strings;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        children: [
          // Vivid ambient glow orbs in background
          Positioned(
            top: -90,
            right: -70,
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    VividPalette.crimson.withValues(alpha: isDark ? 0.34 : 0.22),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -100,
            left: -80,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    VividPalette.cyan.withValues(alpha: isDark ? 0.22 : 0.18),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top Language + Theme Bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(99),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => AboutScreen(controller: c),
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 13, vertical: 7),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .secondaryContainer,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                size: 16,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSecondaryContainer,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                s.aboutShort,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSecondaryContainer,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          InkWell(
                            borderRadius: BorderRadius.circular(99),
                            onTap: c.toggleLanguage,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: VividPalette.violet.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: VividPalette.violet.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.translate_rounded,
                                      size: 16, color: VividPalette.violet),
                                  const SizedBox(width: 6),
                                  Text(
                                    c.isArabic ? 'English' : 'العربية',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12.5,
                                      color: VividPalette.violet,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            onPressed: c.toggleTheme,
                            icon: Icon(
                              c.isDarkMode
                                  ? Icons.light_mode_rounded
                                  : Icons.dark_mode_rounded,
                              color: c.isDarkMode
                                  ? VividPalette.amber
                                  : VividPalette.violet,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // Vivid Hero Header Card
                  VividGradientCard(
                    gradient: VividPalette.heroGradient,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Icon(
                            Icons.wifi_tethering_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          s.appTitle,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.appSubtitle,
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.white.withValues(alpha: 0.92),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),

                  // Login Form Card
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            s.routerModelLabel,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: _openRouterPicker,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 12),
                              decoration: BoxDecoration(
                                color: VividPalette.violet.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: VividPalette.violet.withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.router_rounded,
                                      color: VividPalette.violet, size: 22),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          c.selectedModelSpec?.fullName ??
                                              s.routerModelAuto,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w900,
                                            fontSize: 14,
                                          ),
                                        ),
                                        Text(
                                          c.selectedModelSpec != null
                                              ? '${c.selectedModelSpec!.brand} • ${c.selectedModelSpec!.defaultIp}'
                                              : s.t(
                                                  'اضغط للاختيار من 62 راوتر (12 شركة)',
                                                  'Tap to choose from 62 routers (12 brands)',
                                                ),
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
                                  VividBadge(
                                    label: '${RouterCatalog.all.length}',
                                    color: VividPalette.cyan,
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.expand_more_rounded),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _hostCtrl,
                            keyboardType: TextInputType.url,
                            textDirection: TextDirection.ltr,
                            decoration: InputDecoration(
                              labelText: s.routerIpLabel,
                              prefixIcon: const Icon(Icons.lan_rounded,
                                  color: VividPalette.cyan),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Dynamic quick username preset chips per brand/model
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: (c.selectedModelSpec?.defaultUsernames ??
                                    const ['vodafone', 'admin', 'user'])
                                .map((preset) {
                              final selected = _userCtrl.text.trim() == preset;
                              return ChoiceChip(
                                label: Text(preset),
                                selected: selected,
                                selectedColor:
                                    VividPalette.crimson.withValues(alpha: 0.22),
                                labelStyle: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: selected ? VividPalette.crimson : null,
                                ),
                                onSelected: (_) {
                                  setState(() => _userCtrl.text = preset);
                                },
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 10),

                          TextField(
                            controller: _userCtrl,
                            textDirection: TextDirection.ltr,
                            autocorrect: false,
                            enableSuggestions: false,
                            textCapitalization: TextCapitalization.none,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: s.usernameLabel,
                              prefixIcon: const Icon(Icons.person_rounded,
                                  color: VividPalette.violet),
                            ),
                          ),
                          const SizedBox(height: 14),

                          TextField(
                            controller: _passCtrl,
                            obscureText: _obscurePassword,
                            textDirection: TextDirection.ltr,
                            autocorrect: false,
                            enableSuggestions: false,
                            textCapitalization: TextCapitalization.none,
                            keyboardType: TextInputType.visiblePassword,
                            onSubmitted: (_) => _handleConnect(),
                            decoration: InputDecoration(
                              labelText: s.passwordLabel,
                              helperText: s.passwordHint,
                              prefixIcon: const Icon(Icons.lock_rounded,
                                  color: VividPalette.crimson),
                              suffixIcon: IconButton(
                                onPressed: () => setState(() =>
                                    _obscurePassword = !_obscurePassword),
                                icon: Icon(_obscurePassword
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),

                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            value: c.rememberCreds,
                            onChanged: c.setRememberCreds,
                            activeTrackColor: VividPalette.crimson,
                            title: Text(
                              s.rememberMe,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(height: 14),

                          // Connect Button
                          Container(
                            decoration: BoxDecoration(
                              gradient: VividPalette.heroGradient,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      VividPalette.crimson.withValues(alpha: 0.38),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: ElevatedButton.icon(
                              onPressed: c.isBusy ? null : _handleConnect,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              icon: c.isBusy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.5,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.bolt_rounded, size: 22),
                                label: Text(
                                  c.isBusy ? s.connecting : s.connectBtn,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                            if (c.isBusy) ...[
                              const SizedBox(height: 10),
                              TextButton.icon(
                                onPressed: c.cancelConnect,
                                style: TextButton.styleFrom(
                                  foregroundColor: VividPalette.rose,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 10),
                                ),
                                icon: const Icon(Icons.cancel_outlined, size: 18),
                                label: Text(
                                  s.t('إلغاء الاتصال', 'Cancel Connection'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),

                            // Interactive Demo Mode Button
                            OutlinedButton.icon(
                              onPressed: c.isBusy ? null : _handleDemo,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                side: BorderSide(
                                  color: VividPalette.cyan.withValues(alpha: 0.65),
                                  width: 1.5,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              icon: const Icon(Icons.play_circle_fill_rounded,
                                  color: VividPalette.cyan),
                              label: Text(
                                s.demoBtn,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: VividPalette.cyan,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (c.lastError != null && c.apiLogs.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(
                            color: VividPalette.rose.withValues(alpha: 0.55)),
                      ),
                      child: ExpansionTile(
                        leading: const Icon(Icons.bug_report_rounded,
                            color: VividPalette.rose),
                        title: Text(
                          s.t('تفاصيل التشخيص (اضغط للعرض)',
                              'Connection Diagnostics (Tap to view)'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13.5),
                        ),
                        childrenPadding:
                            const EdgeInsets.fromLTRB(14, 0, 14, 14),
                        children: [
                          ...c.apiLogs.take(6).map((l) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    '${l.method} ${l.path} [${l.statusCode ?? "ERR"}]\n${l.summary}',
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              )),
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton.icon(
                              onPressed: () {
                                final dump = c.apiLogs
                                    .take(10)
                                    .map((l) =>
                                        '${l.method} ${l.path} [${l.statusCode ?? "ERR"}] ${l.summary}')
                                    .join('\n');
                                Clipboard.setData(ClipboardData(text: dump));
                                showVividSnack(context, s.copiedMsg);
                              },
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: Text(s.t('نسخ التشخيص', 'Copy Logs')),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.info_outline_rounded,
                          size: 16,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          s.wifiTip,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                    ],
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

class _RouterCatalogPickerSheet extends StatefulWidget {
  final AppController controller;
  final String selectedId;

  const _RouterCatalogPickerSheet({
    required this.controller,
    required this.selectedId,
  });

  @override
  State<_RouterCatalogPickerSheet> createState() =>
      _RouterCatalogPickerSheetState();
}

class _RouterCatalogPickerSheetState extends State<_RouterCatalogPickerSheet> {
  final _searchCtrl = TextEditingController();
  String? _selectedBrand;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.strings;
    final scheme = Theme.of(context).colorScheme;
    final items = RouterCatalog.filter(
      brand: _selectedBrand,
      query: _searchCtrl.text,
    );

    return Container(
      height: MediaQuery.of(context).size.height * 0.84,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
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
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.router_rounded, color: VividPalette.violet),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${s.pickRouterTitle} (${RouterCatalog.all.length})',
                  style: const TextStyle(
                      fontWeight: FontWeight.w900, fontSize: 16.5),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _searchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: s.searchRouterHint,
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
          const SizedBox(height: 10),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text('${s.allBrandsLabel} (${RouterCatalog.all.length})'),
                    selected: _selectedBrand == null,
                    selectedColor: VividPalette.cyan.withValues(alpha: 0.24),
                    onSelected: (_) => setState(() => _selectedBrand = null),
                  ),
                ),
                ...RouterCatalog.brands.map((brand) {
                  final sel = _selectedBrand == brand;
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(brand),
                      selected: sel,
                      selectedColor: VividPalette.violet.withValues(alpha: 0.24),
                      onSelected: (_) =>
                          setState(() => _selectedBrand = sel ? null : brand),
                    ),
                  );
                }),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: ListView.separated(
              itemCount: items.length + 1,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (ctx, index) {
                if (index == 0) {
                  final sel = widget.selectedId == RouterCatalog.autoId;
                  return ListTile(
                    leading: const Icon(Icons.auto_awesome_rounded,
                        color: VividPalette.cyan),
                    title: Text(
                      s.routerModelAuto,
                      style: const TextStyle(fontWeight: FontWeight.w900),
                    ),
                    subtitle: Text(
                      s.t(
                        'اكتشاف تلقائي لراوترات ZTE و Huawei وغيرها',
                        'Automatically detects ZTE, Huawei & supported gateways',
                      ),
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: sel
                        ? const Icon(Icons.check_circle_rounded,
                            color: VividPalette.emerald)
                        : null,
                    onTap: () => Navigator.pop(ctx, RouterCatalog.autoId),
                  );
                }
                final m = items[index - 1];
                final sel = widget.selectedId == m.id;
                return ListTile(
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: (m.isNativeFullDriver
                              ? VividPalette.emerald
                              : VividPalette.violet)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      m.isFiberOnt ? Icons.hub_rounded : Icons.router_rounded,
                      size: 20,
                      color: m.isNativeFullDriver
                          ? VividPalette.emerald
                          : VividPalette.violet,
                    ),
                  ),
                  title: Text(
                    m.fullName,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13.5),
                  ),
                  subtitle: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(
                        m.defaultIp,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            fontSize: 11, color: VividPalette.cyan),
                      ),
                      if (m.has5Ghz)
                        const Text(
                          '• 5GHz',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: VividPalette.emerald),
                        ),
                      if (m.isFiberOnt)
                        const Text(
                          '• Fiber ONT',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: VividPalette.amber),
                        ),
                    ],
                  ),
                  trailing: sel
                      ? const Icon(Icons.check_circle_rounded,
                          color: VividPalette.emerald)
                      : const Icon(Icons.chevron_right_rounded, size: 18),
                  onTap: () => Navigator.pop(ctx, m.id),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

