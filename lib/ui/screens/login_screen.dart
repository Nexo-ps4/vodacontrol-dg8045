import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import '../widgets/vivid_widgets.dart';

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
    if (_syncedPrefs) return;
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
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncFromPrefs);
    _hostCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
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
                      const VividBadge(
                        label: 'ZTE H1601P • DG8045',
                        color: VividPalette.crimson,
                        icon: Icons.router_rounded,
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
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              (RouterModel.auto, s.routerModelAuto, VividPalette.cyan),
                              (RouterModel.zteH1601p, 'ZTE H1601P', VividPalette.violet),
                              (RouterModel.huaweiDg8045, 'Huawei DG8045', VividPalette.crimson),
                            ].map((entry) {
                              final (model, label, color) = entry;
                              final selected = c.savedRouterModel == model;
                              return ChoiceChip(
                                label: Text(label),
                                selected: selected,
                                selectedColor: color.withValues(alpha: 0.22),
                                labelStyle: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                  color: selected ? color : null,
                                ),
                                onSelected: (_) => c.setRouterModel(model),
                              );
                            }).toList(),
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

                          // Quick username preset chips
                          Wrap(
                            spacing: 8,
                            children: ['vodafone', 'admin'].map((preset) {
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
