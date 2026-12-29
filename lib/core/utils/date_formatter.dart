/// Pure-Dart Indonesian date formatting utilities that work without
/// `initializeDateFormatting`.
abstract final class DateFormatter {
  static const List<String> _shortMonths = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  static const List<String> _fullMonths = [
    'Januari',
    'Februari',
    'Maret',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Agustus',
    'September',
    'Oktober',
    'November',
    'Desember',
  ];

  /// Returns `Hari ini`, `Kemarin`, or `28 Des 2026`.
  static String groupLabel(DateTime date, DateTime now) {
    final targetDay = DateTime(date.year, date.month, date.day);
    final today = DateTime(now.year, now.month, now.day);
    final diffDays = today.difference(targetDay).inDays;

    if (diffDays == 0) return 'Hari ini';
    if (diffDays == 1) return 'Kemarin';
    return '${date.day} ${_shortMonths[date.month - 1]} ${date.year}';
  }

  /// Returns a compact month label such as `Des 2026`.
  static String monthLabel(DateTime month) {
    return '${_shortMonths[month.month - 1]} ${month.year}';
  }

  /// Returns a short date label such as `28 Des`.
  static String shortDate(DateTime date) {
    return '${date.day} ${_shortMonths[date.month - 1]}';
  }

  /// Returns a full Indonesian date label such as `28 Desember 2026`.
  static String fullDate(DateTime date) {
    return '${date.day} ${_fullMonths[date.month - 1]} ${date.year}';
  }

  /// Returns a sortable day grouping key (`YYYY-MM-DD`).
  static String dayKey(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}
