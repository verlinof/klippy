import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../scan/domain/ocr_models.dart';
import '../../transactions/domain/transaction_item.dart';
import '../data/pdf_statement_service.dart';
import '../domain/bni_pdf_parser.dart';
import '../domain/pdf_duplicate_matcher.dart';

/// Immutable UI state for the bulk PDF statement review flow.
class PdfImportState {
  const PdfImportState({
    this.fileName = '',
    this.pageCount = 0,
    this.format = StatementFormat.bni,
    this.summary = const StatementSummary(),
    this.rawText = '',
    this.selectedWalletId,
    this.items = const [],
    this.pdfItemIds = const {},
    this.rowBalances = const {},
    this.isLoading = false,
    this.isSaving = false,
    this.error,
  });

  final String fileName;
  final int pageCount;
  final StatementFormat format;
  final StatementSummary summary;
  final String rawText;
  final String? selectedWalletId;
  final List<ParsedTransaction> items;

  /// IDs of rows originating from the parsed PDF statement so balance
  /// reconciliation ignores manually added drafts.
  final Set<String> pdfItemIds;

  /// Printed running `Saldo (IDR)` keyed by `ParsedTransaction.id`.
  final Map<String, int> rowBalances;

  final bool isLoading;
  final bool isSaving;
  final String? error;

  int get selectedCount => items.where((item) => item.selected).length;

  int get duplicateCount => items.where((item) => item.isDuplicate).length;

  bool get canSave => selectedWalletId != null && selectedCount > 0 && !isSaving;

  PdfImportState copyWith({
    String? fileName,
    int? pageCount,
    StatementFormat? format,
    StatementSummary? summary,
    String? rawText,
    String? selectedWalletId,
    bool clearSelectedWalletId = false,
    List<ParsedTransaction>? items,
    Set<String>? pdfItemIds,
    Map<String, int>? rowBalances,
    bool? isLoading,
    bool? isSaving,
    String? error,
    bool clearError = false,
  }) {
    return PdfImportState(
      fileName: fileName ?? this.fileName,
      pageCount: pageCount ?? this.pageCount,
      format: format ?? this.format,
      summary: summary ?? this.summary,
      rawText: rawText ?? this.rawText,
      selectedWalletId: clearSelectedWalletId
          ? null
          : (selectedWalletId ?? this.selectedWalletId),
      items: items ?? this.items,
      pdfItemIds: pdfItemIds ?? this.pdfItemIds,
      rowBalances: rowBalances ?? this.rowBalances,
      isLoading: isLoading ?? this.isLoading,
      isSaving: isSaving ?? this.isSaving,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Outcome returned by [PdfImportController.saveSelected].
class PdfImportSaveResult {
  const PdfImportSaveResult._({
    required this.success,
    required this.savedCount,
    this.errorMessage,
    this.invalidTransferItemId,
  });

  const PdfImportSaveResult.success(int count)
      : this._(success: true, savedCount: count);

  const PdfImportSaveResult.failure(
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

final pdfStatementServiceProvider = Provider<PdfStatementService>((ref) {
  return const PdfStatementService();
});

final pdfImportControllerProvider =
    NotifierProvider<PdfImportController, PdfImportState>(
  PdfImportController.new,
);

class PdfImportController extends Notifier<PdfImportState> {
  static const _uuid = Uuid();

  @override
  PdfImportState build() => const PdfImportState();

  void reset() {
    state = const PdfImportState();
  }

  /// Parses extracted PDF lines and resets target wallet so the user explicitly
  /// picks the destination account before duplicate checking and saving.
  Future<void> loadFromExtractResult(
    PdfExtractResult result, {
    required String fileName,
    DateTime? referenceDate,
  }) async {
    state = state.copyWith(
      fileName: fileName,
      pageCount: result.pageCount,
      clearSelectedWalletId: true,
      rawText: result.rawText,
      summary: const StatementSummary(),
      items: const [],
      pdfItemIds: const {},
      rowBalances: const {},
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

      final parsed = BniPdfParser.parse(
        result,
        keywordRules: mappedRules,
        referenceDate: referenceDate,
      );

      state = state.copyWith(
        pageCount: parsed.pageCount,
        format: parsed.format,
        summary: parsed.summary,
        rawText: parsed.rawText.isNotEmpty ? parsed.rawText : result.rawText,
        clearSelectedWalletId: true,
        items: parsed.items,
        pdfItemIds: parsed.items.map((item) => item.id).toSet(),
        rowBalances: parsed.rowBalances,
        isLoading: false,
        clearError: true,
      );
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoading: false,
        error: 'Gagal membaca isi PDF mutasi. Silakan coba file lain.',
      );
    }
  }

  /// Sets the destination wallet and runs 1-to-1 same-day duplicate matching
  /// against that wallet's existing transactions (including both transfer sides).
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

      final marked = PdfDuplicateMatcher.markDuplicates(
        state.items,
        existingRefs,
        targetWalletId: walletId,
      );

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

  void selectAll() {
    state = state.copyWith(
      items: [for (final item in state.items) item.copyWith(selected: true)],
    );
  }

  void deselectAll() {
    state = state.copyWith(
      items: [for (final item in state.items) item.copyWith(selected: false)],
    );
  }

  void deselectDuplicates() {
    state = state.copyWith(
      items: [
        for (final item in state.items)
          if (item.isDuplicate) item.copyWith(selected: false) else item,
      ],
    );
  }

  void updateItem(ParsedTransaction updated) {
    final nextItems = [
      for (final item in state.items)
        if (item.id == updated.id) updated else item,
    ];

    final pdfRowsOnly = [
      for (final item in nextItems)
        if (state.pdfItemIds.contains(item.id)) item,
    ];

    final nextSummary = state.format == StatementFormat.bni
        ? BniPdfParser.verifyBalances(
            state.summary,
            pdfRowsOnly,
            rowBalances: state.rowBalances,
          )
        : state.summary;

    state = state.copyWith(
      items: nextItems,
      summary: nextSummary,
    );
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

  Future<PdfImportSaveResult> saveSelected() async {
    final walletId = state.selectedWalletId;
    if (walletId == null || walletId.isEmpty) {
      return const PdfImportSaveResult.failure(
        'Pilih dompet tujuan dulu untuk menyimpan',
      );
    }

    final selectedItems = state.items.where((item) => item.selected).toList();
    if (selectedItems.isEmpty) {
      return const PdfImportSaveResult.failure(
        'Pilih minimal satu transaksi untuk disimpan',
      );
    }

    for (final item in selectedItems) {
      if (item.type == 'transfer') {
        if (item.toWalletId == null || item.toWalletId!.isEmpty) {
          return PdfImportSaveResult.failure(
            'Pilih dompet tujuan untuk transfer "${item.title}"',
            invalidTransferItemId: item.id,
          );
        }
        if (item.toWalletId == walletId) {
          return PdfImportSaveResult.failure(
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
              source: 'pdf',
            ),
          )
          .toList(growable: false);

      final savedCount =
          await ref.read(transactionRepositoryProvider).insertBatch(
                drafts,
                importBatchId: _uuid.v4(),
              );
      try {
        await ref
            .read(preferencesStoreProvider)
            .setString(AppPreferenceKeys.lastWalletId, walletId);
      } catch (_) {
        // Non-fatal preference update; never mask a committed batch insert.
      }

      if (!ref.mounted) {
        return PdfImportSaveResult.success(savedCount);
      }

      ref.read(dataVersionProvider.notifier).increment();
      state = state.copyWith(isSaving: false);
      return PdfImportSaveResult.success(savedCount);
    } catch (_) {
      if (!ref.mounted) {
        return const PdfImportSaveResult.failure(
          'Gagal menyimpan transaksi. Silakan coba lagi.',
        );
      }
      state = state.copyWith(
        isSaving: false,
        error: 'Gagal menyimpan transaksi. Silakan coba lagi.',
      );
      return const PdfImportSaveResult.failure(
        'Gagal menyimpan transaksi. Silakan coba lagi.',
      );
    }
  }
}
