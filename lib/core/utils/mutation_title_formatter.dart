/// Formats bank mutation labels and long descriptions into concise single-line
/// transaction titles (max 3 words by default).
abstract final class MutationTitleFormatter {
  static final RegExp _whitespacePattern = RegExp(r'\s+');
  static final RegExp _genericLabelPattern = RegExp(
    r'^(?:lainnya|other)$',
    caseSensitive: false,
  );
  static final RegExp _bulletSplitPattern = RegExp(r'\s*[·•|]\s*');
  static final RegExp _hyphenSeparatorPattern = RegExp(r'\s+[\-–—]\s+');
  static final RegExp _longDigitsPattern = RegExp(r'^\d{5,}$');
  static final RegExp _onlyPunctuationPattern = RegExp(r'^[\-,.;:–—·•/\\()]+$');
  static final RegExp _trailingNoisePattern = RegExp(r'[,;:\-–—·•…()/]+$');
  static final RegExp _leadingNoisePattern = RegExp(r'^[,;:\-–—·•…()]+');
  static final RegExp _trailingDotsPattern = RegExp(r'\.{2,}$');

  /// Combines a mutation [label] (such as `Pembayaran QRIS`, `E-Wallet`,
  /// `Biaya`, `Transfer`) with up to [maxWords] meaningful words of
  /// [description].
  static String combine({
    required String label,
    required String description,
    int maxWords = 3,
  }) {
    final cleanLabel = _collapse(label);
    final shortDesc = shortenDescription(description, maxWords: maxWords);

    if (shortDesc.isEmpty) {
      return cleanLabel.isEmpty ? 'Transaksi' : shortenStandalone(cleanLabel, maxWords: maxWords);
    }
    if (cleanLabel.isEmpty || _genericLabelPattern.hasMatch(cleanLabel)) {
      return shortDesc;
    }

    final lowerLabel = cleanLabel.toLowerCase();
    final lowerDesc = shortDesc.toLowerCase();
    if (lowerLabel.contains(lowerDesc)) {
      return shortenStandalone(cleanLabel, maxWords: maxWords);
    }
    if (lowerDesc.startsWith(lowerLabel)) {
      return shortDesc;
    }

    return '$cleanLabel - $shortDesc';
  }

  /// Trims any standalone single-line OCR title to at most [maxWords]
  /// meaningful words (default 3) so long receipt sentences never leak into UI.
  static String shortenStandalone(String raw, {int maxWords = 3}) {
    final shortened = shortenDescription(raw, maxWords: maxWords);
    return shortened.isEmpty ? 'Transaksi' : shortened;
  }

  /// Extracts up to [maxWords] clean merchant/counterparty words from a raw
  /// bank mutation description, trimming branch/city suffixes and long
  /// numeric IDs or phone numbers.
  static String shortenDescription(String raw, {int maxWords = 3}) {
    final collapsed = _collapse(raw);
    if (collapsed.isEmpty || maxWords <= 0) return '';

    // Flatten bullet-separated subtitles (e.g. "DANA · 628821") before
    // extracting words.
    var segment = collapsed.split(_bulletSplitPattern).join(' ');

    // Trim trailing location/branch suffixes after a comma when the part
    // before it already has at least 2 words (e.g. "WR. NASI KHAS SUNDA, PGDA").
    final commaIndex = segment.indexOf(',');
    if (commaIndex > 0) {
      final beforeComma = segment.substring(0, commaIndex).trim();
      if (_countMeaningfulWords(beforeComma) >= 2) {
        segment = beforeComma;
      }
    }

    // Trim trailing city/branch suffixes after " - " when the part before it
    // has at least 2 words OR looks like a domain/URL merchant (e.g.
    // "JAGOCOFFEE.COM/ - JAKARTA BARAT"), while keeping bank-prefix recipient
    // names like "BNI - DIN AMALIA SHALIHA".
    final hyphenMatch = _hyphenSeparatorPattern.firstMatch(segment);
    if (hyphenMatch != null) {
      final beforeHyphen = segment.substring(0, hyphenMatch.start).trim();
      final isDomainOrMerchant =
          beforeHyphen.contains('.') || beforeHyphen.contains('/');
      if (_countMeaningfulWords(beforeHyphen) >= 2 || isDomainOrMerchant) {
        segment = beforeHyphen;
      }
    }

    final words = <String>[];
    for (final rawToken in segment.split(' ')) {
      final token = _cleanToken(rawToken);
      if (token.isEmpty) continue;
      words.add(token);
      if (words.length >= maxWords) break;
    }

    return words.join(' ').trim();
  }

  static int _countMeaningfulWords(String text) {
    var count = 0;
    for (final rawToken in text.split(_whitespacePattern)) {
      if (_cleanToken(rawToken).isNotEmpty) count++;
    }
    return count;
  }

  static String _cleanToken(String rawToken) {
    var token = rawToken.trim();
    if (token.isEmpty) return '';
    token = token.replaceAll(_leadingNoisePattern, '');
    token = token.replaceAll(_trailingDotsPattern, '');
    token = token.replaceAll(_trailingNoisePattern, '');
    if (token.isEmpty) return '';
    if (_onlyPunctuationPattern.hasMatch(token)) return '';
    final digitsOnly = token.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.length >= 5 && digitsOnly.length == token.length) {
      return '';
    }
    if (_longDigitsPattern.hasMatch(token)) {
      return '';
    }
    return token;
  }

  static String _collapse(String text) {
    return text.replaceAll(_whitespacePattern, ' ').trim();
  }
}
