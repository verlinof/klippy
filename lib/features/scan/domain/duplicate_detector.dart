import 'ocr_models.dart';

class DuplicateDetector {
  DuplicateDetector._();

  static final RegExp _punctuationPattern = RegExp(r'[^\p{L}\p{N}\s]+', unicode: true);
  static final RegExp _multiSpacePattern = RegExp(r'\s+');

  static List<ParsedTransaction> markDuplicates(
    List<ParsedTransaction> items,
    List<ExistingTransactionRef> existing, {
    required String targetWalletId,
  }) {
    final scopedExisting = <_ScopedRef>[];
    for (final ref in existing) {
      final effectiveDir = _effectiveRefDirection(ref, targetWalletId);
      if (effectiveDir == null) {
        continue;
      }
      scopedExisting.add(
        _ScopedRef(
          ref: ref,
          effectiveDirection: effectiveDir,
          normalizedTitle: _normalizeTitle(ref.title),
          dayKey: _dateOnly(ref.occurredAt),
        ),
      );
    }

    return items.map((item) {
      final itemDir = _effectiveItemDirection(item);
      final itemNormTitle = _normalizeTitle(item.title);
      final itemDay = _dateOnly(item.occurredAt);

      ExistingTransactionRef? matched;
      for (final candidate in scopedExisting) {
        if (candidate.ref.amount != item.amount) {
          continue;
        }
        if (candidate.effectiveDirection != itemDir) {
          continue;
        }
        final dayDiff = itemDay.difference(candidate.dayKey).inDays.abs();
        if (dayDiff > 1) {
          continue;
        }
        if (_titlesAreSimilar(itemNormTitle, candidate.normalizedTitle)) {
          matched = candidate.ref;
          break;
        }
      }

      if (matched != null) {
        return item.copyWith(
          isDuplicate: true,
          duplicateOfId: matched.id,
          selected: false,
        );
      }

      return item.copyWith(
        isDuplicate: false,
        clearDuplicateOfId: true,
        selected: true,
      );
    }).toList();
  }

  static String? _effectiveRefDirection(
    ExistingTransactionRef ref,
    String targetWalletId,
  ) {
    if (ref.type == 'transfer') {
      if (ref.walletId == targetWalletId) {
        return 'expense';
      }
      if (ref.toWalletId == targetWalletId) {
        return 'income';
      }
      return null;
    }

    if (ref.walletId != targetWalletId) {
      return null;
    }
    return ref.type;
  }

  static String _effectiveItemDirection(ParsedTransaction item) {
    if (item.type == 'income') {
      return 'income';
    }
    return 'expense';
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
    if (a.isEmpty || b.isEmpty) {
      return false;
    }
    if (a == b) {
      return true;
    }

    final shorterLen = a.length < b.length ? a.length : b.length;
    if (shorterLen >= 4 && (a.contains(b) || b.contains(a))) {
      return true;
    }

    final tokensA = a.split(' ').where((t) => t.isNotEmpty).toSet();
    final tokensB = b.split(' ').where((t) => t.isNotEmpty).toSet();
    if (tokensA.isEmpty || tokensB.isEmpty) {
      return false;
    }

    final intersection = tokensA.intersection(tokensB).length;
    final union = tokensA.union(tokensB).length;
    if (union == 0) {
      return false;
    }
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
