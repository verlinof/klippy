import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../../../core/utils/mutation_title_formatter.dart';
import '../../scan/domain/ocr_models.dart';
import '../data/pdf_statement_service.dart';

enum StatementFormat { bni, generic }

/// Header metadata, summary banner totals, and balance-reconciliation result
/// extracted from a digital PDF bank statement.
class StatementSummary {
  const StatementSummary({
    this.periodLabel,
    this.accountLabel,
    this.openingBalance,
    this.totalIncome,
    this.totalExpense,
    this.closingBalance,
    this.balanceMatchesRows,
    this.computedNetDelta,
    this.mismatchedRowIds = const {},
  });

  final String? periodLabel;
  final String? accountLabel;
  final int? openingBalance;
  final int? totalIncome;
  final int? totalExpense;
  final int? closingBalance;
  final bool? balanceMatchesRows;
  final int? computedNetDelta;
  final Set<String> mismatchedRowIds;

  bool get hasAnyMetadata =>
      periodLabel != null ||
      accountLabel != null ||
      openingBalance != null ||
      totalIncome != null ||
      totalExpense != null ||
      closingBalance != null;

  StatementSummary copyWith({
    String? periodLabel,
    String? accountLabel,
    int? openingBalance,
    int? totalIncome,
    int? totalExpense,
    int? closingBalance,
    bool? balanceMatchesRows,
    bool clearBalanceMatchesRows = false,
    int? computedNetDelta,
    bool clearComputedNetDelta = false,
    Set<String>? mismatchedRowIds,
  }) {
    return StatementSummary(
      periodLabel: periodLabel ?? this.periodLabel,
      accountLabel: accountLabel ?? this.accountLabel,
      openingBalance: openingBalance ?? this.openingBalance,
      totalIncome: totalIncome ?? this.totalIncome,
      totalExpense: totalExpense ?? this.totalExpense,
      closingBalance: closingBalance ?? this.closingBalance,
      balanceMatchesRows: clearBalanceMatchesRows
          ? null
          : (balanceMatchesRows ?? this.balanceMatchesRows),
      computedNetDelta: clearComputedNetDelta
          ? null
          : (computedNetDelta ?? this.computedNetDelta),
      mismatchedRowIds: mismatchedRowIds ?? this.mismatchedRowIds,
    );
  }
}

class PdfParseResult {
  const PdfParseResult({
    required this.format,
    required this.summary,
    required this.items,
    required this.rawText,
    required this.pageCount,
    this.rowBalances = const {},
  });

  final StatementFormat format;
  final StatementSummary summary;
  final List<ParsedTransaction> items;
  final String rawText;
  final int pageCount;

  /// Map from `ParsedTransaction.id` to the running `Saldo (IDR)` printed on
  /// that row in the PDF statement (used for reactive re-verification on edit).
  final Map<String, int> rowBalances;
}

/// Pure-Dart parser for digital bank statement PDFs, optimized for BNI / wondr
/// `Laporan Mutasi Rekening` multi-page tables with a generic fallback.
class BniPdfParser {
  BniPdfParser._();

  static const _uuid = Uuid();

  static const Map<String, int> _monthMap = {
    'jan': 1,
    'januari': 1,
    'january': 1,
    'feb': 2,
    'februari': 2,
    'february': 2,
    'mar': 3,
    'maret': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'mei': 5,
    'may': 5,
    'jun': 6,
    'juni': 6,
    'june': 6,
    'jul': 7,
    'juli': 7,
    'july': 7,
    'agu': 8,
    'agt': 8,
    'agustus': 8,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'okt': 10,
    'oktober': 10,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'des': 12,
    'desember': 12,
    'dec': 12,
    'december': 12,
  };

  static final RegExp _namedDatePattern = RegExp(
    r'\b(\d{1,2})\s+([A-Za-z]{3,10})\s+(\d{4}|\d{2})(?![:\d])\b',
  );
  static final RegExp _numericDatePattern = RegExp(
    r'\b(\d{1,2})[/\-](\d{1,2})[/\-](\d{2,4})\b',
  );
  static final RegExp _timePattern = RegExp(
    r'\b([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?(?:\s*(?:wib|wita|wit))?\b',
    caseSensitive: false,
  );
  static final RegExp _signedAmountPattern = RegExp(
    r'(?:(DB|DR|CR)\s+)?([+\-−–])?\s*(?:(?:Rp\.?|IDR)\s*)?([+\-−–])?\s*(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d+(?:[.,]\d{2})?)(?:\s*(DB|DR|CR))?',
    caseSensitive: false,
  );
  static final RegExp _plainAmountPattern = RegExp(
    r'^(?:(DB|DR|CR)\s+)?([+\-−–])?\s*(?:(?:Rp\.?|IDR)\s*)?([+\-−–])?\s*(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{2})?|\d+(?:[.,]\d{2})?)(?:\s*(DB|DR|CR))?$',
    caseSensitive: false,
  );
  static final RegExp _pageNumberPattern = RegExp(
    r'^(?:halaman|page|hal\.?)?\s*\d+\s+(?:dari|of|/)\s+\d+$',
    caseSensitive: false,
  );
  static final RegExp _footerPattern = RegExp(
    r'\b(otoritas\s+jasa\s+keuangan|lembaga\s+penjamin\s+simpanan|pt\s+bank\s+negara\s+indonesia|berizin\s+dan\s+diawasi|peserta\s+penjaminan)\b',
    caseSensitive: false,
  );
  static final RegExp _periodPattern = RegExp(
    r'periode\s*:\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _accountPattern = RegExp(
    r'\b((?:TAPLUS|GIRO|TABUNGAN|BNI\s+[A-Z]+)[A-Z\s]*-\s*\d{6,})\b',
    caseSensitive: false,
  );

  static PdfParseResult parse(
    PdfExtractResult extract, {
    List<CategoryKeywordRule> keywordRules = const [],
    DateTime? referenceDate,
  }) {
    var validLines = extract.lines
        .map(
          (line) => PdfPageLine(
            pageIndex: line.pageIndex,
            text: line.text.replaceAll('\u00A0', ' ').trim(),
            left: line.left,
            top: line.top,
            right: line.right,
            bottom: line.bottom,
          ),
        )
        .where((line) => line.text.isNotEmpty)
        .toList(growable: false);

    if (validLines.isEmpty && extract.rawText.trim().isNotEmpty) {
      final rawLines = extract.rawText.replaceAll('\u00A0', ' ').split('\n');
      validLines = [
        for (var i = 0; i < rawLines.length; i++)
          if (rawLines[i].trim().isNotEmpty)
            PdfPageLine(
              pageIndex: 0,
              text: rawLines[i].trim(),
              left: 0,
              top: i * 14.0,
              right: 500,
              bottom: i * 14.0 + 10.0,
            ),
      ];
    }

    if (validLines.isEmpty) {
      return PdfParseResult(
        format: StatementFormat.generic,
        summary: const StatementSummary(),
        items: const [],
        rawText: extract.rawText.trim(),
        pageCount: extract.pageCount,
      );
    }

    final pages = <int, List<PdfPageLine>>{};
    for (final line in validLines) {
      pages.putIfAbsent(line.pageIndex, () => []).add(line);
    }
    final clusteredText = StringBuffer();
    for (final pageIndex in pages.keys.toList()..sort()) {
      for (final row in _clusterPageRows(pages[pageIndex]!)) {
        clusteredText.writeln(row.map((l) => l.text.trim()).join(' '));
      }
    }
    final isBni = _isBniStatement(clusteredText.toString().toLowerCase());

    if (isBni) {
      final bniResult = _parseBniStatement(
        extract: extract,
        lines: validLines,
        keywordRules: keywordRules,
      );
      if (bniResult.items.isNotEmpty) {
        return bniResult;
      }
      final fallback = _parseGenericStatement(
        extract: extract,
        lines: validLines,
        keywordRules: keywordRules,
        referenceDate: referenceDate,
      );
      if (fallback.items.isNotEmpty) {
        return PdfParseResult(
          format: StatementFormat.bni,
          summary: bniResult.summary,
          items: fallback.items,
          rawText: bniResult.rawText,
          pageCount: bniResult.pageCount,
        );
      }
      return bniResult;
    }

    return _parseGenericStatement(
      extract: extract,
      lines: validLines,
      keywordRules: keywordRules,
      referenceDate: referenceDate,
    );
  }

  /// Recomputes aggregate and row-by-row running-balance consistency against
  /// PDF-originated rows (ignoring selection state and manually added drafts).
  static StatementSummary verifyBalances(
    StatementSummary summary,
    List<ParsedTransaction> pdfRows, {
    Map<String, int> rowBalances = const {},
  }) {
    if (pdfRows.isEmpty &&
        summary.openingBalance == null &&
        summary.closingBalance == null) {
      return summary.copyWith(
        clearBalanceMatchesRows: true,
        clearComputedNetDelta: true,
        mismatchedRowIds: const {},
      );
    }

    var netDelta = 0;
    for (final row in pdfRows) {
      netDelta += row.type == 'income' ? row.amount : -row.amount;
    }

    final mismatched = <String>{};
    int? prevBalance = summary.openingBalance;
    var checkedAnyRunningBalance = false;

    for (final row in pdfRows) {
      final printedBalance = rowBalances[row.id];
      final signedDelta = row.type == 'income' ? row.amount : -row.amount;

      if (printedBalance != null) {
        if (prevBalance != null) {
          checkedAnyRunningBalance = true;
          final expected = prevBalance + signedDelta;
          if (expected != printedBalance) {
            mismatched.add(row.id);
          }
        }
        prevBalance = printedBalance;
      } else if (prevBalance != null) {
        prevBalance = prevBalance + signedDelta;
      }
    }

    bool? aggregateMatch;
    if (summary.openingBalance != null && summary.closingBalance != null) {
      aggregateMatch =
          summary.openingBalance! + netDelta == summary.closingBalance!;
    }

    bool? balanceMatchesRows;
    if (checkedAnyRunningBalance || aggregateMatch != null) {
      balanceMatchesRows =
          mismatched.isEmpty && (aggregateMatch ?? true);
    }

    return summary.copyWith(
      balanceMatchesRows: balanceMatchesRows,
      clearBalanceMatchesRows: balanceMatchesRows == null,
      computedNetDelta: netDelta,
      mismatchedRowIds: mismatched,
    );
  }

  static bool _isBniStatement(String lowerText) {
    final hasHeader = lowerText.contains('laporan mutasi rekening') ||
        (lowerText.contains('tanggal & waktu') &&
            lowerText.contains('rincian transaksi'));
    final hasBniBrand = RegExp(r'\bbni\b').hasMatch(lowerText) ||
        lowerText.contains('bank negara indonesia') ||
        lowerText.contains('taplus') ||
        lowerText.contains('wondr');
    return hasHeader && hasBniBrand;
  }

  static PdfParseResult _parseBniStatement({
    required PdfExtractResult extract,
    required List<PdfPageLine> lines,
    required List<CategoryKeywordRule> keywordRules,
  }) {
    final pages = <int, List<PdfPageLine>>{};
    for (final line in lines) {
      pages.putIfAbsent(line.pageIndex, () => []).add(line);
    }
    final pageIndices = pages.keys.toList()..sort();

    String? periodLabel;
    String? accountLabel;
    int? openingBalance;
    int? totalIncome;
    int? totalExpense;
    int? closingBalance;

    _BniColumnBounds? columnBounds;
    final items = <ParsedTransaction>[];
    final rowBalances = <String, int>{};
    final rawRows = <String>[];

    for (final pageIndex in pageIndices) {
      final pageRows = _clusterPageRows(pages[pageIndex]!);
      _BniRowDraft? current;
      bool pendingSummaryValues = false;
      List<({String key, double centerX})> summaryHeaders = const [];

      void flushCurrent() {
        final draft = current;
        if (draft == null) return;
        final built = _finalizeBniDraft(draft, keywordRules);
        if (built != null) {
          items.add(built.tx);
          if (built.balance != null) {
            rowBalances[built.tx.id] = built.balance!;
          }
        }
        current = null;
      }

      for (final row in pageRows) {
        final rowText = row.map((l) => l.text.trim()).join(' ').trim();
        if (rowText.isEmpty) continue;
        rawRows.add(row.map((l) => l.text.trim()).join('  '));

        // Skip footer disclaimers and page numbers.
        if (_footerPattern.hasMatch(rowText) ||
            _pageNumberPattern.hasMatch(rowText)) {
          flushCurrent();
          continue;
        }

        // Capture period & account metadata strictly in the pre-table header area.
        final inHeaderArea =
            columnBounds == null && items.isEmpty && current == null;
        if (inHeaderArea) {
          var consumedMetadata = false;
          for (final seg in row) {
            final segText = seg.text.trim();
            if (periodLabel == null) {
              final periodMatch = _periodPattern.firstMatch(segText);
              if (periodMatch != null) {
                periodLabel = periodMatch.group(1)?.trim();
                consumedMetadata = true;
                continue;
              }
            }
            if (accountLabel == null) {
              final accountMatch = _accountPattern.firstMatch(segText);
              if (accountMatch != null) {
                accountLabel =
                    _collapseSpaces(accountMatch.group(1)!).toUpperCase();
                consumedMetadata = true;
              }
            }
          }
          if (consumedMetadata) {
            continue;
          }
        }

        // Capture summary banner headers (Saldo Awal / Total Pemasukan / ...).
        final detectedSummaryHeaders = _matchSummaryHeaderRow(row);
        if (detectedSummaryHeaders.isNotEmpty) {
          summaryHeaders = detectedSummaryHeaders;
          pendingSummaryValues = true;
          continue;
        }

        if (pendingSummaryValues && summaryHeaders.isNotEmpty) {
          final matchedAny = _assignSummaryValues(
            row: row,
            headers: summaryHeaders,
            onOpening: (v) => openingBalance ??= v,
            onIncome: (v) => totalIncome ??= v,
            onExpense: (v) => totalExpense ??= v,
            onClosing: (v) => closingBalance ??= v,
          );
          if (matchedAny) {
            pendingSummaryValues = false;
            summaryHeaders = const [];
            continue;
          }
        }

        // Detect column headers row to calibrate / refresh x-boundaries.
        final detectedBounds = _detectBniColumnBounds(row);
        if (detectedBounds != null) {
          flushCurrent();
          columnBounds = detectedBounds;
          pendingSummaryValues = false;
          summaryHeaders = const [];
          continue;
        }

        // Skip table "Saldo Awal" / "Saldo Akhir" summary rows.
        if (RegExp(r'^saldo\s+awal\b', caseSensitive: false).hasMatch(rowText)) {
          flushCurrent();
          if (openingBalance == null) {
            final lastAmount = _extractTrailingPositiveAmount(row);
            if (lastAmount != null) openingBalance = lastAmount;
          }
          continue;
        }
        if (RegExp(r'^saldo\s+akhir\b', caseSensitive: false).hasMatch(rowText)) {
          flushCurrent();
          continue;
        }

        final bounds = columnBounds ?? _defaultBniColumnBounds(pages[pageIndex]!);
        final dateStart = _extractRowStartDate(row, bounds);

        if (dateStart != null) {
          flushCurrent();
          current = _BniRowDraft(
            date: dateStart.date,
            rawParts: [rowText],
          );
          _absorbRowIntoDraft(current!, row, bounds, skipDateText: dateStart.raw);
          continue;
        }

        // Continuation line belonging to the active transaction row.
        if (current != null) {
          final hasContinuation = _timePattern.hasMatch(rowText) ||
              row.any((l) {
                final col = _classifyColumn(l, bounds);
                if (col == _BniColumn.details) return true;
                if (col == _BniColumn.nominal && current!.amount == null) {
                  return _parsePlainAmount(l.text) != null;
                }
                if (col == _BniColumn.balance && current!.balance == null) {
                  return _parsePlainAmount(l.text) != null;
                }
                return false;
              });
          if (hasContinuation) {
            current!.rawParts.add(rowText);
            _absorbRowIntoDraft(current!, row, bounds);
          }
        }
      }

      flushCurrent();
    }

    final initialSummary = StatementSummary(
      periodLabel: periodLabel,
      accountLabel: accountLabel,
      openingBalance: openingBalance,
      totalIncome: totalIncome,
      totalExpense: totalExpense,
      closingBalance: closingBalance,
    );

    final verifiedSummary = verifyBalances(
      initialSummary,
      items,
      rowBalances: rowBalances,
    );

    final adjustedItems = [
      for (final item in items)
        if (verifiedSummary.mismatchedRowIds.contains(item.id))
          item.copyWith(confidence: ConfidenceLevel.low)
        else
          item,
    ];

    return PdfParseResult(
      format: StatementFormat.bni,
      summary: verifiedSummary,
      items: adjustedItems,
      rawText: rawRows.join('\n').trim().isNotEmpty
          ? rawRows.join('\n').trim()
          : extract.rawText.trim(),
      pageCount: extract.pageCount,
      rowBalances: rowBalances,
    );
  }

  static PdfParseResult _parseGenericStatement({
    required PdfExtractResult extract,
    required List<PdfPageLine> lines,
    required List<CategoryKeywordRule> keywordRules,
    DateTime? referenceDate,
  }) {
    final pages = <int, List<PdfPageLine>>{};
    for (final line in lines) {
      pages.putIfAbsent(line.pageIndex, () => []).add(line);
    }
    final pageIndices = pages.keys.toList()..sort();

    final items = <ParsedTransaction>[];
    final rawRows = <String>[];
    final fallbackDate = referenceDate ?? DateTime.now();

    for (final pageIndex in pageIndices) {
      final pageRows = _clusterPageRows(pages[pageIndex]!);
      DateTime? pendingDate;
      int pendingHour = 0;
      int pendingMinute = 0;
      int pendingSecond = 0;
      final pendingDescParts = <String>[];
      final pendingRawParts = <String>[];

      void clearPending() {
        pendingDate = null;
        pendingHour = 0;
        pendingMinute = 0;
        pendingSecond = 0;
        pendingDescParts.clear();
        pendingRawParts.clear();
      }

      void emitItem({
        required DateTime date,
        required int hour,
        required int minute,
        required int second,
        required String rawDescription,
        required ({int amount, String type, String raw}) amountInfo,
        required String rawLine,
      }) {
        final description = _collapseSpaces(rawDescription).trim().isEmpty
            ? 'Transaksi'
            : _collapseSpaces(rawDescription).trim();
        final matchedRule = _matchCategory(
          text: description,
          type: amountInfo.type,
          rules: keywordRules,
        );
        items.add(
          ParsedTransaction(
            id: _uuid.v4(),
            title: description,
            amount: amountInfo.amount,
            type: amountInfo.type,
            categoryId: matchedRule?.categoryId,
            categoryName: matchedRule?.categoryName,
            occurredAt: DateTime(
              date.year == 0 ? fallbackDate.year : date.year,
              date.month,
              date.day,
              hour,
              minute,
              second,
            ),
            confidence: ConfidenceLevel.medium,
            rawLine: rawLine,
          ),
        );
      }

      for (final row in pageRows) {
        final rowText = row.map((l) => l.text.trim()).join(' ').trim();
        if (rowText.isEmpty) continue;
        rawRows.add(rowText);
        if (_footerPattern.hasMatch(rowText) ||
            _pageNumberPattern.hasMatch(rowText)) {
          clearPending();
          continue;
        }

        final parsedDate = _parseAnyDate(rowText);
        final amountInfo = _extractSignedAmountFromText(rowText);
        final timeMatch = _timePattern.firstMatch(rowText);

        if (parsedDate != null && amountInfo != null) {
          clearPending();
          var description = rowText
              .replaceAll(parsedDate.raw, ' ')
              .replaceAll(amountInfo.raw, ' ');
          if (timeMatch != null) {
            description = description.replaceAll(timeMatch.group(0)!, ' ');
          }
          emitItem(
            date: parsedDate.date,
            hour: timeMatch != null ? int.parse(timeMatch.group(1)!) : 0,
            minute: timeMatch != null ? int.parse(timeMatch.group(2)!) : 0,
            second: timeMatch?.group(3) != null
                ? int.parse(timeMatch!.group(3)!)
                : 0,
            rawDescription: description,
            amountInfo: amountInfo,
            rawLine: rowText,
          );
          continue;
        }

        if (parsedDate != null) {
          clearPending();
          pendingDate = parsedDate.date;
          pendingHour = timeMatch != null ? int.parse(timeMatch.group(1)!) : 0;
          pendingMinute = timeMatch != null ? int.parse(timeMatch.group(2)!) : 0;
          pendingSecond = timeMatch?.group(3) != null
              ? int.parse(timeMatch!.group(3)!)
              : 0;
          var description = rowText.replaceAll(parsedDate.raw, ' ');
          if (timeMatch != null) {
            description = description.replaceAll(timeMatch.group(0)!, ' ');
          }
          description = _collapseSpaces(description).trim();
          if (description.isNotEmpty) {
            pendingDescParts.add(description);
          }
          pendingRawParts.add(rowText);
          continue;
        }

        if (pendingDate != null && amountInfo != null) {
          var description = rowText.replaceAll(amountInfo.raw, ' ');
          if (timeMatch != null) {
            if (pendingHour == 0 && pendingMinute == 0) {
              pendingHour = int.parse(timeMatch.group(1)!);
              pendingMinute = int.parse(timeMatch.group(2)!);
              pendingSecond = timeMatch.group(3) != null
                  ? int.parse(timeMatch.group(3)!)
                  : 0;
            }
            description = description.replaceAll(timeMatch.group(0)!, ' ');
          }
          description = _collapseSpaces(description).trim();
          if (description.isNotEmpty) {
            pendingDescParts.add(description);
          }
          pendingRawParts.add(rowText);
          emitItem(
            date: pendingDate!,
            hour: pendingHour,
            minute: pendingMinute,
            second: pendingSecond,
            rawDescription: pendingDescParts.join(' '),
            amountInfo: amountInfo,
            rawLine: pendingRawParts.join(' | '),
          );
          clearPending();
          continue;
        }

        if (pendingDate != null && pendingDescParts.length < 3) {
          var description = rowText;
          if (timeMatch != null) {
            if (pendingHour == 0 && pendingMinute == 0) {
              pendingHour = int.parse(timeMatch.group(1)!);
              pendingMinute = int.parse(timeMatch.group(2)!);
              pendingSecond = timeMatch.group(3) != null
                  ? int.parse(timeMatch.group(3)!)
                  : 0;
            }
            description = description.replaceAll(timeMatch.group(0)!, ' ');
          }
          description = _collapseSpaces(description).trim();
          if (description.isNotEmpty) {
            pendingDescParts.add(description);
          }
          pendingRawParts.add(rowText);
        }
      }
    }

    return PdfParseResult(
      format: StatementFormat.generic,
      summary: const StatementSummary(),
      items: items,
      rawText: rawRows.join('\n').trim().isNotEmpty
          ? rawRows.join('\n').trim()
          : extract.rawText.trim(),
      pageCount: extract.pageCount,
    );
  }

  static List<List<PdfPageLine>> _clusterPageRows(List<PdfPageLine> pageLines) {
    final heights = pageLines
        .map((l) => l.height)
        .where((h) => h > 0)
        .toList()
      ..sort();
    final medianHeight = heights.isEmpty ? 10.0 : heights[heights.length ~/ 2];
    final tolerance = math.max(4.0, medianHeight * 0.6);

    final sorted = List<PdfPageLine>.from(pageLines)
      ..sort((a, b) {
        final cmpY = a.centerY.compareTo(b.centerY);
        if (cmpY != 0) return cmpY;
        return a.left.compareTo(b.left);
      });

    final rows = <List<PdfPageLine>>[];
    final centers = <double>[];

    for (final line in sorted) {
      if (rows.isNotEmpty && (line.centerY - centers.last).abs() <= tolerance) {
        final lastRow = rows.last;
        lastRow.add(line);
        centers[centers.length - 1] =
            lastRow.map((l) => l.centerY).reduce((a, b) => a + b) /
                lastRow.length;
      } else {
        rows.add([line]);
        centers.add(line.centerY);
      }
    }

    for (final row in rows) {
      row.sort((a, b) => a.left.compareTo(b.left));
    }

    // Merge horizontally adjacent word-level segments on the same baseline so
    // cells like "Tanggal" "&" "Waktu" or "Pembayaran" "Qris" stay unified.
    final mergeGap = math.max(10.0, medianHeight * 1.1);
    return [
      for (final row in rows) _mergeAdjacentSegments(row, mergeGap),
    ];
  }

  static List<PdfPageLine> _mergeAdjacentSegments(
    List<PdfPageLine> sortedRow,
    double maxGap,
  ) {
    if (sortedRow.length <= 1) return sortedRow;
    final merged = <PdfPageLine>[];
    var current = sortedRow.first;
    for (final next in sortedRow.skip(1)) {
      final gap = next.left - current.right;
      if (gap <= maxGap) {
        current = PdfPageLine(
          pageIndex: current.pageIndex,
          text: '${current.text.trim()} ${next.text.trim()}',
          left: math.min(current.left, next.left),
          top: math.min(current.top, next.top),
          right: math.max(current.right, next.right),
          bottom: math.max(current.bottom, next.bottom),
        );
      } else {
        merged.add(current);
        current = next;
      }
    }
    merged.add(current);
    return merged;
  }

  static List<({String key, double centerX})> _matchSummaryHeaderRow(
    List<PdfPageLine> row,
  ) {
    final matched = <({String key, double centerX})>[];
    for (final line in row) {
      final lower = line.text.trim().toLowerCase();
      if (lower == 'saldo awal') {
        matched.add((key: 'opening', centerX: line.centerX));
      } else if (lower == 'total pemasukan') {
        matched.add((key: 'income', centerX: line.centerX));
      } else if (lower == 'total pengeluaran') {
        matched.add((key: 'expense', centerX: line.centerX));
      } else if (lower == 'saldo akhir') {
        matched.add((key: 'closing', centerX: line.centerX));
      }
    }
    return matched.length >= 2 ||
            (matched.length == 1 && row.length == 1 && matched.first.key == 'opening')
        ? matched
        : const [];
  }

  static bool _assignSummaryValues({
    required List<PdfPageLine> row,
    required List<({String key, double centerX})> headers,
    required void Function(int) onOpening,
    required void Function(int) onIncome,
    required void Function(int) onExpense,
    required void Function(int) onClosing,
  }) {
    var assigned = 0;
    for (final line in row) {
      final parsed = _parsePlainAmount(line.text);
      if (parsed == null) continue;
      // Match to nearest summary header column by centerX.
      var best = headers.first;
      var bestDist = (line.centerX - best.centerX).abs();
      for (final h in headers.skip(1)) {
        final dist = (line.centerX - h.centerX).abs();
        if (dist < bestDist) {
          best = h;
          bestDist = dist;
        }
      }
      switch (best.key) {
        case 'opening':
          onOpening(parsed.amount);
        case 'income':
          onIncome(parsed.amount);
        case 'expense':
          onExpense(parsed.amount);
        case 'closing':
          onClosing(parsed.amount);
      }
      assigned++;
    }
    return assigned > 0;
  }

  static _BniColumnBounds? _detectBniColumnBounds(List<PdfPageLine> row) {
    PdfPageLine? dateHeader;
    PdfPageLine? detailsHeader;
    PdfPageLine? nominalHeader;
    PdfPageLine? saldoHeader;

    for (final line in row) {
      final lower = line.text.trim().toLowerCase();
      if (lower.contains('tanggal') && lower.contains('waktu')) {
        dateHeader = line;
      } else if (lower.contains('rincian') && lower.contains('transaksi')) {
        detailsHeader = line;
      } else if (lower.contains('nominal')) {
        nominalHeader = line;
      } else if (lower.contains('saldo')) {
        saldoHeader = line;
      }
    }

    if (dateHeader != null &&
        detailsHeader != null &&
        nominalHeader != null &&
        saldoHeader != null) {
      return _BniColumnBounds(
        detailsStartX: (dateHeader.right + detailsHeader.left) / 2,
        nominalStartX: (detailsHeader.right + nominalHeader.left) / 2,
        saldoStartX: (nominalHeader.right + saldoHeader.left) / 2,
      );
    }
    return null;
  }

  static _BniColumnBounds _defaultBniColumnBounds(List<PdfPageLine> pageLines) {
    var maxX = 595.0;
    for (final l in pageLines) {
      if (l.right > maxX) maxX = l.right;
    }
    return _BniColumnBounds(
      detailsStartX: maxX * 0.19,
      nominalStartX: maxX * 0.60,
      saldoStartX: maxX * 0.80,
    );
  }

  static _BniColumn _classifyColumn(PdfPageLine line, _BniColumnBounds bounds) {
    // Saldo is right-aligned so wide balances extend left; use centerX there.
    if (line.centerX >= bounds.saldoStartX) return _BniColumn.balance;
    if (line.left >= bounds.nominalStartX) return _BniColumn.nominal;
    if (line.left >= bounds.detailsStartX) return _BniColumn.details;
    return _BniColumn.date;
  }

  static ({DateTime date, String raw})? _extractRowStartDate(
    List<PdfPageLine> row,
    _BniColumnBounds bounds,
  ) {
    for (final line in row) {
      if (_classifyColumn(line, bounds) != _BniColumn.date) continue;
      final parsed = _parseAnyDate(line.text);
      if (parsed != null) return parsed;
    }
    return null;
  }

  static void _absorbRowIntoDraft(
    _BniRowDraft draft,
    List<PdfPageLine> row,
    _BniColumnBounds bounds, {
    String? skipDateText,
  }) {
    for (final line in row) {
      final text = line.text.trim();
      if (text.isEmpty) continue;
      switch (_classifyColumn(line, bounds)) {
        case _BniColumn.date:
          if (skipDateText != null && text == skipDateText) continue;
          final tm = _timePattern.firstMatch(text);
          if (tm != null && !draft.hasTime) {
            draft.hour = int.parse(tm.group(1)!);
            draft.minute = int.parse(tm.group(2)!);
            draft.second = tm.group(3) != null ? int.parse(tm.group(3)!) : 0;
            draft.hasTime = true;
          }
        case _BniColumn.details:
          draft.detailLines.add(text);
        case _BniColumn.nominal:
          final amount = _parsePlainAmount(text);
          if (amount != null && draft.amount == null) {
            draft.amount = amount.amount;
            draft.explicitType = amount.type;
          }
        case _BniColumn.balance:
          final balance = _parsePlainAmount(text);
          if (balance != null && draft.balance == null) {
            draft.balance = balance.amount;
          }
      }
    }
  }

  static ({ParsedTransaction tx, int? balance})? _finalizeBniDraft(
    _BniRowDraft draft,
    List<CategoryKeywordRule> keywordRules,
  ) {
    final amount = draft.amount;
    if (amount == null || amount <= 0) return null;

    final cleanedDetails = draft.detailLines
        .map((s) => _collapseSpaces(s).trim())
        .where((s) => s.isNotEmpty)
        .toList();

    final String title;
    final String keywordSource;
    if (cleanedDetails.length >= 2) {
      final label = cleanedDetails.first;
      final description = cleanedDetails.skip(1).join(' ');
      title = MutationTitleFormatter.combine(
        label: label,
        description: description,
      );
      keywordSource = '$label $description'.trim();
    } else if (cleanedDetails.length == 1) {
      title = cleanedDetails.first;
      keywordSource = title;
    } else {
      title = 'Transaksi';
      keywordSource = '';
    }

    final type = draft.explicitType ?? 'expense';
    final occurredAt = DateTime(
      draft.date.year,
      draft.date.month,
      draft.date.day,
      draft.hour,
      draft.minute,
      draft.second,
    );

    final matchedRule = _matchCategory(
      text: keywordSource,
      type: type,
      rules: keywordRules,
    );

    final confidence = draft.explicitType != null && cleanedDetails.isNotEmpty
        ? ConfidenceLevel.high
        : ConfidenceLevel.medium;

    return (
      tx: ParsedTransaction(
        id: _uuid.v4(),
        title: title,
        note: '',
        amount: amount,
        type: type,
        categoryId: matchedRule?.categoryId,
        categoryName: matchedRule?.categoryName,
        occurredAt: occurredAt,
        confidence: confidence,
        rawLine: draft.rawParts.join(' | '),
      ),
      balance: draft.balance,
    );
  }

  static ({DateTime date, String raw})? _parseNamedDate(String text) {
    final match = _namedDatePattern.firstMatch(text);
    if (match == null) return null;
    final day = int.tryParse(match.group(1)!);
    final monthKey = match.group(2)!.toLowerCase();
    var year = int.tryParse(match.group(3)!);
    final month = _monthMap[monthKey];
    if (day == null || month == null || year == null) return null;
    if (year < 100) year += 2000;
    if (day < 1 || day > 31) return null;
    return (date: DateTime(year, month, day), raw: match.group(0)!);
  }

  static ({DateTime date, String raw})? _parseAnyDate(String text) {
    final named = _parseNamedDate(text);
    if (named != null) return named;

    final numeric = _numericDatePattern.firstMatch(text);
    if (numeric == null) return null;
    final day = int.tryParse(numeric.group(1)!);
    final month = int.tryParse(numeric.group(2)!);
    var year = int.tryParse(numeric.group(3)!);
    if (day == null || month == null || year == null) return null;
    if (year < 100) year += 2000;
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    return (date: DateTime(year, month, day), raw: numeric.group(0)!);
  }

  static ({int amount, String? type})? _parsePlainAmount(String text) {
    var trimmed = text.trim();
    var isParenthesizedNegative = false;
    if (trimmed.startsWith('(') && trimmed.endsWith(')') && trimmed.length > 2) {
      trimmed = trimmed.substring(1, trimmed.length - 1).trim();
      isParenthesizedNegative = true;
    }
    final match = _plainAmountPattern.firstMatch(trimmed);
    if (match == null) return null;
    final prefixTag = match.group(1)?.toUpperCase();
    final sign = match.group(2) ?? match.group(3);
    final numeric = _parseRupiahInteger(match.group(4)!);
    final suffixTag = match.group(5)?.toUpperCase();
    if (numeric == null) return null;

    String? type;
    if (isParenthesizedNegative ||
        prefixTag == 'DB' ||
        prefixTag == 'DR' ||
        suffixTag == 'DB' ||
        suffixTag == 'DR' ||
        sign == '-' ||
        sign == '−' ||
        sign == '–') {
      type = 'expense';
    } else if (prefixTag == 'CR' || suffixTag == 'CR' || sign == '+') {
      type = 'income';
    }
    return (amount: numeric, type: type);
  }

  static ({int amount, String type, String raw})? _extractSignedAmountFromText(
    String text,
  ) {
    for (final match in _signedAmountPattern.allMatches(text)) {
      final prefixTag = match.group(1)?.toUpperCase();
      final signBefore = match.group(2);
      final signAfter = match.group(3);
      final numberPart = match.group(4)!;
      final suffixTag = match.group(5)?.toUpperCase();

      final sign = signBefore ?? signAfter;
      final hasDirection = prefixTag != null ||
          suffixTag != null ||
          (sign != null && sign.isNotEmpty);
      if (!hasDirection) continue;
      if (!numberPart.contains('.') && !numberPart.contains(',')) continue;

      final amount = _parseRupiahInteger(numberPart);
      if (amount == null || amount <= 0) continue;

      final isIncome =
          prefixTag == 'CR' || suffixTag == 'CR' || sign == '+';
      return (
        amount: amount,
        type: isIncome ? 'income' : 'expense',
        raw: match.group(0)!,
      );
    }
    return null;
  }

  static int? _extractTrailingPositiveAmount(List<PdfPageLine> row) {
    for (final line in row.reversed) {
      final parsed = _parsePlainAmount(line.text);
      if (parsed != null && parsed.amount > 0) return parsed.amount;
    }
    return null;
  }

  /// Parses integer whole-rupiah amounts with comma or dot thousands separators,
  /// stripping optional `.00` or `,00` fractional digits without float math.
  static int? _parseRupiahInteger(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    final hasDot = cleaned.contains('.');
    final hasComma = cleaned.contains(',');

    if (hasDot && hasComma) {
      final lastDot = cleaned.lastIndexOf('.');
      final lastComma = cleaned.lastIndexOf(',');
      if (lastDot > lastComma) {
        // e.g. 1,234,567.00
        cleaned = cleaned.substring(0, lastDot);
      } else {
        // e.g. 1.234.567,00
        cleaned = cleaned.substring(0, lastComma);
      }
    } else if (hasComma) {
      final parts = cleaned.split(',');
      if (parts.length == 2 && parts.last.length == 2) {
        cleaned = parts.first;
      }
    } else if (hasDot) {
      final parts = cleaned.split('.');
      if (parts.length == 2 && parts.last.length == 2) {
        cleaned = parts.first;
      }
    }

    final digitsOnly = cleaned.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) return null;
    return int.tryParse(digitsOnly);
  }

  static CategoryKeywordRule? _matchCategory({
    required String text,
    required String type,
    required List<CategoryKeywordRule> rules,
  }) {
    final lower = text.toLowerCase();
    for (final rule in rules) {
      if (rule.type != type) continue;
      final keyword = rule.keyword.trim().toLowerCase();
      if (keyword.isEmpty) continue;
      if (lower.contains(keyword)) return rule;
    }
    return null;
  }

  static String _collapseSpaces(String input) {
    return input.replaceAll(RegExp(r'\s+'), ' ');
  }
}

enum _BniColumn { date, details, nominal, balance }

class _BniColumnBounds {
  const _BniColumnBounds({
    required this.detailsStartX,
    required this.nominalStartX,
    required this.saldoStartX,
  });

  final double detailsStartX;
  final double nominalStartX;
  final double saldoStartX;
}

class _BniRowDraft {
  _BniRowDraft({
    required this.date,
    required this.rawParts,
  });

  final DateTime date;
  int hour = 0;
  int minute = 0;
  int second = 0;
  bool hasTime = false;
  final List<String> detailLines = [];
  int? amount;
  String? explicitType;
  int? balance;
  final List<String> rawParts;
}
