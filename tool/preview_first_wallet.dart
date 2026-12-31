import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:klippy/core/theme/app_theme.dart';
import 'package:klippy/features/wallets/presentation/first_wallet_screen.dart';
import 'package:material_ui/material_ui.dart';

/// Temporary standalone preview entry point for inspecting [FirstWalletScreen]
/// in Chrome without needing native SQLite (`sqflite`) on web.
void main() {
  runApp(
    ProviderScope(
      child: MaterialApp(
        title: 'Klippy — Preview',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        home: const FirstWalletScreen(),
      ),
    ),
  );
}
