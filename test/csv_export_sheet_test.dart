import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import 'package:dompet_sheva/app/providers/app_providers.dart';
import 'package:dompet_sheva/app/providers/auth_providers.dart';
import 'package:dompet_sheva/app/theme/app_theme.dart';
import 'package:dompet_sheva/data/local/database/app_database.dart';
import 'package:dompet_sheva/data/repositories/app_models.dart';
import 'package:dompet_sheva/data/repositories/backup_repository.dart';
import 'package:dompet_sheva/data/repositories/bootstrap_repository.dart';
import 'package:dompet_sheva/data/repositories/security_repository.dart';
import 'package:dompet_sheva/features/settings/settings_page.dart';
import 'package:dompet_sheva/features/transactions/transactions_page.dart';
import 'package:dompet_sheva/shared/widgets/top_toast.dart';

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  tearDown(() => TopToast.dismiss());

  testWidgets(
    'TransactionsPage opens CsvExportSheet with active filters and exports CSV',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await BootstrapRepository(db).ensureSeeded();

      final wallets = await db.walletsDao.getAll();
      final cash = wallets.firstWhere((w) => w.type == 'cash');
      final bank = wallets.firstWhere((w) => w.type == 'bank');
      final incomeCat = (await db.categoriesDao.getByType('income')).first;
      final expenseCat = (await db.categoriesDao.getByType('expense')).first;
      final now = DateTime.now();

      await db.transactionsDao.add(
        TransactionEntriesCompanion.insert(
          id: const Value(10),
          type: 'income',
          amount: 1000000,
          categoryId: Value(incomeCat.id),
          walletId: bank.id,
          date: now,
          note: const Value('Bonus'),
          createdAt: now,
          updatedAt: now,
        ),
      );
      await db.transactionsDao.add(
        TransactionEntriesCompanion.insert(
          id: const Value(11),
          type: 'expense',
          amount: 25000,
          categoryId: Value(expenseCat.id),
          walletId: cash.id,
          date: now,
          note: const Value('Kopi pagi'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final shared = <ShareParams>[];
      final backupRepo = BackupRepository(
        db,
        share: (params) async => shared.add(params),
      );

      final details = [
        TransactionDetail(
          transaction: (await db.transactionsDao.getById(10))!,
          wallet: bank,
          category: incomeCat,
        ),
        TransactionDetail(
          transaction: (await db.transactionsDao.getById(11))!,
          wallet: cash,
          category: expenseCat,
        ),
      ];

      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            backupRepositoryProvider.overrideWithValue(backupRepo),
            transactionDetailsProvider.overrideWith(
              (ref) => Stream.value(details),
            ),
            walletBalancesProvider.overrideWith(
              (ref) => Stream.value([
                WalletBalance(wallet: cash, balance: 0),
                WalletBalance(wallet: bank, balance: 1000000),
              ]),
            ),
            appSettingsProvider.overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const Scaffold(body: TransactionsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Filter by Pengeluaran on TransactionsPage first
      await tester.ensureVisible(find.text('Pengeluaran'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pengeluaran'));
      await tester.pumpAndSettle();

      // Open CSV export sheet from header button
      await tester.tap(find.byTooltip('Ekspor CSV'));
      await tester.pumpAndSettle();

      expect(find.text('Ekspor Laporan CSV'), findsOneWidget);
      expect(find.text('1 transaksi siap diekspor'), findsOneWidget);

      // Switching to Transfer should show 0 and disable export button
      await tester.ensureVisible(find.text('Transfer').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfer').last);
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada transaksi sesuai filter ini'), findsOneWidget);

      // Switch back to Semua -> 2 transaksi siap diekspor
      await tester.ensureVisible(find.text('Semua').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Semua').last);
      await tester.pumpAndSettle();
      expect(find.text('2 transaksi siap diekspor'), findsOneWidget);

      // Export CSV
      await tester.tap(find.text('Ekspor CSV'));
      await tester.pumpAndSettle();

      expect(shared, hasLength(1));
      expect(
        find.text('2 transaksi berhasil diekspor ke CSV.'),
        findsOneWidget,
      );
      TopToast.dismiss();
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets(
      'SettingsPage opens CsvExportSheet from Data & Cadangan in ${theme.brightness.name}',
      (tester) async {
        final db = AppDatabase(NativeDatabase.memory());
        addTearDown(db.close);
        await BootstrapRepository(db).ensureSeeded();

        final wallets = await db.walletsDao.getAll();
        final cash = wallets.firstWhere((w) => w.type == 'cash');
        final expenseCat = (await db.categoriesDao.getByType('expense')).first;
        final now = DateTime.now();

        await db.transactionsDao.add(
          TransactionEntriesCompanion.insert(
            id: const Value(20),
            type: 'expense',
            amount: 15000,
            categoryId: Value(expenseCat.id),
            walletId: cash.id,
            date: now,
            note: const Value('Parkir'),
            createdAt: now,
            updatedAt: now,
          ),
        );

        final shared = <ShareParams>[];
        final backupRepo = BackupRepository(
          db,
          share: (params) async => shared.add(params),
        );

        final details = [
          TransactionDetail(
            transaction: (await db.transactionsDao.getById(20))!,
            wallet: cash,
            category: expenseCat,
          ),
        ];

        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              backupRepositoryProvider.overrideWithValue(backupRepo),
              currentAccountProvider.overrideWithValue(null),
              appSettingsProvider.overrideWith((ref) => Stream.value(null)),
              securitySettingsProvider.overrideWith(
                (ref) async => const SecuritySettings(
                  pinEnabled: false,
                  biometricEnabled: false,
                  autoLockMinutes: 1,
                  pinLength: 6,
                ),
              ),
              packageInfoProvider.overrideWith(
                (ref) async => PackageInfo(
                  appName: 'DompetKu',
                  packageName: 'id.anandasheva.dompetku',
                  version: '2.0.0',
                  buildNumber: '6001',
                ),
              ),
              transactionDetailsProvider.overrideWith(
                (ref) => Stream.value(details),
              ),
              walletBalancesProvider.overrideWith(
                (ref) => Stream.value([WalletBalance(wallet: cash, balance: 0)]),
              ),
            ],
            child: MaterialApp(
              theme: theme,
              home: const Scaffold(body: SettingsPage()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Data & Cadangan'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Data & Cadangan'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Data & Cadangan'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ekspor Laporan CSV'));
        await tester.pumpAndSettle();

        expect(find.text('1 transaksi siap diekspor'), findsOneWidget);
        expect(find.text('Rentang: Semua tanggal'), findsOneWidget);

        await tester.tap(find.text('Ekspor CSV'));
        await tester.pumpAndSettle();

        expect(shared, hasLength(1));
        expect(
          find.text('1 transaksi berhasil diekspor ke CSV.'),
          findsOneWidget,
        );
        TopToast.dismiss();
        await tester.pump();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
