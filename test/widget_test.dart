import 'package:dg8045_controller/core/app_controller.dart';
import 'package:dg8045_controller/main.dart';
import 'package:dg8045_controller/ui/screens/devices_tab.dart';
import 'package:dg8045_controller/ui/screens/wifi_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Bilingual login, demo mode, and all 5 vivid tabs render cleanly',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController();

    await tester.pumpWidget(VodaControlApp(controller: controller));
    await tester.pumpAndSettle();

    // Verify Arabic login screen & Router Wizard branding + 63-router selector
    expect(find.text('Router Wizard'), findsOneWidget);
    expect(find.text('اتصال بالراوتر'), findsOneWidget);
    expect(find.text('ZTE H1601P • DG8045'), findsNothing);
    expect(find.text('63'), findsOneWidget);

    // Open About screen and verify developer details
    await tester.tap(find.text('حول'));
    await tester.pumpAndSettle();
    expect(find.textContaining('شريف حسن'), findsWidgets);
    expect(find.textContaining('Sherif Hassan'), findsWidgets);
    expect(find.text('@Maroon8'), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // Toggle to English
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Connect to Router'), findsOneWidget);

    // Enter Demo Mode
    await tester.ensureVisible(find.text('Try Interactive Demo Mode'));
    await tester.tap(find.text('Try Interactive Demo Mode'));
    await tester.pumpAndSettle();

    // Verify Dashboard renders
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('DSL Line Speed'), findsOneWidget);

    Finder navTab(String label) => find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text(label),
        );

    // Navigate through all 5 bottom navigation tabs
    await tester.tap(navTab('Devices'));
    await tester.pumpAndSettle();
    expect(find.text('Parental Controls'), findsOneWidget);
    expect(find.text('Top Data Consumers'), findsOneWidget);
    expect(find.text('Galaxy-S24-Ultra'), findsWidgets);

    // Open Parental Controls screen and verify key sections
    await tester.tap(find.text('Parental Controls'));
    await tester.pumpAndSettle();
    expect(find.text('Family Safe Shield (Auto Adult Block)'), findsOneWidget);
    expect(find.text('Kids Bedtime'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final devicesScrollable = find
        .descendant(
          of: find.byType(DevicesTab),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('2.4G Only'),
      250,
      scrollable: devicesScrollable,
    );
    expect(find.text('2.4G Only'), findsWidgets);
    expect(find.text('5G Only'), findsWidgets);

    await tester.tap(navTab('Wi-Fi'));
    await tester.pumpAndSettle();
    expect(find.text('Wi-Fi Radio Power'), findsOneWidget);
    expect(find.text('2.4 GHz ↔ 5 GHz Band Switcher'), findsOneWidget);
    expect(find.text('2.4 GHz Only'), findsOneWidget);
    expect(find.text('5 GHz Only'), findsOneWidget);

    final wifiScrollable = find
        .descendant(
          of: find.byType(WifiTab),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Wi-Fi Speed Limiter (Data Saver)'),
      200,
      scrollable: wifiScrollable,
    );
    expect(find.text('Wi-Fi Speed Limiter (Data Saver)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Apply Selected Speed Now'),
      200,
      scrollable: wifiScrollable,
    );
    expect(find.text('Apply Selected Speed Now'), findsOneWidget);

    await tester.tap(navTab('Network'));
    await tester.pumpAndSettle();
    expect(find.text('QoS & Speed Manager'), findsOneWidget);
    expect(find.text('Gaming Mode'), findsOneWidget);
    expect(find.text('Streaming Mode'), findsOneWidget);
    expect(find.text('Fair Speed Split'), findsOneWidget);

    await tester.tap(navTab('Tools'));
    await tester.pumpAndSettle();
    expect(find.text('Language & Material You'), findsOneWidget);
    expect(find.text('Material You Color Palette'), findsOneWidget);

    // Switch Material You palette to Mint Emerald
    await tester.tap(find.text('Mint Emerald'));
    await tester.pumpAndSettle();
    expect(controller.themeSeedId, 'emerald');

    // Switch back to Arabic from Tools
    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(find.text('اللغة والمظهر (Material You)'), findsOneWidget);

    // Toggle light/dark theme
    await controller.toggleTheme();
    await tester.pumpAndSettle();
    expect(controller.isDarkMode, isFalse);

    controller.dispose();
  });
}
