import 'package:material_ui/material_ui.dart';

import 'core/app_controller.dart';
import 'core/theme.dart';
import 'ui/screens/home_shell.dart';
import 'ui/screens/login_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VodaControlApp());
}

class VodaControlApp extends StatefulWidget {
  final AppController? controller;

  const VodaControlApp({super.key, this.controller});

  @override
  State<VodaControlApp> createState() => _VodaControlAppState();
}

class _VodaControlAppState extends State<VodaControlApp> {
  late final AppController _controller;
  bool _ownsController = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
    } else {
      _controller = AppController();
      _ownsController = true;
      _controller.init();
    }
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'VodaControl DG8045',
          locale: _controller.locale,
          supportedLocales: const [
            Locale('ar'),
            Locale('en'),
          ],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: VividPalette.lightTheme(),
          darkTheme: VividPalette.darkTheme(),
          themeMode: _controller.themeMode,
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: _controller.isConnected
                ? HomeShell(
                    key: const ValueKey('home'),
                    controller: _controller,
                  )
                : LoginScreen(
                    key: const ValueKey('login'),
                    controller: _controller,
                  ),
          ),
        );
      },
    );
  }
}
