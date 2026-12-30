import '../../scan/domain/ocr_models.dart';

/// 1-to-1 same-day duplicate matcher tailored for multi-page monthly PDF
/// statements.
///
/// Unlike single-screenshot matching, a monthly PDF often holds legitimate
/// repeat purchases at the same merchant. Each existing transaction in the
/// database can therefore flag at most one imported row, preferring exact
/// timestamp matches on the same calendar day.
class PdfDuplicateMatcher {
  PdfDuplicateMatcher._();

  static final RegExp _punctuationPattern =
      RegExp(r'[^\p{L}\p{N}\s]+', unicode: true);
  static final RegExp _multiSpacePattern = RegExp(r'\s+');

  static List<ParsedTransaction> markDuplicates(
    List<ParsedTransaction> items,
    List<ExistingTransactionRef> existing, {
    required String targetWalletId,
  }) {
    final scopedExisting = <_ScopedRef>[];
    for (final ref in existing) {
      final effectiveDir = _effectiveRefDirection(ref, targetWalletId);
      if (effectiveDir == null) continue;
      scopedExisting.add(
        _ScopedRef(
          ref: ref,
          effectiveDirection: effectiveDir,
          normalizedTitle: _normalizeTitle(ref.title),
          dayKey: _dateOnly(ref.occurredAt),
        ),
      );
    }

    final candidates = <_MatchCandidate>[];
    for (var itemIdx = 0; itemIdx < items.length; itemIdx++) {
      final item = items[itemIdx];
      final itemDir = _effectiveItemDirection(item);
      final itemNormTitle = _normalizeTitle(item.title);
      final itemDay = _dateOnly(item.occurredAt);
      final itemHasTime = _hasNonMidnightTime(item.occurredAt);

      for (var refIdx = 0; refIdx < scopedExisting.length; refIdx++) {
        final ref = scopedExisting[refIdx];
        if (ref.ref.amount != item.amount) continue;
        if (ref.effectiveDirection != itemDir) continue;
        if (ref.dayKey != itemDay) continue;
        if (!_titlesAreSimilar(itemNormTitle, ref.normalizedTitle)) continue;

        final refHasTime = _hasNonMidnightTime(ref.ref.occurredAt);
        final timeDiffSeconds =
            item.occurredAt.difference(ref.ref.occurredAt).inSeconds.abs();
        final exactTime = itemHasTime && refHasTime && timeDiffSeconds == 0;
        final exactTitle = itemNormTitle == ref.normalizedTitle;

        candidates.add(
          _MatchCandidate(
            itemIndex: itemIdx,
            refIndex: refIdx,
            exactTime: exactTime,
            timeDiffSeconds: timeDiffSeconds,
            exactTitle: exactTitle,
          ),
        );
      }
    }

    candidates.sort((a, b) {
      if (a.exactTime != b.exactTime) {
        return a.exactTime ? -1 : 1;
      }
      final timeCmp = a.timeDiffSeconds.compareTo(b.timeDiffSeconds);
      if (timeCmp != 0) return timeCmp;
      if (a.exactTitle != b.exactTitle) {
        return a.exactTitle ? -1 : 1;
      }
      return a.itemIndex.compareTo(b.itemIndex);
    });

    final usedItems = <int>{};
    final usedRefs = <int>{};
    final matchedRefByItem = <int, ExistingTransactionRef>{};

    for (final candidate in candidates) {
      if (usedItems.contains(candidate.itemIndex) ||
          usedRefs.contains(candidate.refIndex)) {
        continue;
      }
      usedItems.add(candidate.itemIndex);
      usedRefs.add(candidate.refIndex);
      matchedRefByItem[candidate.itemIndex] =
          scopedExisting[candidate.refIndex].ref;
    }

    return [
      for (var i = 0; i < items.length; i++)
        if (matchedRefByItem.containsKey(i))
          items[i].copyWith(
            isDuplicate: true,
            duplicateOfId: matchedRefByItem[i]!.id,
            selected: false,
          )
        else
          items[i].copyWith(
            isDuplicate: false,
            clearDuplicateOfId: true,
            selected: true,
          ),
    ];
  }

  static String? _effectiveRefDirection(
    ExistingTransactionRef ref,
    String targetWalletId,
  ) {
    if (ref.type == 'transfer') {
      if (ref.walletId == targetWalletId) return 'expense';
      if (ref.toWalletId == targetWalletId) return 'income';
      return null;
    }
    if (ref.walletId != targetWalletId) return null;
    return ref.type;
  }

  static String _effectiveItemDirection(ParsedTransaction item) {
    if (item.type == 'income') return 'income';
    return 'expense';
  }

  static bool _hasNonMidnightTime(DateTime value) {
    return value.hour != 0 || value.minute != 0 || value.second != 0;
  }

  static DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  static String _normalizeTitle(String raw) {
    return raw
        .toLowerCase()
        .replaceAll(_punctuationPattern, ' ')
        .replaceAll(_multiSpacePattern, ' ')
        .trim();
  }

  static bool _titlesAreSimilar(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;

    final shorterLen = a.length < b.length ? a.length : b.length;
    if (shorterLen >= 4 && (a.contains(b) || b.contains(a))) {
      return true;
    }

    final tokensA = a.split(' ').where((t) => t.isNotEmpty).toSet();
    final tokensB = b.split(' ').where((t) => t.isNotEmpty).toSet();
    if (tokensA.isEmpty || tokensB.isEmpty) return false;

    final intersection = tokensA.intersection(tokensB).length;
    final union = tokensA.union(tokensB).length;
    if (union == 0) return false;
    return (intersection / union) >= 0.5;
  }
}

class _ScopedRef {
  const _ScopedRef({
    required this.ref,
    required this.effectiveDirection,
    required this.normalizedTitle,
    required this.dayKey,
  });

  final ExistingTransactionRef ref;
  final String effectiveDirection;
  final String normalizedTitle;
  final DateTime dayKey;
}

class _MatchCandidate {
  const _MatchCandidate({
    required this.itemIndex,
    required this.refIndex,
    required this.exactTime,
    required this.timeDiffSeconds,
    required this.exactTitle,
  });

  final int itemIndex;
  final int refIndex;
  final bool exactTime;
  final int timeDiffSeconds;
  final bool exactTitle;
}
