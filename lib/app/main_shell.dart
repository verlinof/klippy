import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_colors.dart';
import '../features/reports/presentation/reports_screen.dart';
import '../features/transactions/presentation/history_screen.dart';
import '../features/transactions/presentation/home_screen.dart';
import '../features/transactions/presentation/widgets/add_action_sheet.dart';
import '../features/wallets/presentation/first_wallet_screen.dart';
import '../features/wallets/presentation/wallets_screen.dart';
import 'providers.dart';

/// Persistent 4-tab shell with a central `+` button for scanning or manual
/// entry. Shows [FirstWalletScreen] when no wallets exist yet.
class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  static const _screens = <Widget>[
    HomeScreen(),
    HistoryScreen(),
    ReportsScreen(),
    WalletsScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletsAsync = ref.watch(allWalletsProvider);
    if (walletsAsync.isLoading && !walletsAsync.hasValue) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      );
    }

    final wallets = walletsAsync.value ?? const [];
    if (wallets.isEmpty) {
      return const FirstWalletScreen();
    }

    final selectedTab = ref.watch(selectedTabProvider);

    return Scaffold(
      body: IndexedStack(
        index: selectedTab,
        children: _screens,
      ),
      bottomNavigationBar: _KlippyBottomBar(
        selectedIndex: selectedTab,
        onSelectTab: (index) =>
            ref.read(selectedTabProvider.notifier).select(index),
        onAddTap: () => AddActionSheet.show(context),
      ),
    );
  }
}

class _KlippyBottomBar extends StatelessWidget {
  const _KlippyBottomBar({
    required this.selectedIndex,
    required this.onSelectTab,
    required this.onAddTap,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onAddTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(
          top: BorderSide(color: AppColors.border),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              children: [
                _NavTabItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: 'Beranda',
                  selected: selectedIndex == 0,
                  onTap: () => onSelectTab(0),
                ),
                _NavTabItem(
                  icon: Icons.receipt_long_outlined,
                  activeIcon: Icons.receipt_long_rounded,
                  label: 'Riwayat',
                  selected: selectedIndex == 1,
                  onTap: () => onSelectTab(1),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Tooltip(
                    message: 'Tambah transaksi',
                    child: Material(
                      color: AppColors.accentSolid,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        onTap: onAddTap,
                        borderRadius: BorderRadius.circular(14),
                        child: const SizedBox(
                          width: 44,
                          height: 40,
                          child: Icon(
                            Icons.add_rounded,
                            color: AppColors.onAccent,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _NavTabItem(
                  icon: Icons.bar_chart_outlined,
                  activeIcon: Icons.bar_chart_rounded,
                  label: 'Laporan',
                  selected: selectedIndex == 2,
                  onTap: () => onSelectTab(2),
                ),
                _NavTabItem(
                  icon: Icons.account_balance_wallet_outlined,
                  activeIcon: Icons.account_balance_wallet_rounded,
                  label: 'Dompet',
                  selected: selectedIndex == 3,
                  onTap: () => onSelectTab(3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.textPrimary : AppColors.textSecondary;

    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? activeIcon : icon, color: color, size: 22),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
