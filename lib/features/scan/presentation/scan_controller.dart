import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../transactions/domain/transaction_item.dart';
import '../data/image_picker_service.dart';
import '../data/mlkit_ocr_service.dart';
import '../domain/duplicate_detector.dart';
import '../domain/mutation_parser.dart';
import '../domain/ocr_models.dart';

/// Immutable UI state for the mutation scan review flow.
class ScanState {
  const ScanState({
    this.imagePath,
    this.rawText = '',
    this.skippedFailedCount = 0,
    this.selectedWalletId,
    this.batchDate,
    this.items = const [],
    this.isLoading = false,
    this.isSaving = false,
    this.error,
  });

  final String? imagePath;
  final String rawText;
  final int skippedFailedCount;
  final String? selectedWalletId;
  final DateTime? batchDate;
  final List<ParsedTransaction> items;
  final bool isLoading;
  final bool isSaving;
  final String? error;

  int get selectedCount => items.length;

  int get duplicateCount => items.where((item) => item.isDuplicate).length;

  bool get canSave => selectedWalletId != null && items.isNotEmpty && !isSaving;

  ScanState copyWith({
    String? imagePath,
    bool clearImagePath = false,
    String? rawText,
    int? skippedFailedCount,
    String? selectedWalletId,
    bool clearSelectedWalletId = false,
    DateTime? batchDate,
    bool clearBatchDate = false,
    List<ParsedTransaction>? items,
    bool? isLoading,
    bool? isSaving,
    String? error,
    bool clearError = false,
  }) {
    return ScanState(
      imagePath: clearImagePath ? null : (imagePath ?? this.imagePath),
      rawText: rawText ?? this.rawText,
      skippedFailedCount: skippedFailedCount ?? this.skippedFailedCount,
      selectedWalletId: clearSelectedWalletId
          ? null
          : (selectedWalletId ?? this.selectedWalletId),
      batchDate: clearBatchDate ? null : (batchDate ?? this.batchDate),
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Outcome returned by [ScanController.saveSelected].
class ScanSaveResult {
  const ScanSaveResult._({
    required this.success,
    required this.savedCount,
    this.errorMessage,
    this.invalidTransferItemId,
  });

  const ScanSaveResult.success(int count)
      : this._(success: true, savedCount: count);

  const ScanSaveResult.failure(
    String message, {
    String? invalidTransferItemId,
  }) : this._(
          success: false,
          savedCount: 0,
          errorMessage: message,
          invalidTransferItemId: invalidTransferItemId,
        );

  final bool success;
  final int savedCount;
  final String? errorMessage;
  final String? invalidTransferItemId;
}

final mlkitOcrServiceProvider = Provider<MlkitOcrService>((ref) {
  return const MlkitOcrService();
});

final imagePickerServiceProvider = Provider<ImagePickerService>((ref) {
  return ImagePickerService();
});

final scanControllerProvider =
    NotifierProvider<ScanController, ScanState>(ScanController.new);

class ScanController extends Notifier<ScanState> {
  static const _uuid = Uuid();

  @override
  ScanState build() => const ScanState();

  void reset() {
    state = const ScanState();
  }

  /// Parses pure OCR text lines into reviewable transactions.
  ///
  /// Always resets [ScanState.selectedWalletId] to `null` so the user
  /// explicitly chooses the destination wallet before duplicate checking and
  /// saving.
  Future<void> loadFromOcrResult(
    OcrImageResult result, {
    String? imagePath,
    DateTime? referenceDate,
  }) async {
    state = state.copyWith(
      imagePath: imagePath,
      clearImagePath: imagePath == null,
      clearSelectedWalletId: true,
      clearBatchDate: true,
      rawText: result.rawText,
      skippedFailedCount: 0,
      items: const [],
      isLoading: true,
      clearError: true,
    );

    try {
      final rawRules =
          await ref.read(categoryRepositoryProvider).getKeywordRules();
      if (!ref.mounted) return;

      final mappedRules = rawRules
          .map(
            (rule) => CategoryKeywordRule(
              categoryId: rule.categoryId,
              categoryName: rule.categoryName,
              type: rule.type,
              keyword: rule.keyword,
            ),
          )
          .toList(growable: false);

      final parsed = MutationParser.parse(
        result.lines,
        referenceDate: referenceDate,
        keywordRules: mappedRules,
        colorHintForBox: null,
      );

      state = state.copyWith(
        rawText: parsed.rawText.isNotEmpty ? parsed.rawText : result.rawText,
        skippedFailedCount: parsed.skippedFailedCount,
        selectedWalletId: null,
        clearSelectedWalletId: true,
        items: parsed.items,
        isLoading: false,
        clearError: true,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Gagal membaca teks dari gambar. Silakan coba gambar lain.',
      );
    }
  }

  /// Runs on-device ML Kit text recognition on [file] and parses the result.
  Future<void> scanImage(
    File file, {
    DateTime? referenceDate,
  }) async {
    state = state.copyWith(
      imagePath: file.path,
      clearSelectedWalletId: true,
      rawText: '',
      skippedFailedCount: 0,
      items: const [],
      isLoading: true,
      clearError: true,
    );

    try {
      final ocrResult = await ref.read(mlkitOcrServiceProvider).processImage(file);
      if (!ref.mounted) return;
      await loadFromOcrResult(
        ocrResult,
        imagePath: file.path,
        referenceDate: referenceDate,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Gagal memproses gambar. Pastikan gambar jelas dan coba lagi.',
      );
    }
  }

  /// Sets the destination wallet explicitly chosen by the user and immediately
  /// re-evaluates duplicate detection against that wallet's transactions
  /// (including both outbound and inbound sides of transfers).
  Future<void> selectTargetWallet(String walletId) async {
    state = state.copyWith(
      selectedWalletId: walletId,
      clearError: true,
    );

    if (state.items.isEmpty) return;

    try {
      final rawRefs = await ref
          .read(transactionRepositoryProvider)
          .getExistingRefsRaw(walletId: walletId);
      if (!ref.mounted || state.selectedWalletId != walletId) return;

      final existingRefs = rawRefs
          .map(
            (tx) => ExistingTransactionRef(
              id: tx.id,
              walletId: tx.walletId,
              toWalletId: tx.toWalletId,
              type: tx.type,
              amount: tx.amount,
              title: tx.title,
              occurredAt: tx.occurredAt,
            ),
          )
          .toList(growable: false);

      final marked = DuplicateDetector.markDuplicates(
        state.items,
        existingRefs,
        targetWalletId: walletId,
      ).map((item) => item.copyWith(selected: true)).toList(growable: false);

      state = state.copyWith(items: marked);
    } catch (_) {
      if (!ref.mounted || state.selectedWalletId != walletId) return;
      state = state.copyWith(
        error: 'Gagal mengecek duplikat untuk dompet yang dipilih.',
      );
    }
  }

  void toggleItem(String id) {
    final updated = [
      for (final item in state.items)
        if (item.id == id) item.copyWith(selected: !item.selected) else item,
    ];
    state = state.copyWith(items: updated);
  }

  /// Removes an OCR row from the review list and returns it with its previous
  /// index so the UI can support a concise Undo action.
  ({ParsedTransaction item, int index})? removeItem(String id) {
    final index = state.items.indexWhere((item) => item.id == id);
    if (index < 0) return null;
    final removed = state.items[index];
    final nextItems = List<ParsedTransaction>.from(state.items)
      ..removeAt(index);
    state = state.copyWith(items: nextItems);
    return (item: removed, index: index);
  }

  void restoreItem(ParsedTransaction item, {int? index}) {
    final nextItems = List<ParsedTransaction>.from(state.items);
    if (index != null && index >= 0 && index <= nextItems.length) {
      nextItems.insert(index, item);
    } else {
      nextItems.add(item);
    }
    state = state.copyWith(items: nextItems);
  }

  int removeDuplicates() {
    final nextItems =
        state.items.where((item) => !item.isDuplicate).toList(growable: false);
    final removedCount = state.items.length - nextItems.length;
    if (removedCount > 0) {
      state = state.copyWith(items: nextItems);
    }
    return removedCount;
  }

  void updateItem(ParsedTransaction updated) {
    final nextItems = [
      for (final item in state.items)
        if (item.id == updated.id) updated else item,
    ];
    final batch = state.batchDate;
    final divergedFromBatch = batch != null &&
        (updated.occurredAt.year != batch.year ||
            updated.occurredAt.month != batch.month ||
            updated.occurredAt.day != batch.day);
    state = state.copyWith(
      items: nextItems,
      clearBatchDate: divergedFromBatch,
    );
  }

  /// Applies a single calendar [date] across every parsed row (preserving any
  /// existing time-of-day) and re-checks duplicates if a wallet is selected.
  Future<void> applyDateToAll(DateTime date) async {
    final normalized = DateTime(date.year, date.month, date.day);
    final nextItems = [
      for (final item in state.items)
        item.copyWith(
          occurredAt: DateTime(
            normalized.year,
            normalized.month,
            normalized.day,
            item.occurredAt.hour,
            item.occurredAt.minute,
            item.occurredAt.second,
          ),
        ),
    ];
    state = state.copyWith(
      batchDate: normalized,
      items: nextItems,
    );
    final walletId = state.selectedWalletId;
    if (walletId != null && walletId.isNotEmpty) {
      await selectTargetWallet(walletId);
    }
  }

  /// Switches the indicator back to per-item editing without discarding the
  /// current row dates.
  void clearBatchDate() {
    state = state.copyWith(clearBatchDate: true);
  }

  void addManualDraft(TransactionDraft draft, {String? categoryName}) {
    final item = ParsedTransaction(
      id: _uuid.v4(),
      title: draft.title,
      amount: draft.amount,
      type: draft.type,
      toWalletId: draft.type == 'transfer' ? draft.toWalletId : null,
      categoryId: draft.type == 'transfer' ? null : draft.categoryId,
      categoryName: draft.type == 'transfer' ? null : categoryName,
      occurredAt: draft.occurredAt,
      confidence: ConfidenceLevel.high,
      note: draft.note,
      isDuplicate: false,
      selected: true,
      rawLine: 'Input manual',
    );
    state = state.copyWith(items: [...state.items, item]);
  }

  Future<ScanSaveResult> saveSelected() async {
    final walletId = state.selectedWalletId;
    if (walletId == null || walletId.isEmpty) {
      return const ScanSaveResult.failure(
        'Pilih dompet tujuan dulu untuk menyimpan',
      );
    }

    final selectedItems = List<ParsedTransaction>.from(state.items);
    if (selectedItems.isEmpty) {
      return const ScanSaveResult.failure(
        'Belum ada transaksi untuk disimpan',
      );
    }

    for (final item in selectedItems) {
      if (item.type == 'transfer') {
        if (item.toWalletId == null || item.toWalletId!.isEmpty) {
          return ScanSaveResult.failure(
            'Pilih dompet tujuan untuk transfer "${item.title}"',
            invalidTransferItemId: item.id,
          );
        }
        if (item.toWalletId == walletId) {
          return ScanSaveResult.failure(
            'Dompet tujuan transfer "${item.title}" harus berbeda dari dompet asal',
            invalidTransferItemId: item.id,
          );
        }
      }
    }

    state = state.copyWith(isSaving: true, clearError: true);

    try {
      final drafts = selectedItems
          .map(
            (item) => TransactionDraft(
              walletId: walletId,
              toWalletId: item.type == 'transfer' ? item.toWalletId : null,
              categoryId: item.type == 'transfer' ? null : item.categoryId,
              type: item.type,
              amount: item.amount,
              title: item.title,
              note: item.note,
              occurredAt: item.occurredAt,
              source: 'ocr',
            ),
          )
          .toList(growable: false);

      final savedCount = await ref.read(transactionRepositoryProvider).insertBatch(
            drafts,
            importBatchId: _uuid.v4(),
          );
      await ref
          .read(preferencesStoreProvider)
          .setString(AppPreferenceKeys.lastWalletId, walletId);

      if (!ref.mounted) {
        return ScanSaveResult.success(savedCount);
      }

      ref.read(dataVersionProvider.notifier).increment();
      state = state.copyWith(isSaving: false);
      return ScanSaveResult.success(savedCount);
    } catch (_) {
      if (!ref.mounted) {
        return const ScanSaveResult.failure(
          'Gagal menyimpan transaksi. Silakan coba lagi.',
        );
      }
      state = state.copyWith(
        isSaving: false,
        error: 'Gagal menyimpan transaksi. Silakan coba lagi.',
      );
      return const ScanSaveResult.failure(
        'Gagal menyimpan transaksi. Silakan coba lagi.',
      );
    }
  }
}
