import 'date_formatter.dart';

/// Immutable row model for RFC-4180 CSV export.
class CsvExportRow {
  const CsvExportRow({
    required this.date,
    required this.type,
    required this.wallet,
    this.toWallet,
    required this.category,
    required this.title,
    required this.amount,
    required this.source,
    this.note = '',
  });

  final DateTime date;
  final String type;
  final String wallet;
  final String? toWallet;
  final String category;
  final String title;
  final int amount;
  final String source;
  final String note;
}

/// Pure-Dart RFC-4180 CSV serializer for Klippy transaction exports.
abstract final class CsvExporter {
  static const String header =
      'date,type,wallet,to_wallet,category,title,amount,source,note';

  /// Serializes [rows] into an RFC-4180 CSV string with header row.
  static String serialize(List<CsvExportRow> rows) {
    final buffer = StringBuffer(header);

    for (final row in rows) {
      buffer.write('\n');
      final fields = [
        DateFormatter.dayKey(row.date),
        row.type,
        row.wallet,
        row.toWallet ?? '',
        row.category,
        row.title,
        row.amount.toString(),
        row.source,
        row.note,
      ];
      buffer.write(fields.map(_escapeField).join(','));
    }

    return buffer.toString();
  }

  static String _escapeField(String value) {
    final needsQuoting = value.contains(',') ||
        value.contains('"') ||
        value.contains('\n') ||
        value.contains('\r');
    if (!needsQuoting) return value;

    final escaped = value.replaceAll('"', '""');
    return '"$escaped"';
  }
}
