import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import 'main_shell.dart';
import 'splash_screen.dart';

/// Root MaterialApp configuration for Klippy using the Graphite dark theme.
class KlippyApp extends StatelessWidget {
  const KlippyApp({super.key, this.showSplash = true});

  final bool showSplash;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Klippy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      home: showSplash
          ? const SplashGate(child: MainShell())
          : const MainShell(),
    );
  }
}
