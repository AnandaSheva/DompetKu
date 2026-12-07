import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

import 'package:dompet_sheva/core/enums/transaction_type.dart';
import 'package:dompet_sheva/core/helpers/transaction_csv_exporter.dart';
import 'package:dompet_sheva/data/local/database/app_database.dart';
import 'package:dompet_sheva/data/repositories/backup_repository.dart';
import 'package:dompet_sheva/data/repositories/bootstrap_repository.dart';

void main() {
  late AppDatabase db;
  late List<ShareParams> shared;
  late BackupRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    shared = [];
    repo = BackupRepository(
      db,
      share: (params) async {
        shared.add(params);
      },
    );
    await BootstrapRepository(db).ensureSeeded();
  });

  tearDown(() => db.close());

  Future<({int cashId, int bankId, int incomeCatId, int expenseCatId})>
  seedTransactions() async {
    final wallets = await db.walletsDao.getAll();
    final cash = wallets.firstWhere((w) => w.type == 'cash');
    final bank = wallets.firstWhere((w) => w.type == 'bank');
    final incomeCat = (await db.categoriesDao.getByType('income')).first;
    final expenseCat = (await db.categoriesDao.getByType('expense')).first;
    final created = DateTime(2026, 11, 1);

    await db.transactionsDao.add(
      TransactionEntriesCompanion.insert(
        id: const Value(1),
        type: 'income',
        amount: 5000000,
        categoryId: Value(incomeCat.id),
        walletId: bank.id,
        date: DateTime(2026, 11, 1, 8, 30),
        note: const Value('Gaji bulanan'),
        createdAt: created,
        updatedAt: created,
      ),
    );
    await db.transactionsDao.add(
      TransactionEntriesCompanion.insert(
        id: const Value(2),
        type: 'expense',
        amount: 45000,
        categoryId: Value(expenseCat.id),
        walletId: cash.id,
        date: DateTime(2026, 11, 15, 12, 5),
        note: const Value('Makan siang, kopi "panas"'),
        createdAt: created,
        updatedAt: created,
      ),
    );
    await db.transactionsDao.add(
      TransactionEntriesCompanion.insert(
        id: const Value(3),
        type: 'transfer',
        amount: 250000,
        walletId: bank.id,
        transferWalletId: Value(cash.id),
        date: DateTime(2026, 11, 30, 23, 55),
        note: const Value('=SUM(A1:A2)'),
        createdAt: created,
        updatedAt: created,
      ),
    );

    return (
      cashId: cash.id,
      bankId: bank.id,
      incomeCatId: incomeCat.id,
      expenseCatId: expenseCat.id,
    );
  }

  test('builds Excel-ready CSV with UTF-8 BOM, headers, and sorting', () async {
    await seedTransactions();

    final result = await repo.buildTransactionsCsv(
      now: DateTime(2026, 12, 1, 9, 30, 5),
    );

    expect(result.fileName, 'dompet-sheva-transaksi-20261201-093005.csv');
    expect(result.rowCount, 3);
    expect(result.content.startsWith(TransactionCsvExporter.utf8Bom), isTrue);

    final parsed = csv.decode(
      result.content.substring(TransactionCsvExporter.utf8Bom.length),
    );
    expect(parsed.length, 4);
    expect(parsed[0], TransactionCsvExporter.headers);

    // Sorted descending by date: id 3 (Nov 30), id 2 (Nov 15), id 1 (Nov 1)
    expect(parsed[1][0], '3');
    expect(parsed[1][1], '2026-11-30');
    expect(parsed[1][2], '23:55');
    expect(parsed[1][3], 'Transfer');
    expect(parsed[1][4], '');
    expect(parsed[1][7], '250000');
    // Formula injection neutralized
    expect(parsed[1][8], "'=SUM(A1:A2)");

    expect(parsed[2][0], '2');
    expect(parsed[2][1], '2026-11-15');
    expect(parsed[2][2], '12:05');
    expect(parsed[2][3], 'Pengeluaran');
    expect(parsed[2][7], '45000');
    expect(parsed[2][8], 'Makan siang, kopi "panas"');

    expect(parsed[3][0], '1');
    expect(parsed[3][3], 'Pemasukan');
    expect(parsed[3][7], '5000000');
  });

  test('filters by date range (inclusive end day), type, wallet, and query', () async {
    final ids = await seedTransactions();

    // Inclusive end date should include transaction at 23:55 on Nov 30
    final dateFiltered = await repo.buildTransactionsCsv(
      filter: TransactionCsvFilter(
        startDate: DateTime(2026, 11, 15),
        endDate: DateTime(2026, 11, 30),
      ),
    );
    expect(dateFiltered.rowCount, 2);
    expect(
      dateFiltered.fileName,
      'dompet-sheva-transaksi-20261115-20261130.csv',
    );

    // Type filter
    final expenseOnly = await repo.buildTransactionsCsv(
      filter: const TransactionCsvFilter(type: TransactionType.expense),
      now: DateTime(2026, 12, 1, 10, 0, 0),
    );
    expect(expenseOnly.rowCount, 1);
    expect(
      expenseOnly.fileName,
      'dompet-sheva-transaksi-expense-20261201-100000.csv',
    );

    // Wallet filter includes transfers where wallet is destination (cash)
    final cashOnly = await repo.buildTransactionsCsv(
      filter: TransactionCsvFilter(walletId: ids.cashId),
    );
    expect(cashOnly.rowCount, 2);

    // Query filter matches note case-insensitively
    final queryOnly = await repo.buildTransactionsCsv(
      filter: const TransactionCsvFilter(query: 'GAJI'),
    );
    expect(queryOnly.rowCount, 1);
  });

  test('sanitizes formula prefixes including leading whitespace', () {
    expect(TransactionCsvExporter.sanitizeCell('=1+1'), "'=1+1");
    expect(TransactionCsvExporter.sanitizeCell('+cmd'), "'+cmd");
    expect(TransactionCsvExporter.sanitizeCell('-100'), "'-100");
    expect(TransactionCsvExporter.sanitizeCell('@SUM'), "'@SUM");
    expect(TransactionCsvExporter.sanitizeCell('  =HYPERLINK()'), "'  =HYPERLINK()");
    expect(TransactionCsvExporter.sanitizeCell('\t=1'), "'\t=1");
    expect(TransactionCsvExporter.sanitizeCell('Normal text'), 'Normal text');
    expect(TransactionCsvExporter.sanitizeCell(''), '');
  });

  test('exportTransactionsCsv shares UTF-8 CSV file with filename override', () async {
    await seedTransactions();

    final result = await repo.exportTransactionsCsv(
      filter: TransactionCsvFilter(
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 30),
        type: TransactionType.income,
      ),
    );

    expect(result.rowCount, 1);
    expect(shared, hasLength(1));
    final params = shared.single;
    expect(params.files, hasLength(1));
    expect(
      params.fileNameOverrides,
      ['dompet-sheva-transaksi-income-20261101-20261130.csv'],
    );
    final file = params.files!.single;
    expect(file.mimeType, 'text/csv; charset=utf-8');
    final bytes = await file.readAsBytes();
    // UTF-8 BOM bytes: EF BB BF (Dart's utf8.decode strips leading BOM).
    expect(bytes.take(3).toList(), [0xEF, 0xBB, 0xBF]);
    expect(bytes, utf8.encode(result.content));
    expect(
      utf8.decode(bytes),
      result.content.substring(TransactionCsvExporter.utf8Bom.length),
    );
  });
}
