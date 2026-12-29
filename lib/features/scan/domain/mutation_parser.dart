import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import 'ocr_models.dart';

class MutationParser {
  MutationParser._();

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

  static final RegExp _timePattern = RegExp(
    r'\b([01]?\d|2[0-3]):([0-5]\d)(?::[0-5]\d)?(?:\s*(?:wib|wita|wit))?\b',
    caseSensitive: false,
  );
  static final RegExp _dottedTimePattern = RegExp(
    r'\b([01]?\d|2[0-3])\.([0-5]\d)\s*(?:wib|wita|wit)\b',
    caseSensitive: false,
  );
  static final RegExp _fullDatePattern = RegExp(
    r'\b(\d{1,2})[/\-](\d{1,2})[/\-](\d{2,4})\b',
  );
  static final RegExp _shortDatePattern = RegExp(
    r'\b(\d{1,2})/(\d{1,2})\b',
  );
  static final RegExp _namedDatePattern = RegExp(
    r'\b(\d{1,2})\s+([A-Za-z]{3,10})(?:\s+(\d{2,4}))?\b',
  );
  static final RegExp _monthYearPattern = RegExp(
    r'^\s*([A-Za-z]{3,10})\s+(\d{4})\s*$',
  );
  static final RegExp _relativeTodayPattern = RegExp(
    r'\bhari\s+ini\b',
    caseSensitive: false,
  );
  static final RegExp _relativeYesterdayPattern = RegExp(
    r'\bkemarin\b',
    caseSensitive: false,
  );

  static final RegExp _failedStatusPattern = RegExp(
    r'\b(gagal|dibatalkan|ditolak|failed|cancelled|canceled|expired|kadaluarsa)\b',
    caseSensitive: false,
  );
  static final RegExp _statusBadgePattern = RegExp(
    r'\b(berhasil|selesai|diproses|sukses|lunas|terkirim|diterima)\b',
    caseSensitive: false,
  );

  static final RegExp _percentagePattern = RegExp(r'\b\d+(?:[.,]\d+)?\s*%');
  static final RegExp _phonePattern = RegExp(r'(?:\+62|62|0)8\d{7,12}\b');
  static final RegExp _refContextPattern = RegExp(
    r'\b(?:no\.?\s*ref|ref(?:erensi)?|id\s*trx|trx|va|rek(?:ening)?|inv(?:oice)?)\s*[:#\-]?\s*[A-Z0-9\-]{5,}\b',
    caseSensitive: false,
  );
  static final RegExp _longDigitsPattern = RegExp(r'\b\d{9,}\b');

  static final RegExp _amountCandidatePattern = RegExp(
    r'(?:(DB|CR)\s+)?([+\-−–])?\s*(?:(Rp\.?|IDR)\s*)?([+\-−–])?\s*(\d{1,3}(?:[.,]\d{3})*(?:[.,]\d{3}00|[.,]\d{2})?|\d+(?:[.,]\d{2})?)(?:\s*[⁰¹²³⁴⁵⁶⁷⁸⁹°º]+|\s+00)?\s*(?:,-|,\-)?(?:\s*(DB|CR))?(?![A-Za-z0-9%])',
    caseSensitive: false,
  );
  static final RegExp _superscriptZerosPattern = RegExp(r'[⁰¹²³⁴⁵⁶⁷⁸⁹°º]+');

  static final RegExp _incomeKeywordPattern = RegExp(
    r'\b(kredit|pengkreditan|masuk|terima|gaji|refund|cashback|top\s*up\s+masuk|topup\s+masuk|top\s+up\s+dari|transfer\s+dari|bunga|bonus|dividen)\b',
    caseSensitive: false,
  );
  static final RegExp _expenseKeywordPattern = RegExp(
    r'\b(debit|keluar|bayar|beli|pembayaran|biaya|admin|tarik\s+tunai|transfer\s+ke|qris)\b',
    caseSensitive: false,
  );

  static final RegExp _sectionStartPattern = RegExp(
    r'^(?:bukti\s+transaksi|transaksi|riwayat\s+transaksi|riwayat\s+gopay|mutasi\s+rekening)(?:\s+e[\-\s]?statement)?$',
    caseSensitive: false,
  );
  static final RegExp _hardHeaderPattern = RegExp(
    r'\b(saldo\s+awal|saldo\s+akhir|total\s+saldo|total\s+mutasi|total\s+transaksi|mutasi\s+rekening|riwayat\s+transaksi|riwayat\s+gopay|bni\s+mobile|livin\W+by\s+mandiri|wondr\s+by\s+bni)\b',
    caseSensitive: false,
  );
  static final RegExp _bankBrandOnlyPattern = RegExp(
    r'^(?:pt\.?\s+)?(?:bank\s+mandiri|bank\s+bni|bni|mandiri|gopay)(?:\s+tbk)?$',
    caseSensitive: false,
  );
  static final RegExp _footerNoisePattern = RegExp(
    r'\b(anda\s+telah\s+mencapai\s+akhir|akhir\s+mutasi|akhir\s+transaksi|tidak\s+ada\s+transaksi\s+lagi|e[\-\s]?statement)\b',
    caseSensitive: false,
  );
  static final RegExp _genericTitlePattern = RegExp(
    r'^(?:lainnya|other)$',
    caseSensitive: false,
  );
  static final RegExp _summaryBannerLabelPattern = RegExp(
    r'^(?:total\s+)?(?:pemasukan|pengeluaran|selisih|uang\s+masuk|uang\s+keluar|ringkasan|saldo)(?:\s+bulan\s+ini|\s+rekening|\s+aktif)?\s*:?$',
    caseSensitive: false,
  );
  static final RegExp _chromeLabelPattern = RegExp(
    r'^(?:tanggal|keterangan|nominal|jumlah|saldo|halaman|page|periode|filter|cari\s+transaksi|unduh|export|bagikan|lihat\s+semua|semua\s+transaksi)$',
    caseSensitive: false,
  );
  static final RegExp _trailingBalancePrefixPattern = RegExp(
    r'\b(?:saldo(?:\s+awal|\s+akhir|\s+aktif)?|balance)\s*:?\s*$',
    caseSensitive: false,
  );

  static ParseResult parse(
    List<OcrLine> lines, {
    DateTime? referenceDate,
    List<CategoryKeywordRule> keywordRules = const [],
    DirectionHint Function(OcrRect box)? colorHintForBox,
  }) {
    final now = referenceDate ?? DateTime.now();
    final validLines = lines
        .where((line) => line.text.trim().isNotEmpty)
        .toList(growable: false);

    if (validLines.isEmpty) {
      return const ParseResult(
        detectedBank: BankLayout.generic,
        items: [],
        rawText: '',
      );
    }

    final rows = _clusterRows(validLines);
    final rawText = rows
        .map((row) => row.map((l) => l.text.trim()).join('  '))
        .join('\n');
    final headerText = rows
        .take(3)
        .map((row) => row.map((l) => l.text.trim()).join(' '))
        .join('\n');
    final detectedBank = _detectBankLayout(headerText, rawText);

    final heights = validLines
        .map((l) => l.boundingBox.height)
        .where((h) => h > 0)
        .toList()
      ..sort();
    final medianLineHeight = heights.isEmpty
        ? 20.0
        : heights[heights.length ~/ 2];

    final items = <ParsedTransaction>[];
    final itemHasExplicitDirection = <bool>[];
    var skippedFailedCount = 0;
    var pendingText = <String>[];
    DateTime? currentDate;
    var expectSummaryAmountsNext = false;
    var canAttachToLast = false;
    var lastAttachY = 0.0;
    var sawSectionHeader = false;

    for (final row in rows) {
      final rowText = row.map((l) => l.text.trim()).join(' ').trim();
      if (rowText.isEmpty) {
        continue;
      }
      final rowCenterY =
          row.map((l) => l.boundingBox.centerY).reduce((a, b) => a + b) /
              row.length;

      // Section start header (e.g. Livin' "Transaksi  e-Statement", wondr "Bukti transaksi"):
      // drop account balance card items parsed above it (unsigned, undated).
      if (_sectionStartPattern.hasMatch(rowText)) {
        if (!sawSectionHeader) {
          final onlyHeaderCardItems = items.every(
            (item) => items.indexOf(item) < itemHasExplicitDirection.length &&
                !itemHasExplicitDirection[items.indexOf(item)],
          );
          if (items.isNotEmpty && onlyHeaderCardItems) {
            items.clear();
            itemHasExplicitDirection.clear();
          }
          sawSectionHeader = true;
        }
        pendingText = [];
        canAttachToLast = false;
        expectSummaryAmountsNext = false;
        continue;
      }

      // Skip footer noise and horizontal month-filter pill bars.
      if (_footerNoisePattern.hasMatch(rowText) || _isMonthTabsRow(row)) {
        pendingText = [];
        canAttachToLast = false;
        expectSummaryAmountsNext = false;
        continue;
      }

      // Check summary banner headers (e.g. Mandiri "Pemasukan | Pengeluaran | Selisih").
      if (_isSummaryBannerHeader(row)) {
        expectSummaryAmountsNext = true;
        pendingText = [];
        canAttachToLast = false;
        continue;
      }

      final amountCandidates = _extractAmountCandidates(row);
      final parsedDate = _parseDate(rowText, now);
      final hasFailedStatus = _failedStatusPattern.hasMatch(rowText);

      // Skip standalone summary amount row immediately following a banner header.
      if (expectSummaryAmountsNext && amountCandidates.isNotEmpty) {
        final residual = _stripAmountsAndNoise(rowText, amountCandidates);
        if (residual.isEmpty) {
          expectSummaryAmountsNext = false;
          continue;
        }
      }
      expectSummaryAmountsNext = false;

      // Hard non-transaction headers (saldo awal/akhir, bank title bars, etc.).
      if (_isHardHeader(rowText, amountCandidates)) {
        pendingText = [];
        canAttachToLast = false;
        continue;
      }

      // Row has no rupiah amounts.
      if (amountCandidates.isEmpty) {
        final metadataOnly = _isMetadataOnlyRow(rowText, parsedDate);

        if (hasFailedStatus) {
          // If this row is a trailing status line for the preceding item (GoPay style), drop it.
          if (items.isNotEmpty && metadataOnly) {
            items.removeLast();
            if (itemHasExplicitDirection.isNotEmpty) {
              itemHasExplicitDirection.removeLast();
            }
            skippedFailedCount++;
            pendingText = [];
            canAttachToLast = false;
            continue;
          }
          // Otherwise count this failed text group and skip.
          skippedFailedCount++;
          pendingText = [];
          canAttachToLast = false;
          continue;
        }

        final isPureDateHeader = parsedDate != null &&
            _isDateOnlyHeader(rowText) &&
            !_statusBadgePattern.hasMatch(rowText) &&
            !_timePattern.hasMatch(rowText) &&
            !_dottedTimePattern.hasMatch(rowText);
        if (isPureDateHeader) {
          currentDate = DateTime(
            parsedDate.date.year,
            parsedDate.date.month,
            parsedDate.date.day,
          );
          pendingText = [];
          canAttachToLast = false;
          continue;
        }

        final monthOnly = _parseMonthYearHeader(rowText);
        if (monthOnly != null) {
          currentDate = monthOnly;
          pendingText = [];
          canAttachToLast = false;
          continue;
        }

        if (metadataOnly &&
            items.isNotEmpty &&
            _needsTrailingMetadata(items.last, rowText, parsedDate)) {
          final last = items.removeLast();
          final updatedDate = parsedDate?.date ?? last.occurredAt;
          final updatedConfidence =
              (parsedDate != null && last.confidence == ConfidenceLevel.medium)
                  ? ConfidenceLevel.high
                  : last.confidence;
          items.add(
            last.copyWith(
              occurredAt: updatedDate,
              confidence: updatedConfidence,
              rawLine: '${last.rawLine} | $rowText',
            ),
          );
          if (parsedDate != null) {
            currentDate = DateTime(
              parsedDate.date.year,
              parsedDate.date.month,
              parsedDate.date.day,
            );
          }
          canAttachToLast = false;
          continue;
        }

        if (_isPureNoiseLine(rowText)) {
          continue;
        }

        final cleanedSubtitle = _stripStatusBadges(rowText);
        final hasStatusBadge = _statusBadgePattern.hasMatch(rowText);
        final withinSubtitleGap = (rowCenterY - lastAttachY).abs() <=
            math.max(40.0, 2.5 * medianLineHeight);

        // Attach subtitle lines sitting directly beneath the just-emitted transaction
        // (e.g. wondr "DANA · 628821  Berhasil", Livin' "Pengkreditan gaji",
        // or ATM location lines) instead of shifting them into the next row.
        if (canAttachToLast &&
            items.isNotEmpty &&
            cleanedSubtitle.isNotEmpty &&
            (hasStatusBadge || withinSubtitleGap)) {
          final last = items.removeLast();
          final newTitle = _mergeTitleWithSubtitle(last.title, cleanedSubtitle);
          final matchedRule = _matchCategory(
            title: newTitle,
            type: last.type,
            rules: keywordRules,
          );
          items.add(
            last.copyWith(
              title: newTitle,
              categoryId: matchedRule?.categoryId ?? last.categoryId,
              categoryName: matchedRule?.categoryName ?? last.categoryName,
              rawLine: '${last.rawLine} | $rowText',
            ),
          );
          lastAttachY = rowCenterY;
          if (hasStatusBadge) {
            canAttachToLast = false;
          }
          continue;
        }

        // Accumulate multi-line description context (e.g. BNI "Transfer Ke" line before name/amount).
        if (cleanedSubtitle.isNotEmpty) {
          pendingText.add(cleanedSubtitle);
        }
        continue;
      }

      // Row contains one or more amount candidates.
      final selectedAmount = _selectBestAmount(amountCandidates, detectedBank);
      if (selectedAmount == null) {
        continue;
      }

      if (hasFailedStatus) {
        skippedFailedCount++;
        pendingText = [];
        canAttachToLast = false;
        continue;
      }

      final rowDescription = _cleanDescription(
        rowText,
        amountCandidates,
        parsedDate?.matchedText,
      );
      final combinedParts = <String>[
        ...pendingText,
        if (rowDescription.isNotEmpty) rowDescription,
      ];
      final title = _collapseSpaces(combinedParts.join(' ')).trim();
      final combinedRawLine = [
        ...pendingText,
        rowText,
      ].join(' | ');

      if (title.isEmpty && pendingText.isEmpty) {
        // Standalone unlabeled amount (likely UI chrome or balance).
        continue;
      }

      final effectiveTitle = title.isEmpty ? 'Transaksi' : title;
      final resolvedDate =
          parsedDate?.date ?? currentDate ?? DateTime(now.year, now.month, now.day);
      final hasExplicitDate = parsedDate != null;

      final direction = _resolveDirection(
        selectedAmount: selectedAmount,
        textForKeywords: '$effectiveTitle $rowText',
        colorHintForBox: colorHintForBox,
      );

      final confidence = _resolveConfidence(
        directionSource: direction.source,
        hasExplicitDate: hasExplicitDate,
        hasTitle: title.isNotEmpty,
      );

      final matchedRule = _matchCategory(
        title: effectiveTitle,
        type: direction.type,
        rules: keywordRules,
      );

      items.add(
        ParsedTransaction(
          id: _uuid.v4(),
          title: effectiveTitle,
          amount: selectedAmount.amount,
          type: direction.type,
          categoryId: matchedRule?.categoryId,
          categoryName: matchedRule?.categoryName,
          occurredAt: resolvedDate,
          confidence: confidence,
          rawLine: combinedRawLine,
        ),
      );
      itemHasExplicitDirection.add(
        selectedAmount.explicitDirection != null || hasExplicitDate,
      );
      canAttachToLast = true;
      lastAttachY = rowCenterY;

      if (parsedDate != null) {
        currentDate = DateTime(
          parsedDate.date.year,
          parsedDate.date.month,
          parsedDate.date.day,
        );
      }
      pendingText = [];
    }

    return ParseResult(
      detectedBank: detectedBank,
      items: items,
      rawText: rawText,
      skippedFailedCount: skippedFailedCount,
    );
  }

  static List<List<OcrLine>> _clusterRows(List<OcrLine> lines) {
    final heights = lines
        .map((l) => l.boundingBox.height)
        .where((h) => h > 0)
        .toList()
      ..sort();
    final medianHeight = heights.isEmpty
        ? 20.0
        : heights[heights.length ~/ 2];
    final tolerance = math.max(6.0, 0.55 * medianHeight);

    final sorted = List<OcrLine>.from(lines)
      ..sort((a, b) {
        final cmpY = a.boundingBox.centerY.compareTo(b.boundingBox.centerY);
        if (cmpY != 0) return cmpY;
        return a.boundingBox.left.compareTo(b.boundingBox.left);
      });

    final rows = <List<OcrLine>>[];
    final rowCenters = <double>[];

    for (final line in sorted) {
      final y = line.boundingBox.centerY;
      var assigned = false;

      if (rows.isNotEmpty) {
        final lastCenter = rowCenters.last;
        if ((y - lastCenter).abs() <= tolerance) {
          final lastRow = rows.last;
          lastRow.add(line);
          rowCenters[rowCenters.length - 1] =
              lastRow.map((l) => l.boundingBox.centerY).reduce((a, b) => a + b) /
                  lastRow.length;
          assigned = true;
        }
      }

      if (!assigned) {
        rows.add([line]);
        rowCenters.add(y);
      }
    }

    for (final row in rows) {
      row.sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
    }

    return rows;
  }

  static BankLayout _detectBankLayout(String headerText, String rawText) {
    final header = headerText.toLowerCase();
    final lower = rawText.toLowerCase();

    // 1. Check explicit app/header branding first so merchant names in rows
    // (e.g. "Top Up dari Mandiri" inside GoPay) never hijack bank detection.
    if (header.contains('wondr') ||
        header.contains('bni mobile') ||
        header.contains('taplus') ||
        RegExp(r'\bbni\b').hasMatch(header)) {
      return BankLayout.bni;
    }
    if (header.contains('livin') ||
        header.contains('bank mandiri') ||
        RegExp(r'\bmandiri\b').hasMatch(header)) {
      return BankLayout.mandiri;
    }
    if (header.contains('riwayat gopay') ||
        header.contains('gopay') ||
        header.contains('gojek')) {
      return BankLayout.gopay;
    }

    // 2. Structural clues across full document.
    final dbCrMatches =
        RegExp(r'\b(?:db|cr)\b', caseSensitive: false).allMatches(rawText).length;
    if (dbCrMatches >= 2) {
      return BankLayout.bni;
    }
    if (lower.contains('selisih') &&
        lower.contains('pemasukan') &&
        lower.contains('pengeluaran')) {
      return BankLayout.mandiri;
    }

    // 3. Secondary vocabulary fallback when header was cropped out.
    final gopayScore = RegExp(r'\b(gopay|gojek|gofood|goride|gocar)\b')
        .allMatches(lower)
        .length;
    final bniScore =
        RegExp(r'\b(bni|wondr|taplus)\b').allMatches(lower).length;
    final mandiriScore =
        RegExp(r'\b(livin|mandiri)\b').allMatches(lower).length;

    if (gopayScore > 0 && gopayScore >= bniScore && gopayScore >= mandiriScore) {
      return BankLayout.gopay;
    }
    if (bniScore > 0 && bniScore >= mandiriScore) {
      return BankLayout.bni;
    }
    if (mandiriScore > 0) {
      return BankLayout.mandiri;
    }

    return BankLayout.generic;
  }

  static bool _isSummaryBannerHeader(List<OcrLine> row) {
    if (row.isEmpty) return false;
    var bannerMatches = 0;
    for (final line in row) {
      final text = line.text.trim();
      if (_summaryBannerLabelPattern.hasMatch(text)) {
        bannerMatches++;
      } else {
        return false;
      }
    }
    return bannerMatches >= 1;
  }

  static bool _isMonthTabsRow(List<OcrLine> row) {
    if (row.length < 2) return false;
    var monthCount = 0;
    for (final line in row) {
      final token = line.text.trim().toLowerCase();
      if (_monthMap.containsKey(token)) {
        monthCount++;
      } else if (token.length <= 2 && RegExp(r'^[a-z]+$').hasMatch(token)) {
        // Clipped edge month pill like "kt" (from "Okt").
        continue;
      } else {
        return false;
      }
    }
    return monthCount >= 2;
  }

  static String _mergeTitleWithSubtitle(String title, String subtitle) {
    final cleanSub = _collapseSpaces(subtitle).trim();
    if (cleanSub.isEmpty) return title;
    final cleanTitle = _collapseSpaces(title).trim();
    if (cleanTitle.isEmpty || _genericTitlePattern.hasMatch(cleanTitle)) {
      return cleanSub;
    }
    if (cleanTitle.toLowerCase().contains(cleanSub.toLowerCase())) {
      return cleanTitle;
    }
    return '$cleanTitle · $cleanSub';
  }

  static bool _isHardHeader(String rowText, List<_AmountCandidate> amounts) {
    final trimmed = rowText.trim();
    if (_chromeLabelPattern.hasMatch(trimmed) ||
        _bankBrandOnlyPattern.hasMatch(trimmed)) {
      return true;
    }
    if (_hardHeaderPattern.hasMatch(trimmed)) {
      // Allow rows that happen to contain "saldo" only if there is a signed non-balance transaction amount.
      final hasSignedTx = amounts.any((a) => !a.isBalance && a.explicitDirection != null);
      if (!hasSignedTx) {
        return true;
      }
    }
    if (_summaryBannerLabelPattern.hasMatch(trimmed)) {
      return true;
    }
    return false;
  }

  static bool _isDateOnlyHeader(String rowText) {
    final parsed = _parseDate(rowText, DateTime(2026));
    if (parsed == null) return false;
    var remainder = rowText.replaceAll(parsed.matchedText, ' ');
    remainder = remainder.replaceAll(_timePattern, ' ');
    remainder = remainder.replaceAll(_dottedTimePattern, ' ');
    remainder = remainder.replaceAll(_statusBadgePattern, ' ');
    remainder = remainder.replaceAll(RegExp(r'[\s,\-|•·]+'), '');
    return remainder.isEmpty;
  }

  static bool _isMetadataOnlyRow(String rowText, _ParsedDate? parsedDate) {
    var remainder = rowText;
    if (parsedDate != null) {
      remainder = remainder.replaceAll(parsedDate.matchedText, ' ');
    }
    remainder = remainder.replaceAll(_timePattern, ' ');
    remainder = remainder.replaceAll(_dottedTimePattern, ' ');
    remainder = remainder.replaceAll(_statusBadgePattern, ' ');
    remainder = remainder.replaceAll(_failedStatusPattern, ' ');
    remainder = remainder.replaceAll(RegExp(r'[\s,\-|•·]+'), '');
    return remainder.isEmpty;
  }

  static bool _needsTrailingMetadata(
    ParsedTransaction previous,
    String rowText,
    _ParsedDate? parsedDate,
  ) {
    if (parsedDate != null) {
      return true;
    }
    return _statusBadgePattern.hasMatch(rowText) ||
        _timePattern.hasMatch(rowText) ||
        _dottedTimePattern.hasMatch(rowText);
  }

  static bool _isPureNoiseLine(String rowText) {
    var cleaned = rowText
        .replaceAll(_timePattern, ' ')
        .replaceAll(_dottedTimePattern, ' ')
        .replaceAll(_percentagePattern, ' ')
        .replaceAll(_phonePattern, ' ')
        .replaceAll(_refContextPattern, ' ')
        .replaceAll(_longDigitsPattern, ' ')
        .replaceAll(_statusBadgePattern, ' ')
        .replaceAll(RegExp(r'[\s,\-|•·:./]+'), '');

    if (cleaned.isEmpty) {
      return true;
    }
    // Single-word percentage labels like "Cashback 15%" left as just "Cashback" with no amount.
    if (_percentagePattern.hasMatch(rowText)) {
      return true;
    }
    return false;
  }

  static List<_AmountCandidate> _extractAmountCandidates(List<OcrLine> row) {
    final candidates = <_AmountCandidate>[];

    for (final line in row) {
      final masked = _maskNoiseSpans(line.text);
      for (final match in _amountCandidatePattern.allMatches(masked)) {
        final rawMatch = match.group(0) ?? '';
        final prefixTag = match.group(1)?.toUpperCase();
        final signBefore = match.group(2);
        final currency = match.group(3);
        final signAfter = match.group(4);
        final numberPart = match.group(5) ?? '';
        final suffixTag = match.group(6)?.toUpperCase();

        final hasCurrency = currency != null && currency.isNotEmpty;
        final hasTag = prefixTag != null || suffixTag != null;
        final sign = signBefore ?? signAfter;
        final hasSign = sign != null && sign.isNotEmpty;
        final hasSeparator = numberPart.contains('.') || numberPart.contains(',');

        // Require meaningful monetary cues so random small integers (dates/counts) are ignored.
        if (!hasCurrency && !hasTag && !hasSeparator) {
          continue;
        }
        // Reject ungrouped raw integer that looks like a year or tiny index unless prefixed by Rp/IDR/DB/CR.
        if (!hasCurrency && !hasTag && !numberPart.contains('.') && !numberPart.contains(',')) {
          continue;
        }

        final amount = _parseRupiahNumber(numberPart);
        if (amount == null || amount <= 0) {
          continue;
        }

        final beforeText = line.text.substring(0, match.start);
        final isBalance = _trailingBalancePrefixPattern.hasMatch(beforeText);

        String? explicitDirection;
        if (prefixTag == 'CR' || suffixTag == 'CR' || sign == '+') {
          explicitDirection = 'income';
        } else if (prefixTag == 'DB' ||
            suffixTag == 'DB' ||
            sign == '-' ||
            sign == '−' ||
            sign == '–') {
          explicitDirection = 'expense';
        }

        candidates.add(
          _AmountCandidate(
            rawText: rawMatch.trim(),
            amount: amount,
            boundingBox: line.boundingBox,
            hasCurrency: hasCurrency,
            hasTag: hasTag,
            hasSign: hasSign,
            isBalance: isBalance,
            explicitDirection: explicitDirection,
          ),
        );
      }
    }

    return candidates;
  }

  static String _maskNoiseSpans(String input) {
    String maskWithSpaces(String s, RegExp pattern) {
      return s.replaceAllMapped(pattern, (m) => ' ' * m.group(0)!.length);
    }

    var out = input;
    out = maskWithSpaces(out, _fullDatePattern);
    out = maskWithSpaces(out, _shortDatePattern);
    out = maskWithSpaces(out, _timePattern);
    out = maskWithSpaces(out, _dottedTimePattern);
    out = maskWithSpaces(out, _percentagePattern);
    out = maskWithSpaces(out, _phonePattern);
    out = maskWithSpaces(out, _refContextPattern);
    out = maskWithSpaces(out, _longDigitsPattern);
    return out;
  }

  static _AmountCandidate? _selectBestAmount(
    List<_AmountCandidate> candidates,
    BankLayout detectedBank,
  ) {
    final nonBalance = candidates.where((c) => !c.isBalance).toList();
    final pool = nonBalance.isNotEmpty ? nonBalance : const <_AmountCandidate>[];
    if (pool.isEmpty) {
      return null;
    }

    if (pool.length == 1) {
      return pool.first;
    }

    // Priority 1: explicit direction marker (DB/CR/+/-).
    final signed = pool.where((c) => c.explicitDirection != null).toList();
    if (signed.isNotEmpty) {
      return signed.first;
    }

    // Priority 2: explicit currency marker (Rp/IDR).
    final withCurrency = pool.where((c) => c.hasCurrency).toList();
    if (withCurrency.isNotEmpty) {
      return withCurrency.first;
    }

    // Priority 3: BNI / generic multi-column fallback — pick leftmost (delta before running balance).
    final sortedByX = List<_AmountCandidate>.from(pool)
      ..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
    return sortedByX.first;
  }

  static int? _parseRupiahNumber(String raw) {
    final cleaned = raw.trim().replaceAll(_superscriptZerosPattern, '');
    if (cleaned.isEmpty) return null;

    // Livin' by Mandiri superscript ".00" OCR-glued as 5-digit trailing group:
    // e.g. 600.00000 -> 600000, 1.400.00000 -> 1400000.
    final gluedCents = RegExp(r'^(\d{1,3}(?:\.\d{3})*\.\d{3})00$').firstMatch(cleaned);
    if (gluedCents != null) {
      return int.tryParse(gluedCents.group(1)!.replaceAll('.', ''));
    }

    // English format: e.g. 28,000.00 or 1,250,000.00
    if (RegExp(r'^\d{1,3}(?:,\d{3})+(?:\.\d{2})?$').hasMatch(cleaned)) {
      final intPart = cleaned.split('.').first.replaceAll(',', '');
      return int.tryParse(intPart);
    }

    // Indonesian format with decimal cents: e.g. 50.000,00 or 50000,00
    if (RegExp(r'^\d{1,3}(?:\.\d{3})*,\d{2}$').hasMatch(cleaned) ||
        RegExp(r'^\d+,\d{2}$').hasMatch(cleaned)) {
      final intPart = cleaned.split(',').first.replaceAll('.', '');
      return int.tryParse(intPart);
    }

    // Indonesian thousands separator: e.g. 50.000 or 1.250.000
    if (RegExp(r'^\d{1,3}(?:\.\d{3})+$').hasMatch(cleaned)) {
      return int.tryParse(cleaned.replaceAll('.', ''));
    }

    // Plain integer digits (when accompanied by Rp/IDR/DB/CR).
    if (RegExp(r'^\d+$').hasMatch(cleaned)) {
      return int.tryParse(cleaned);
    }

    return null;
  }

  static _ParsedDate? _parseDate(String text, DateTime refDate) {
    if (_relativeTodayPattern.hasMatch(text)) {
      final m = _relativeTodayPattern.firstMatch(text)!;
      final time = _parseTime(text);
      return _ParsedDate(
        date: DateTime(refDate.year, refDate.month, refDate.day, time.$1, time.$2),
        matchedText: m.group(0)!,
      );
    }

    if (_relativeYesterdayPattern.hasMatch(text)) {
      final m = _relativeYesterdayPattern.firstMatch(text)!;
      final y = DateTime(refDate.year, refDate.month, refDate.day)
          .subtract(const Duration(days: 1));
      final time = _parseTime(text);
      return _ParsedDate(
        date: DateTime(y.year, y.month, y.day, time.$1, time.$2),
        matchedText: m.group(0)!,
      );
    }

    final fullMatch = _fullDatePattern.firstMatch(text);
    if (fullMatch != null) {
      final day = int.tryParse(fullMatch.group(1)!);
      final month = int.tryParse(fullMatch.group(2)!);
      var year = int.tryParse(fullMatch.group(3)!);
      if (day != null && month != null && year != null) {
        if (year < 100) year += 2000;
        if (_isValidDate(year, month, day)) {
          final time = _parseTime(text);
          return _ParsedDate(
            date: DateTime(year, month, day, time.$1, time.$2),
            matchedText: fullMatch.group(0)!,
          );
        }
      }
    }

    final namedMatch = _namedDatePattern.firstMatch(text);
    if (namedMatch != null) {
      final day = int.tryParse(namedMatch.group(1)!);
      final monthName = namedMatch.group(2)!.toLowerCase();
      final month = _monthMap[monthName];
      final rawYear = namedMatch.group(3);
      if (day != null && month != null) {
        int year;
        if (rawYear != null) {
          year = int.parse(rawYear);
          if (year < 100) year += 2000;
        } else {
          year = _resolveMissingYear(month, day, refDate);
        }
        if (_isValidDate(year, month, day)) {
          final time = _parseTime(text);
          return _ParsedDate(
            date: DateTime(year, month, day, time.$1, time.$2),
            matchedText: namedMatch.group(0)!,
          );
        }
      }
    }

    final shortMatch = _shortDatePattern.firstMatch(text);
    if (shortMatch != null) {
      final day = int.tryParse(shortMatch.group(1)!);
      final month = int.tryParse(shortMatch.group(2)!);
      if (day != null && month != null && month >= 1 && month <= 12) {
        final year = _resolveMissingYear(month, day, refDate);
        if (_isValidDate(year, month, day)) {
          final time = _parseTime(text);
          return _ParsedDate(
            date: DateTime(year, month, day, time.$1, time.$2),
            matchedText: shortMatch.group(0)!,
          );
        }
      }
    }

    return null;
  }

  static DateTime? _parseMonthYearHeader(String text) {
    final match = _monthYearPattern.firstMatch(text);
    if (match == null) return null;
    final month = _monthMap[match.group(1)!.toLowerCase()];
    final year = int.tryParse(match.group(2)!);
    if (month == null || year == null) return null;
    return DateTime(year, month, 1);
  }

  static (int, int) _parseTime(String text) {
    final m = _timePattern.firstMatch(text) ?? _dottedTimePattern.firstMatch(text);
    if (m == null) return (0, 0);
    return (int.parse(m.group(1)!), int.parse(m.group(2)!));
  }

  static int _resolveMissingYear(int month, int day, DateTime refDate) {
    final candidate = DateTime(refDate.year, month, day);
    final refDateOnly = DateTime(refDate.year, refDate.month, refDate.day);
    if (candidate.isAfter(refDateOnly)) {
      return refDate.year - 1;
    }
    return refDate.year;
  }

  static bool _isValidDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return false;
    final d = DateTime(year, month, day);
    return d.year == year && d.month == month && d.day == day;
  }

  static _DirectionResult _resolveDirection({
    required _AmountCandidate selectedAmount,
    required String textForKeywords,
    required DirectionHint Function(OcrRect box)? colorHintForBox,
  }) {
    if (selectedAmount.explicitDirection != null) {
      return _DirectionResult(
        type: selectedAmount.explicitDirection!,
        source: _DirectionSource.explicit,
      );
    }

    final hasIncomeKeyword = _incomeKeywordPattern.hasMatch(textForKeywords);
    final hasExpenseKeyword = _expenseKeywordPattern.hasMatch(textForKeywords);
    if (hasIncomeKeyword && !hasExpenseKeyword) {
      return const _DirectionResult(
        type: 'income',
        source: _DirectionSource.keyword,
      );
    }
    if (hasExpenseKeyword && !hasIncomeKeyword) {
      return const _DirectionResult(
        type: 'expense',
        source: _DirectionSource.keyword,
      );
    }

    if (colorHintForBox != null) {
      final hint = colorHintForBox(selectedAmount.boundingBox);
      if (hint == DirectionHint.income) {
        return const _DirectionResult(
          type: 'income',
          source: _DirectionSource.colorHint,
        );
      }
      if (hint == DirectionHint.expense) {
        return const _DirectionResult(
          type: 'expense',
          source: _DirectionSource.colorHint,
        );
      }
    }

    return const _DirectionResult(
      type: 'expense',
      source: _DirectionSource.fallback,
    );
  }

  static ConfidenceLevel _resolveConfidence({
    required _DirectionSource directionSource,
    required bool hasExplicitDate,
    required bool hasTitle,
  }) {
    if (directionSource == _DirectionSource.fallback || !hasTitle) {
      return ConfidenceLevel.low;
    }
    if (directionSource == _DirectionSource.colorHint || !hasExplicitDate) {
      return ConfidenceLevel.medium;
    }
    return ConfidenceLevel.high;
  }

  static CategoryKeywordRule? _matchCategory({
    required String title,
    required String type,
    required List<CategoryKeywordRule> rules,
  }) {
    final lowerTitle = title.toLowerCase();
    CategoryKeywordRule? best;
    for (final rule in rules) {
      if (rule.type != type) continue;
      final kw = rule.keyword.trim().toLowerCase();
      if (kw.isEmpty) continue;
      if (lowerTitle.contains(kw)) {
        if (best == null || kw.length > best.keyword.length) {
          best = rule;
        }
      }
    }
    return best;
  }

  static String _stripAmountsAndNoise(
    String text,
    List<_AmountCandidate> amounts,
  ) {
    var out = text;
    for (final candidate in amounts) {
      out = out.replaceAll(candidate.rawText, ' ');
    }
    out = out
        .replaceAll(_timePattern, ' ')
        .replaceAll(_dottedTimePattern, ' ')
        .replaceAll(_statusBadgePattern, ' ')
        .replaceAll(RegExp(r'[\s,\-|•·:]+'), '');
    return out;
  }

  static String _cleanDescription(
    String rowText,
    List<_AmountCandidate> amounts,
    String? matchedDate,
  ) {
    var out = rowText;
    for (final candidate in amounts) {
      out = out.replaceAll(candidate.rawText, ' ');
    }
    if (matchedDate != null) {
      out = out.replaceAll(matchedDate, ' ');
    }
    out = out
        .replaceAll(_timePattern, ' ')
        .replaceAll(_dottedTimePattern, ' ')
        .replaceAll(_refContextPattern, ' ')
        .replaceAll(_statusBadgePattern, ' ')
        .replaceAll(RegExp(r'\b(?:DB|CR)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'\b(?:saldo(?:\s+awal|\s+akhir)?)\b', caseSensitive: false), ' ')
        .replaceAll(RegExp(r'^[\s,\-|•·:/]+|[\s,\-|•·:/]+$'), '');
    return _collapseSpaces(out).trim();
  }

  static String _stripStatusBadges(String text) {
    return _collapseSpaces(
      text.replaceAll(_statusBadgePattern, ' '),
    ).trim();
  }

  static String _collapseSpaces(String text) {
    return text.replaceAll(RegExp(r'\s+'), ' ');
  }
}

class _AmountCandidate {
  const _AmountCandidate({
    required this.rawText,
    required this.amount,
    required this.boundingBox,
    required this.hasCurrency,
    required this.hasTag,
    required this.hasSign,
    required this.isBalance,
    required this.explicitDirection,
  });

  final String rawText;
  final int amount;
  final OcrRect boundingBox;
  final bool hasCurrency;
  final bool hasTag;
  final bool hasSign;
  final bool isBalance;
  final String? explicitDirection;
}

class _ParsedDate {
  const _ParsedDate({
    required this.date,
    required this.matchedText,
  });

  final DateTime date;
  final String matchedText;
}

enum _DirectionSource { explicit, keyword, colorHint, fallback }

class _DirectionResult {
  const _DirectionResult({
    required this.type,
    required this.source,
  });

  final String type;
  final _DirectionSource source;
}
