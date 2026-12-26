import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
import '../../models/router_models.dart';
import '../widgets/vivid_widgets.dart';
import 'dashboard_tab.dart';
import 'devices_tab.dart';
import 'network_tab.dart';
import 'tools_tab.dart';
import 'wifi_tab.dart';

class HomeShell extends StatefulWidget {
  final AppController controller;

  const HomeShell({super.key, required this.controller});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tabIndex = 0;
  bool _alarmDialogOpen = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_checkPendingAlarm);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkPendingAlarm());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_checkPendingAlarm);
    super.dispose();
  }

  void _checkPendingAlarm() {
    if (!mounted || _alarmDialogOpen) return;
    final pending = widget.controller.pendingAlarmDevices;
    if (pending.isEmpty) return;
    _alarmDialogOpen = true;
    final batch = List<ConnectedDevice>.of(pending);
    widget.controller.clearPendingAlarm();

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _alarmDialogOpen = false;
        return;
      }
      await _showIntruderAlarmDialog(batch);
      _alarmDialogOpen = false;
    });
  }

  Future<void> _showIntruderAlarmDialog(List<ConnectedDevice> devices) async {
    final c = widget.controller;
    final s = c.strings;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: VividPalette.crimson, width: 1.8),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: VividPalette.crimson.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.notifications_active_rounded,
                  color: VividPalette.crimson, size: 24),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                s.intruderAlarmTitle,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w900,
                  color: VividPalette.crimson,
                ),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.intruderAlarmSub,
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              ...devices.map((d) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: VividPalette.crimson.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: VividPalette.crimson.withValues(alpha: 0.35)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.displayName,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 14.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${d.ip}  •  ${d.mac}',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontFamily: 'monospace',
                            color: VividPalette.cyan,
                          ),
                        ),
                        if (d.firstSeen != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${s.firstSeenLabel}: ${ConnectedDevice.formatDateTime(d.firstSeen!)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: VividPalette.amber,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await c.acknowledgeDevice(d.mac);
                                  final err = await c.runAction(
                                      (cl) => cl.setDeviceBlocked(d.mac, true));
                                  if (mounted) {
                                    showVividSnack(
                                      context,
                                      err ?? s.deviceBlockedMsg,
                                      isError: err != null,
                                    );
                                  }
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: VividPalette.rose,
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                ),
                                icon: const Icon(Icons.block_rounded, size: 16),
                                label: Text(s.blockNowBtn,
                                    style: const TextStyle(fontSize: 12)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  await c.acknowledgeDevice(d.mac);
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                                style: OutlinedButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 8),
                                  side: const BorderSide(
                                      color: VividPalette.emerald),
                                ),
                                icon: const Icon(Icons.verified_user_rounded,
                                    size: 16, color: VividPalette.emerald),
                                label: Text(
                                  s.trustDeviceBtn,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: VividPalette.emerald),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _tabIndex = 1);
            },
            child: Text(s.tabDevices),
          ),
          FilledButton(
            onPressed: () async {
              await c.acknowledgeAllNewDevices();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            style: FilledButton.styleFrom(
                backgroundColor: VividPalette.emerald,
                foregroundColor: const Color(0xFF042614)),
            child: Text(s.trustAllBtn),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.strings;
    final newCount = c.unacknowledgedNewDevices.length;

    final pages = [
      DashboardTab(
        controller: c,
        onNavigateTab: (idx) => setState(() => _tabIndex = idx),
      ),
      DevicesTab(controller: c),
      WifiTab(controller: c),
      NetworkTab(controller: c),
      ToolsTab(controller: c),
    ];

    Widget devicesNavIcon(bool selected) {
      final icon = Icon(selected
          ? Icons.devices_rounded
          : Icons.devices_outlined);
      if (newCount == 0) return icon;
      return Badge(
        label: Text('$newCount'),
        backgroundColor: VividPalette.crimson,
        child: icon,
      );
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                gradient: VividPalette.heroGradient,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.wifi_tethering_rounded,
                  color: Colors.white, size: 19),
            ),
            const SizedBox(width: 8),
            Text(
              s.appTitle,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            if (c.isDemo) ...[
              const SizedBox(width: 6),
              Flexible(
                child: VividBadge(
                  label: s.t('تجربة', 'DEMO'),
                  color: VividPalette.amber,
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: c.toggleLanguage,
            child: Text(
              c.isArabic ? 'EN' : 'عربي',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: VividPalette.violet,
              ),
            ),
          ),
          IconButton(
            tooltip: s.refresh,
            onPressed: c.isBusy
                ? null
                : () async {
                    final err = await c.refresh();
                    if (err != null && context.mounted) {
                      showVividSnack(context, err, isError: true);
                    }
                  },
            icon: c.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.3,
                      color: VividPalette.crimson,
                    ),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).brightness == Brightness.dark
                  ? VividPalette.darkBorder
                  : VividPalette.lightBorder,
            ),
          ),
        ),
        child: NavigationBar(
          selectedIndex: _tabIndex,
          onDestinationSelected: (i) => setState(() => _tabIndex = i),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.dashboard_outlined),
              selectedIcon: const Icon(Icons.dashboard_rounded),
              label: s.tabDashboard,
            ),
            NavigationDestination(
              icon: devicesNavIcon(false),
              selectedIcon: devicesNavIcon(true),
              label: s.tabDevices,
            ),
            NavigationDestination(
              icon: const Icon(Icons.wifi_outlined),
              selectedIcon: const Icon(Icons.wifi_rounded),
              label: s.tabWifi,
            ),
            NavigationDestination(
              icon: const Icon(Icons.dns_outlined),
              selectedIcon: const Icon(Icons.dns_rounded),
              label: s.tabNetwork,
            ),
            NavigationDestination(
              icon: const Icon(Icons.tune_outlined),
              selectedIcon: const Icon(Icons.tune_rounded),
              label: s.tabTools,
            ),
          ],
        ),
      ),
    );
  }
}
