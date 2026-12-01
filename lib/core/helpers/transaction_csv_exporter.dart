import 'package:csv/csv.dart';

import '../constants/app_constants.dart';
import '../enums/transaction_type.dart';
import '../../data/local/database/app_database.dart';

class TransactionCsvFilter {
  const TransactionCsvFilter({
    this.startDate,
    this.endDate,
    this.type,
    this.walletId,
    this.query,
  });

  final DateTime? startDate;
  final DateTime? endDate;
  final TransactionType? type;
  final int? walletId;
  final String? query;

  String get normalizedQuery => (query ?? '').trim().toLowerCase();

  bool get isEmpty =>
      startDate == null &&
      endDate == null &&
      type == null &&
      walletId == null &&
      normalizedQuery.isEmpty;

  bool matches(
    TransactionEntry transaction, {
    CategoryEntry? category,
    WalletEntry? wallet,
    WalletEntry? transferWallet,
  }) {
    if (startDate != null) {
      final start = DateTime(startDate!.year, startDate!.month, startDate!.day);
      if (transaction.date.isBefore(start)) return false;
    }
    if (endDate != null) {
      final endExclusive = DateTime(
        endDate!.year,
        endDate!.month,
        endDate!.day + 1,
      );
      if (!transaction.date.isBefore(endExclusive)) return false;
    }
    if (type != null && transaction.type != type!.value) {
      return false;
    }
    if (walletId != null &&
        transaction.walletId != walletId &&
        transaction.transferWalletId != walletId) {
      return false;
    }
    final keyword = normalizedQuery;
    if (keyword.isNotEmpty) {
      final haystack = [
        category?.name,
        wallet?.name,
        transferWallet?.name,
        transaction.note,
      ].whereType<String>().join(' ').toLowerCase();
      if (!haystack.contains(keyword)) return false;
    }
    return true;
  }

  TransactionCsvFilter copyWith({
    DateTime? startDate,
    bool clearStartDate = false,
    DateTime? endDate,
    bool clearEndDate = false,
    TransactionType? type,
    bool clearType = false,
    int? walletId,
    bool clearWalletId = false,
    String? query,
    bool clearQuery = false,
  }) {
    return TransactionCsvFilter(
      startDate: clearStartDate ? null : (startDate ?? this.startDate),
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      type: clearType ? null : (type ?? this.type),
      walletId: clearWalletId ? null : (walletId ?? this.walletId),
      query: clearQuery ? null : (query ?? this.query),
    );
  }
}

class TransactionCsvResult {
  const TransactionCsvResult({
    required this.fileName,
    required this.content,
    required this.rowCount,
  });

  final String fileName;
  final String content;
  final int rowCount;
}

class TransactionCsvExporter {
  TransactionCsvExporter._();

  static const utf8Bom = '\uFEFF';

  static const headers = [
    'ID',
    'Tanggal',
    'Waktu',
    'Jenis',
    'Kategori',
    'Dompet',
    'Dompet Tujuan',
    'Nominal (IDR)',
    'Catatan',
  ];

  static const _formulaPrefixes = {'=', '+', '-', '@', '\t', '\r'};

  /// Neutralizes spreadsheet formula injection for untrusted text fields.
  static String sanitizeCell(String value) {
    if (value.isEmpty) return value;
    final trimmed = value.trimLeft();
    if (_formulaPrefixes.contains(value[0]) ||
        (trimmed.isNotEmpty && _formulaPrefixes.contains(trimmed[0]))) {
      return "'$value";
    }
    return value;
  }

  static String formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  static String formatTime(DateTime date) {
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static String buildFileName({TransactionCsvFilter? filter, DateTime? now}) {
    final timestamp = now ?? DateTime.now();
    final parts = <String>[AppConstants.fileSlug, 'transaksi'];
    if (filter?.type != null) {
      parts.add(filter!.type!.value);
    }
    if (filter?.startDate != null && filter?.endDate != null) {
      parts.add(
        '${_compactDate(filter!.startDate!)}-${_compactDate(filter.endDate!)}',
      );
    } else if (filter?.startDate != null) {
      parts.add(_compactDate(filter!.startDate!));
    } else if (filter?.endDate != null) {
      parts.add('sd-${_compactDate(filter!.endDate!)}');
    } else {
      parts.add(_compactTimestamp(timestamp));
    }
    return '${parts.join('-')}.csv';
  }

  static TransactionCsvResult build({
    required List<TransactionEntry> transactions,
    required List<CategoryEntry> categories,
    required List<WalletEntry> wallets,
    TransactionCsvFilter? filter,
    bool includeBom = true,
    DateTime? now,
  }) {
    final categoriesById = {
      for (final category in categories) category.id: category,
    };
    final walletsById = {for (final wallet in wallets) wallet.id: wallet};

    final filtered = [
      for (final transaction in transactions)
        if (filter == null ||
            filter.matches(
              transaction,
              category: categoriesById[transaction.categoryId],
              wallet: walletsById[transaction.walletId],
              transferWallet: walletsById[transaction.transferWalletId],
            ))
          transaction,
    ]..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        return b.id.compareTo(a.id);
      });

    final rows = <List<Object>>[
      headers,
      for (final transaction in filtered)
        [
          transaction.id,
          formatDate(transaction.date),
          formatTime(transaction.date),
          TransactionType.fromValue(transaction.type).label,
          sanitizeCell(categoriesById[transaction.categoryId]?.name ?? ''),
          sanitizeCell(walletsById[transaction.walletId]?.name ?? ''),
          sanitizeCell(walletsById[transaction.transferWalletId]?.name ?? ''),
          transaction.amount,
          sanitizeCell(transaction.note ?? ''),
        ],
    ];

    final encoded = csv.encode(rows);
    final content = includeBom ? '$utf8Bom$encoded' : encoded;

    return TransactionCsvResult(
      fileName: buildFileName(filter: filter, now: now),
      content: content,
      rowCount: filtered.length,
    );
  }

  static String _compactDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year$month$day';
  }

  static String _compactTimestamp(DateTime date) {
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    final second = date.second.toString().padLeft(2, '0');
    return '${_compactDate(date)}-$hour$minute$second';
  }
}
