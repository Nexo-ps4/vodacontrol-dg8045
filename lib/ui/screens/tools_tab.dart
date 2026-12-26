import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../widgets/vivid_widgets.dart';
import 'about_screen.dart';

class ToolsTab extends StatefulWidget {
  final AppController controller;

  const ToolsTab({super.key, required this.controller});

  @override
  State<ToolsTab> createState() => _ToolsTabState();
}

class _ToolsTabState extends State<ToolsTab> {
  bool _showLogs = false;

  Future<void> _openChangePasswordDialog() async {
    final s = widget.controller.strings;
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.changeAdminPass),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: oldCtrl,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: s.oldPass),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: newCtrl,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: s.newPass),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: s.confirmPass),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.save),
          ),
        ],
      ),
    );

    if (submitted == true && mounted) {
      if (newCtrl.text != confirmCtrl.text) {
        showVividSnack(context, s.passMismatch, isError: true);
      } else {
        final err = await widget.controller.runAction(
          (c) => c.changeAdminPassword(oldCtrl.text, newCtrl.text),
          refreshAfter: false,
        );
        if (mounted) {
          showVividSnack(context, err ?? s.passChangedMsg,
              isError: err != null);
        }
      }
    }

    oldCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _confirmReboot() async {
    final s = widget.controller.strings;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.rebootConfirmTitle),
        content: Text(s.rebootConfirmBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(s.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.confirm),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final err = await widget.controller.runAction(
      (c) => c.reboot(),
      refreshAfter: widget.controller.isDemo,
    );
    if (!mounted) return;
    if (err != null) {
      showVividSnack(context, err, isError: true);
    } else {
      showVividSnack(context, s.rebootSentMsg);
      if (!widget.controller.isDemo) {
        await widget.controller.disconnect();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.strings;
    final logs = c.apiLogs;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        // 1. Language & Vivid Appearance
        SectionHeader(title: s.appearanceLang, accent: VividPalette.violet),
        Card(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.translate_rounded,
                            color: VividPalette.violet),
                        const SizedBox(width: 12),
                        Text(
                          s.languageLabel,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15.5),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: true, label: Text('العربية')),
                        ButtonSegment(value: false, label: Text('English')),
                      ],
                      selected: {c.isArabic},
                      onSelectionChanged: (set) => c.setLanguage(set.first),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                secondary: Icon(
                  c.isDarkMode
                      ? Icons.dark_mode_rounded
                      : Icons.light_mode_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: Text(s.darkThemeLabel,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                value: c.isDarkMode,
                onChanged: (_) => c.toggleTheme(),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.palette_rounded,
                            size: 18,
                            color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 8),
                        Text(
                          s.materialYouPaletteLabel,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: VividPalette.seedOptions.map((opt) {
                        final selected = c.themeSeedId == opt.id;
                        final swatch = opt.isDynamicWallpaper
                            ? (c.systemWallpaperSeed ?? opt.previewColor)
                            : opt.previewColor;
                        return ChoiceChip(
                          avatar: Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                              color: swatch,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.7),
                                width: 1.5,
                              ),
                            ),
                            child: opt.isDynamicWallpaper
                                ? const Icon(Icons.auto_awesome_rounded,
                                    size: 11, color: Colors.white)
                                : null,
                          ),
                          label: Text(
                            s.isAr ? opt.labelAr : opt.labelEn,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          selected: selected,
                          onSelected: (_) => c.setThemeSeedId(opt.id),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile.adaptive(
                secondary: const Icon(
                  Icons.notifications_active_rounded,
                  color: VividPalette.crimson,
                ),
                title: Text(s.alarmToggleTitle,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(s.alarmToggleSub,
                    style: const TextStyle(fontSize: 12)),
                value: c.alarmEnabled,
                activeTrackColor: VividPalette.crimson,
                onChanged: c.setAlarmEnabled,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => c.playAlarmSound(),
                        icon: const Icon(Icons.volume_up_rounded, size: 17),
                        label: Text(s.testAlarmBtn,
                            style: const TextStyle(fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await c.resetKnownDevices();
                          if (context.mounted) {
                            showVividSnack(context, s.resetKnownDoneMsg);
                          }
                        },
                        icon: const Icon(Icons.verified_user_rounded, size: 17),
                        label: Text(s.resetKnownBtn,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 2. Router Maintenance & Security
        SectionHeader(title: s.routerActions, accent: VividPalette.crimson),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: VividPalette.violet.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.open_in_browser_rounded,
                      color: VividPalette.violet),
                ),
                title: Text(s.openWebPanelTitle,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(s.openWebPanelSub,
                    style: const TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => c.openRouterWebPanel(),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: VividPalette.cyan.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.password_rounded,
                      color: VividPalette.cyan),
                ),
                title: Text(s.changeAdminPass,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _openChangePasswordDialog,
              ),
              const Divider(height: 1),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: VividPalette.amber.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.restart_alt_rounded,
                      color: VividPalette.amber),
                ),
                title: Text(s.rebootRouter,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                  s.t('إعادة تشغيل الراوتر وتحديث الاتصال',
                      'Restart router hardware & re-sync DSL'),
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _confirmReboot,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // 3. Diagnostics & API Logs
        SectionHeader(
          title: s.apiLogsTitle,
          accent: VividPalette.cyan,
          trailing: TextButton(
            onPressed: () => setState(() => _showLogs = !_showLogs),
            child: Text(_showLogs
                ? s.t('إخفاء', 'Hide')
                : s.t('عرض (${logs.length})', 'Show (${logs.length})')),
          ),
        ),
        if (_showLogs)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Text(
                        c.activeBaseUrl,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: VividPalette.cyan,
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () {
                          final text = logs
                              .map((l) =>
                                  '[${l.timestamp.toIso8601String()}] ${l.method} ${l.path} (${l.statusCode ?? "-"}) ${l.summary}')
                              .join('\n');
                          Clipboard.setData(ClipboardData(text: text));
                          showVividSnack(context, s.copiedMsg);
                        },
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: Text(s.t('نسخ', 'Copy')),
                      ),
                      TextButton(
                        onPressed: c.clearLogs,
                        child: Text(s.clearLogs),
                      ),
                    ],
                  ),
                  const Divider(),
                  if (logs.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: Text(s.t('لا توجد سجلات بعد', 'No logs yet')),
                      ),
                    )
                  else
                    ...logs.take(25).map((entry) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              VividBadge(
                                label: '${entry.method} ${entry.statusCode ?? ""}',
                                color: entry.isError
                                    ? VividPalette.rose
                                    : VividPalette.emerald,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      entry.path,
                                      textDirection: TextDirection.ltr,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                    Text(
                                      entry.summary,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurface
                                            .withValues(alpha: 0.65),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
          ),
        const SizedBox(height: 14),

        // 4. About App & Developer Card
        Card(
          child: ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.info_outline_rounded,
                color: Theme.of(context).colorScheme.onSecondaryContainer,
              ),
            ),
            title: Text(
              s.aboutTitle,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            subtitle: Text(
              s.t(
                'Router Wizard ${AboutScreen.appVersion} • شريف حسن (${AboutScreen.telegramHandle})',
                'Router Wizard ${AboutScreen.appVersion} • Sherif Hassan (${AboutScreen.telegramHandle})',
              ),
              style: const TextStyle(fontSize: 12),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => AboutScreen(controller: c),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),

        // 5. Logout Button
        OutlinedButton.icon(
          onPressed: c.disconnect,
          style: OutlinedButton.styleFrom(
            foregroundColor: VividPalette.rose,
            side: const BorderSide(color: VividPalette.rose, width: 1.5),
            padding: const EdgeInsets.symmetric(vertical: 15),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          icon: const Icon(Icons.logout_rounded),
          label: Text(
            s.logoutBtn,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
        ),
      ],
    );
  }
}
