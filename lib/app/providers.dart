import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../core/database/backup_service.dart';
import '../core/database/preferences_store.dart';
import '../features/categories/data/category_repository.dart';
import '../features/categories/domain/category.dart';
import '../features/reports/domain/report_summary.dart';
import '../features/transactions/data/transaction_repository.dart';
import '../features/transactions/domain/transaction_filter.dart';
import '../features/transactions/domain/transaction_item.dart';
import '../features/wallets/data/wallet_repository.dart';
import '../features/wallets/domain/wallet.dart';

/// Preference keys persisted inside SQLite `preferences`.
abstract final class AppPreferenceKeys {
  static const String hideBalance = 'hide_balance';
  static const String lastWalletId = 'last_wallet_id';
}

/// Optional callback used by the UI shell to launch the OCR scan flow without
/// coupling core screens directly to `lib/features/scan/*`.
typedef ScanLauncher = Future<void> Function(
  BuildContext context, {
  String? initialSource,
});

/// Optional callback used by the UI shell to launch the PDF statement import
/// flow without coupling core screens directly to `lib/features/pdf_import/*`.
typedef PdfImportLauncher = Future<void> Function(BuildContext context);

/// Overridden in `main.dart` and in tests with an opened SQLite [Database].
final databaseProvider = Provider<Database>((ref) {
  throw UnimplementedError(
    'databaseProvider must be overridden in ProviderScope.',
  );
});

final preferencesStoreProvider = Provider<PreferencesStore>((ref) {
  return PreferencesStore(ref.watch(databaseProvider));
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(databaseProvider));
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return WalletRepository(ref.watch(databaseProvider));
});

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.watch(databaseProvider));
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return TransactionRepository(ref.watch(databaseProvider));
});

/// Hook point for Agent 5 / `main.dart` to launch `ScanReviewScreen`.
/// Defaults to `null` when OCR flow is not wired yet.
final scanLauncherProvider = Provider<ScanLauncher?>((ref) => null);

/// Hook point for `main.dart` to launch `PdfImportFlow.start`.
final pdfImportLauncherProvider = Provider<PdfImportLauncher?>((ref) => null);

class DataVersionNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void increment() {
    state = state + 1;
  }
}

/// Monotonic counter bumped after mutations to refresh derived FutureProviders.
final dataVersionProvider = NotifierProvider<DataVersionNotifier, int>(
  DataVersionNotifier.new,
);

/// Bumps [dataVersionProvider] so balances, summaries, and lists reload.
void refreshAllData(WidgetRef ref) {
  ref.read(dataVersionProvider.notifier).increment();
}

class SelectedMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  void setMonth(DateTime month) {
    state = DateTime(month.year, month.month, 1);
  }

  void previous() {
    state = DateTime(state.year, state.month - 1, 1);
  }

  void next() {
    state = DateTime(state.year, state.month + 1, 1);
  }
}

/// Active month normalized to the 1st day of the month.
final selectedMonthProvider = NotifierProvider<SelectedMonthNotifier, DateTime>(
  SelectedMonthNotifier.new,
);

class SelectedTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void select(int index) {
    state = index;
  }
}

/// Active bottom navigation tab index:
/// 0 = Beranda, 1 = Riwayat, 2 = Laporan, 3 = Dompet.
final selectedTabProvider = NotifierProvider<SelectedTabNotifier, int>(
  SelectedTabNotifier.new,
);

class HideBalanceNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    return ref
        .watch(preferencesStoreProvider)
        .getBool(AppPreferenceKeys.hideBalance);
  }

  Future<void> toggle() async {
    final current = state.asData?.value ?? false;
    await setHidden(!current);
  }

  Future<void> setHidden(bool hidden) async {
    state = AsyncData(hidden);
    await ref
        .read(preferencesStoreProvider)
        .setBool(AppPreferenceKeys.hideBalance, hidden);
  }
}

final hideBalanceProvider = AsyncNotifierProvider<HideBalanceNotifier, bool>(
  HideBalanceNotifier.new,
);

final activeWalletsProvider = FutureProvider<List<Wallet>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(walletRepositoryProvider).getWallets();
});

final allWalletsProvider = FutureProvider<List<Wallet>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref
      .watch(walletRepositoryProvider)
      .getWallets(includeArchived: true);
});

final archivedNonZeroBalanceProvider = FutureProvider<int>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(walletRepositoryProvider).getArchivedNonZeroBalance();
});

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  ref.watch(dataVersionProvider);
  return ref.watch(categoryRepositoryProvider).getCategories();
});

final monthlySummaryProvider = FutureProvider<MonthlySummary>((ref) async {
  ref.watch(dataVersionProvider);
  final month = ref.watch(selectedMonthProvider);
  return ref.watch(transactionRepositoryProvider).getMonthlySummary(month);
});

final recentTransactionsProvider =
    FutureProvider<List<TransactionItem>>((ref) async {
  ref.watch(dataVersionProvider);
  final month = ref.watch(selectedMonthProvider);
  return ref.watch(transactionRepositoryProvider).getRecent(
        limit: 12,
        month: month,
      );
});

class HistoryFilterNotifier extends Notifier<TransactionFilter> {
  @override
  TransactionFilter build() {
    final now = DateTime.now();
    return TransactionFilter(month: DateTime(now.year, now.month, 1));
  }

  void setMonth(DateTime? month) {
    if (month == null) {
      state = state.copyWith(clearMonth: true);
    } else {
      state = state.copyWith(month: DateTime(month.year, month.month, 1));
    }
  }

  void previousMonth() {
    final current = state.month ?? DateTime.now();
    state = state.copyWith(month: DateTime(current.year, current.month - 1, 1));
  }

  void nextMonth() {
    final current = state.month ?? DateTime.now();
    state = state.copyWith(month: DateTime(current.year, current.month + 1, 1));
  }

  void setWallet(String? walletId) {
    if (walletId == null || walletId.isEmpty) {
      state = state.copyWith(clearWallet: true);
    } else {
      state = state.copyWith(walletId: walletId);
    }
  }

  void setCategory(String? categoryId) {
    if (categoryId == null || categoryId.isEmpty) {
      state = state.copyWith(clearCategory: true);
    } else {
      state = state.copyWith(categoryId: categoryId);
    }
  }

  void setType(String? type) {
    if (type == null || type.isEmpty) {
      state = state.copyWith(clearType: true);
    } else {
      state = state.copyWith(type: type);
    }
  }

  void setQuery(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(clearQuery: true);
    } else {
      state = state.copyWith(query: trimmed);
    }
  }

  void resetFilters({bool keepMonth = true}) {
    final now = DateTime.now();
    state = TransactionFilter(
      month: keepMonth
          ? (state.month ?? DateTime(now.year, now.month, 1))
          : null,
    );
  }

  void apply(TransactionFilter filter) {
    state = filter;
  }
}

final historyFilterProvider =
    NotifierProvider<HistoryFilterNotifier, TransactionFilter>(
  HistoryFilterNotifier.new,
);

final historyTransactionsProvider =
    FutureProvider<List<TransactionItem>>((ref) async {
  ref.watch(dataVersionProvider);
  final filter = ref.watch(historyFilterProvider);
  return ref.watch(transactionRepositoryProvider).getTransactions(filter);
});
