import 'package:material_ui/material_ui.dart';

import '../../core/app_controller.dart';
import '../../core/theme.dart';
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

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final s = c.strings;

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
              icon: const Icon(Icons.devices_outlined),
              selectedIcon: const Icon(Icons.devices_rounded),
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
