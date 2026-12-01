import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/constants/app_constants.dart';
import '../../core/helpers/transaction_csv_exporter.dart';
import '../local/database/app_database.dart';
import '../store/finance_store.dart';
import '../local/seed/default_seed_data.dart';

typedef ShareFileAction = Future<void> Function(ShareParams params);

class BackupRepository {
  const BackupRepository(this._database, {ShareFileAction? share})
    : _share = share;

  final FinanceStore _database;
  final ShareFileAction? _share;

  Future<String> exportJson() async {
    final payload = await _backupPayload();
    final name =
        '${AppConstants.fileSlug}-backup-${DateTime.now().millisecondsSinceEpoch}.json';
    final file = _xFile(
      name: name,
      content: const JsonEncoder.withIndent('  ').convert(payload),
      mimeType: 'application/json',
    );
    await _shareFile(
      ShareParams(
        files: [file],
        fileNameOverrides: [name],
        text:
            'Cadangan ${AppConstants.appName}. Simpan file ini di tempat yang aman.',
      ),
    );
    return name;
  }

  Future<TransactionCsvResult> buildTransactionsCsv({
    TransactionCsvFilter? filter,
    bool includeBom = true,
    DateTime? now,
  }) async {
    final transactions = await _database.transactionsDao.getAll();
    final categories = await _database.categoriesDao.getAll();
    final wallets = await _database.walletsDao.getAll();

    return TransactionCsvExporter.build(
      transactions: transactions,
      categories: categories,
      wallets: wallets,
      filter: filter,
      includeBom: includeBom,
      now: now,
    );
  }

  Future<TransactionCsvResult> exportTransactionsCsv({
    TransactionCsvFilter? filter,
    bool includeBom = true,
    DateTime? now,
  }) async {
    final result = await buildTransactionsCsv(
      filter: filter,
      includeBom: includeBom,
      now: now,
    );
    final file = _xFile(
      name: result.fileName,
      content: result.content,
      mimeType: 'text/csv; charset=utf-8',
    );
    await _shareFile(
      ShareParams(
        files: [file],
        fileNameOverrides: [result.fileName],
        text: 'CSV transaksi ${AppConstants.appName}',
      ),
    );
    return result;
  }

  Future<String> exportCsv({TransactionCsvFilter? filter}) async {
    final result = await exportTransactionsCsv(filter: filter);
    return result.fileName;
  }

  Future<void> _shareFile(ShareParams params) {
    final share = _share;
    if (share != null) {
      return share(params);
    }
    return SharePlus.instance.share(params);
  }

  Future<void> importJson() async {
    final preview = await pickImportPreview();
    if (preview == null) return;
    await restoreImport(preview);
  }

  Future<BackupImportPreview?> pickImportPreview() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) {
      return null;
    }

    final bytes = await file.readAsBytes();
    final raw = utf8.decode(bytes);
    final payload = _decodeAndValidate(raw);
    return BackupImportPreview(
      payload: payload,
      transactions: _requiredList(payload, 'transactions').length,
      wallets: _requiredList(payload, 'wallets').length,
      categories: _requiredList(payload, 'categories').length,
      budgets: _requiredList(payload, 'budgets').length,
      recurringBills: _requiredList(payload, 'recurring_bills').length,
      savingsGoals: _requiredList(payload, 'savings_goals').length,
    );
  }

  Future<void> restoreImport(BackupImportPreview preview) async {
    final payload = _decodeAndValidate(jsonEncode(preview.payload));
    await _database.transaction(() async {
      await _database.backupDao.clearUserData();
      await _restore(payload);
    });
    await _database.categoriesDao.mergeFoodAndDrink();
  }

  Future<void> resetData() async {
    await _database.transaction(() async {
      await _database.backupDao.clearUserData();
      final now = DateTime.now();
      await _database.seedDao.insertWallets(DefaultSeedData.wallets(now));
      await _database.seedDao.insertCategories(DefaultSeedData.categories(now));
      await _database.seedDao.insertSettings(DefaultSeedData.settings(now));
    });
  }

  Future<Map<String, dynamic>> exportPayload() => _backupPayload();

  BackupImportPreview previewFromJson(String raw) {
    final payload = _decodeAndValidate(raw);
    return BackupImportPreview(
      payload: payload,
      transactions: _requiredList(payload, 'transactions').length,
      wallets: _requiredList(payload, 'wallets').length,
      categories: _requiredList(payload, 'categories').length,
      budgets: _requiredList(payload, 'budgets').length,
      recurringBills: _requiredList(payload, 'recurring_bills').length,
      savingsGoals: _requiredList(payload, 'savings_goals').length,
    );
  }

  Future<Map<String, dynamic>> _backupPayload() async {
    final transactions = await _database.transactionsDao.getAll();
    final categories = await _database.categoriesDao.getAll();
    final wallets = await _database.walletsDao.getAll();
    final budgets = await _database.budgetsDao.getAll();
    final settings = await _database.appSettingsDao.getSettings();
    final templates = await _database.getQuickTemplates();
    final bills = await _database.recurringBillsDao.getAll();
    final goals = await _database.savingsGoalsDao.getAll();

    return {
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'transactions': transactions.map(_transactionToJson).toList(),
      'categories': categories.map(_categoryToJson).toList(),
      'wallets': wallets.map(_walletToJson).toList(),
      'budgets': budgets.map(_budgetToJson).toList(),
      'recurring_bills': bills.map(_billToJson).toList(),
      'savings_goals': goals.map(_goalToJson).toList(),
      'quick_templates': templates
          .map(
            (entry) => {
              'id': entry.id,
              'title': entry.title,
              'transaction_type': entry.transactionType,
              'default_amount': entry.defaultAmount,
              'category_id': entry.categoryId,
              'wallet_id': entry.walletId,
              'icon_key': entry.iconKey,
              'color_value': entry.colorValue,
            },
          )
          .toList(),
      'app_settings': settings == null ? null : _settingsToJson(settings),
    };
  }

  XFile _xFile({
    required String name,
    required String content,
    required String mimeType,
  }) {
    return XFile.fromData(
      Uint8List.fromList(utf8.encode(content)),
      name: name,
      mimeType: mimeType,
    );
  }

  Future<void> _restore(Map<String, dynamic> payload) async {
    final now = DateTime.now();
    final wallets = _requiredList(payload, 'wallets');
    final categories = _requiredList(payload, 'categories');
    final transactions = _requiredList(payload, 'transactions');
    final budgets = _requiredList(payload, 'budgets');
    final settings = payload['app_settings'];

    if (wallets.isEmpty || categories.isEmpty) {
      throw FormatException('File backup tidak valid.');
    }

    await _database.seedDao.insertWallets([
      for (final item in wallets) _walletFromJson(item, now),
    ]);
    await _database.seedDao.insertCategories([
      for (final item in categories) _categoryFromJson(item, now),
    ]);

    for (final item in transactions) {
      await _database.transactionsDao.add(_transactionFromJson(item, now));
    }

    for (final item in budgets) {
      await _database.budgetsDao.add(_budgetFromJson(item, now));
    }

    for (final item in _requiredList(payload, 'recurring_bills')) {
      await _database.recurringBillsDao.add(
        RecurringBillEntriesCompanion.insert(
          id: Value(_requiredId(item, 'id')),
          title: _requiredString(item, 'title'),
          amount: _requiredInt(item, 'amount'),
          categoryId: _requiredId(item, 'category_id'),
          walletId: _requiredId(item, 'wallet_id'),
          nextDueDate: _requiredDate(item, 'next_due_date'),
          frequency: _requiredString(item, 'frequency'),
          anchorDay: _requiredInt(item, 'anchor_day'),
          isActive: Value(_optionalBool(item, 'is_active') ?? true),
          createdAt: _optionalDate(item, 'created_at') ?? now,
          updatedAt: _optionalDate(item, 'updated_at') ?? now,
        ),
      );
    }
    for (final item in _requiredList(payload, 'savings_goals')) {
      await _database.savingsGoalsDao.add(
        SavingsGoalEntriesCompanion.insert(
          id: Value(_requiredId(item, 'id')),
          name: _requiredString(item, 'name'),
          targetAmount: _requiredInt(item, 'target_amount'),
          savedAmount: Value(_requiredInt(item, 'saved_amount')),
          targetDate: Value(_optionalDate(item, 'target_date')),
          createdAt: _optionalDate(item, 'created_at') ?? now,
          updatedAt: _optionalDate(item, 'updated_at') ?? now,
        ),
      );
    }

    await _database.seedDao.insertQuickTemplates([
      for (final item in _requiredList(payload, 'quick_templates'))
        QuickTemplateEntriesCompanion.insert(
          id: Value(_requiredId(item, 'id')),
          title: _requiredString(item, 'title'),
          transactionType: _requiredString(item, 'transaction_type'),
          defaultAmount: Value(_optionalInt(item, 'default_amount')),
          categoryId: Value(_optionalId(item, 'category_id')),
          walletId: Value(_optionalId(item, 'wallet_id')),
          iconKey: _requiredString(item, 'icon_key'),
          colorValue: _requiredInt(item, 'color_value'),
          createdAt: now,
          updatedAt: now,
        ),
    ]);

    await _database.seedDao.insertSettings(
      settings is Map<String, dynamic>
          ? _settingsFromJson(settings, now)
          : DefaultSeedData.settings(now),
    );
  }

  Map<String, dynamic> _decodeAndValidate(String raw) {
    final decoded = _map(jsonDecode(raw));
    if (decoded['version'] != 1) {
      throw FormatException('File cadangan tidak valid.');
    }

    final wallets = _requiredList(decoded, 'wallets');
    final categories = _requiredList(decoded, 'categories');
    final transactions = _requiredList(decoded, 'transactions');
    final budgets = _requiredList(decoded, 'budgets');
    final settings = decoded['app_settings'];

    if (wallets.isEmpty || categories.isEmpty) {
      throw FormatException('File cadangan tidak valid.');
    }

    final walletIds = _validateWallets(wallets);
    final categoryTypes = _validateCategories(categories);
    _validateTransactions(transactions, walletIds, categoryTypes);
    _validateBudgets(budgets, categoryTypes.keys.toSet());
    // These collections were introduced after the first version-1 backups.
    decoded.putIfAbsent('recurring_bills', () => <Map<String, dynamic>>[]);
    decoded.putIfAbsent('savings_goals', () => <Map<String, dynamic>>[]);
    _validateBills(
      _requiredList(decoded, 'recurring_bills'),
      walletIds,
      categoryTypes,
    );
    _validateGoals(_requiredList(decoded, 'savings_goals'));
    // Older version-1 exports may omit this optional collection.
    decoded.putIfAbsent('quick_templates', () => <Map<String, dynamic>>[]);
    final templateIds = <int>{};
    for (final item in _requiredList(decoded, 'quick_templates')) {
      if (!templateIds.add(_requiredId(item, 'id'))) {
        throw const FormatException('File cadangan tidak valid.');
      }
      _requiredString(item, 'title');
      _requiredString(
        item,
        'transaction_type',
        allowed: const {'income', 'expense', 'transfer'},
      );
      _requiredString(item, 'icon_key');
      _requiredInt(item, 'color_value');
      final amount = _optionalInt(item, 'default_amount');
      final wallet = _optionalId(item, 'wallet_id');
      final category = _optionalId(item, 'category_id');
      if ((amount != null && amount <= 0) ||
          (wallet != null && !walletIds.contains(wallet)) ||
          (category != null && !categoryTypes.containsKey(category))) {
        throw const FormatException('File cadangan tidak valid.');
      }
    }
    if (settings != null) _validateSettings(_map(settings));

    return decoded;
  }

  List<Map<String, dynamic>> _requiredList(
    Map<String, dynamic> payload,
    String key,
  ) {
    final value = payload[key];
    if (value is! List) throw FormatException('File cadangan tidak valid.');
    return [for (final item in value) _map(item)];
  }

  Map<String, dynamic> _map(Object? value) {
    if (value is! Map) throw FormatException('File cadangan tidak valid.');
    final mapped = {
      for (final entry in value.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
    if (mapped.length != value.length) {
      throw FormatException('File cadangan tidak valid.');
    }
    return mapped;
  }

  Set<int> _validateWallets(List<Map<String, dynamic>> wallets) {
    final ids = <int>{};
    const validTypes = {'cash', 'ewallet', 'bank', 'savings'};
    for (final item in wallets) {
      final id = _requiredId(item, 'id');
      if (!ids.add(id)) throw FormatException('File cadangan tidak valid.');
      _requiredString(item, 'name');
      final type = _requiredString(item, 'type', allowed: validTypes);
      _optionalInt(item, 'initial_balance');
      final reserve = _optionalInt(item, 'reserved_balance') ?? 0;
      if (reserve < 0 ||
          reserve > 9007199254740991 ||
          (type != 'bank' && reserve != 0)) {
        throw FormatException('Saldo endapan pada file cadangan tidak valid.');
      }
      final deletedAt = _optionalDate(item, 'deleted_at');
      final archived = _optionalBool(item, 'is_archived') ?? false;
      if (deletedAt != null &&
          (!archived || deletedAt.millisecondsSinceEpoch <= 0)) {
        throw FormatException('Status dompet pada file cadangan tidak valid.');
      }
    }
    return ids;
  }

  Map<int, String> _validateCategories(List<Map<String, dynamic>> categories) {
    final values = <int, String>{};
    const validTypes = {'income', 'expense', 'both'};
    for (final item in categories) {
      final id = _requiredId(item, 'id');
      if (values.containsKey(id)) {
        throw FormatException('File cadangan tidak valid.');
      }
      _requiredString(item, 'name');
      final type = _requiredString(item, 'type', allowed: validTypes);
      _requiredString(item, 'group_name');
      _optionalString(item, 'icon_key');
      _requiredInt(item, 'color_value');
      _optionalBool(item, 'is_default');
      _optionalBool(item, 'is_archived');
      values[id] = type;
    }
    return values;
  }

  void _validateTransactions(
    List<Map<String, dynamic>> transactions,
    Set<int> walletIds,
    Map<int, String> categoryTypes,
  ) {
    final ids = <int>{};
    const validTypes = {'income', 'expense', 'transfer'};
    for (final item in transactions) {
      final id = _requiredId(item, 'id');
      if (!ids.add(id)) throw FormatException('File cadangan tidak valid.');
      final type = _requiredString(item, 'type', allowed: validTypes);
      final amount = _requiredInt(item, 'amount');
      if (amount <= 0) throw FormatException('File cadangan tidak valid.');
      final walletId = _requiredId(item, 'wallet_id');
      if (!walletIds.contains(walletId)) {
        throw FormatException('File cadangan tidak valid.');
      }
      final categoryId = _optionalId(item, 'category_id');
      final transferWalletId = _optionalId(item, 'transfer_wallet_id');
      if (categoryId != null && !categoryTypes.containsKey(categoryId)) {
        throw FormatException('File cadangan tidak valid.');
      }
      if (type == 'transfer') {
        if (transferWalletId == null ||
            !walletIds.contains(transferWalletId) ||
            transferWalletId == walletId) {
          throw FormatException('File cadangan tidak valid.');
        }
      } else {
        if (categoryId == null) {
          throw FormatException('File cadangan tidak valid.');
        }
        if (transferWalletId != null && !walletIds.contains(transferWalletId)) {
          throw FormatException('File cadangan tidak valid.');
        }
        final categoryType = categoryTypes[categoryId]!;
        if (categoryType != type && categoryType != 'both') {
          throw FormatException('File cadangan tidak valid.');
        }
      }
      _requiredDate(item, 'date');
      _optionalString(item, 'note');
    }
  }

  void _validateBudgets(
    List<Map<String, dynamic>> budgets,
    Set<int> categoryIds,
  ) {
    final ids = <int>{};
    final keys = <String>{};
    for (final item in budgets) {
      final id = _requiredId(item, 'id');
      if (!ids.add(id)) throw FormatException('File cadangan tidak valid.');
      final categoryId = _optionalId(item, 'category_id');
      if (categoryId != null && !categoryIds.contains(categoryId)) {
        throw FormatException('File cadangan tidak valid.');
      }
      final month = _requiredString(item, 'month');
      if (!RegExp(r'^\d{4}-\d{2}$').hasMatch(month)) {
        throw FormatException('File cadangan tidak valid.');
      }
      final limit = _requiredInt(item, 'limit_amount');
      if (limit <= 0) throw FormatException('File cadangan tidak valid.');
      final key = '$month:${categoryId ?? 'total'}';
      if (!keys.add(key)) throw FormatException('File cadangan tidak valid.');
    }
  }

  void _validateSettings(Map<String, dynamic> item) {
    _optionalString(item, 'user_name');
    _optionalString(item, 'currency');
    _optionalString(
      item,
      'theme_mode',
      allowed: const {'system', 'light', 'dark'},
    );
    _optionalBool(item, 'hide_balance');
    _optionalBool(item, 'onboarding_completed');
    final resetDay = _optionalInt(item, 'monthly_reset_day') ?? 1;
    if (resetDay < 1 || resetDay > 31) {
      throw FormatException('File cadangan tidak valid.');
    }
  }

  void _validateBills(
    List<Map<String, dynamic>> bills,
    Set<int> walletIds,
    Map<int, String> categoryTypes,
  ) {
    final ids = <int>{};
    for (final item in bills) {
      final id = _requiredId(item, 'id');
      final categoryId = _requiredId(item, 'category_id');
      final title = _requiredString(item, 'title');
      final amount = _requiredInt(item, 'amount');
      final anchor = _requiredInt(item, 'anchor_day');
      if (!ids.add(id) ||
          id > _maxSafeInteger ||
          title.length > 80 ||
          amount <= 0 ||
          amount > _maxSafeInteger ||
          anchor < 1 ||
          anchor > 31 ||
          !walletIds.contains(_requiredId(item, 'wallet_id')) ||
          !const {'expense', 'both'}.contains(categoryTypes[categoryId])) {
        throw const FormatException(
          'Jadwal tagihan dalam cadangan tidak valid.',
        );
      }
      _requiredString(
        item,
        'frequency',
        allowed: const {'weekly', 'monthly', 'yearly'},
      );
      _planningDate(_requiredDate(item, 'next_due_date'));
      if (_optionalBool(item, 'is_active') == null) {
        throw const FormatException('Status jadwal tagihan tidak valid.');
      }
      _optionalDate(item, 'created_at');
      _optionalDate(item, 'updated_at');
    }
  }

  void _validateGoals(List<Map<String, dynamic>> goals) {
    final ids = <int>{};
    for (final item in goals) {
      final id = _requiredId(item, 'id');
      final name = _requiredString(item, 'name');
      final target = _requiredInt(item, 'target_amount');
      final saved = _requiredInt(item, 'saved_amount');
      if (!ids.add(id) ||
          id > _maxSafeInteger ||
          name.length > 80 ||
          target <= 0 ||
          target > _maxSafeInteger ||
          saved < 0 ||
          saved > _maxSafeInteger) {
        throw const FormatException(
          'Target tabungan dalam cadangan tidak valid.',
        );
      }
      final date = _optionalDate(item, 'target_date');
      if (date != null) _planningDate(date);
      _optionalDate(item, 'created_at');
      _optionalDate(item, 'updated_at');
    }
  }

  static const _maxSafeInteger = 9007199254740991;

  void _planningDate(DateTime date) {
    if (date.year < 2000 || date.year > 2100) {
      throw const FormatException('Tanggal dalam cadangan tidak valid.');
    }
  }

  Map<String, dynamic> _billToJson(RecurringBillEntry entry) => {
    'id': entry.id,
    'title': entry.title,
    'amount': entry.amount,
    'category_id': entry.categoryId,
    'wallet_id': entry.walletId,
    'next_due_date': entry.nextDueDate.toIso8601String(),
    'frequency': entry.frequency,
    'anchor_day': entry.anchorDay,
    'is_active': entry.isActive,
    'created_at': entry.createdAt.toIso8601String(),
    'updated_at': entry.updatedAt.toIso8601String(),
  };

  Map<String, dynamic> _goalToJson(SavingsGoalEntry entry) => {
    'id': entry.id,
    'name': entry.name,
    'target_amount': entry.targetAmount,
    'saved_amount': entry.savedAmount,
    'target_date': entry.targetDate?.toIso8601String(),
    'created_at': entry.createdAt.toIso8601String(),
    'updated_at': entry.updatedAt.toIso8601String(),
  };

  Map<String, dynamic> _transactionToJson(TransactionEntry entry) => {
    'id': entry.id,
    'type': entry.type,
    'amount': entry.amount,
    'category_id': entry.categoryId,
    'wallet_id': entry.walletId,
    'transfer_wallet_id': entry.transferWalletId,
    'date': entry.date.toIso8601String(),
    'note': entry.note,
  };

  Map<String, dynamic> _categoryToJson(CategoryEntry entry) => {
    'id': entry.id,
    'name': entry.name,
    'type': entry.type,
    'group_name': entry.groupName,
    'icon_key': entry.iconKey,
    'color_value': entry.colorValue,
    'is_default': entry.isDefault,
    'is_archived': entry.isArchived,
  };

  Map<String, dynamic> _walletToJson(WalletEntry entry) => {
    'id': entry.id,
    'name': entry.name,
    'type': entry.type,
    'initial_balance': entry.initialBalance,
    'reserved_balance': entry.reservedBalance,
    'is_archived': entry.isArchived,
    'deleted_at': entry.deletedAt?.toIso8601String(),
  };

  Map<String, dynamic> _budgetToJson(BudgetEntry entry) => {
    'id': entry.id,
    'category_id': entry.categoryId,
    'month': entry.month,
    'limit_amount': entry.limitAmount,
  };

  Map<String, dynamic> _settingsToJson(AppSettingEntry entry) => {
    'user_name': entry.userName,
    'currency': entry.currency,
    'theme_mode': entry.themeMode,
    'hide_balance': entry.hideBalance,
    'onboarding_completed': entry.onboardingCompleted,
    'monthly_reset_day': entry.monthlyResetDay,
  };

  TransactionEntriesCompanion _transactionFromJson(
    Map<String, dynamic> item,
    DateTime now,
  ) {
    return TransactionEntriesCompanion.insert(
      id: Value(_requiredId(item, 'id')),
      type: _requiredString(item, 'type'),
      amount: _requiredInt(item, 'amount'),
      walletId: _requiredId(item, 'wallet_id'),
      categoryId: Value(_optionalId(item, 'category_id')),
      transferWalletId: Value(_optionalId(item, 'transfer_wallet_id')),
      date: _requiredDate(item, 'date'),
      note: Value(_optionalString(item, 'note')),
      createdAt: now,
      updatedAt: now,
    );
  }

  CategoryEntriesCompanion _categoryFromJson(
    Map<String, dynamic> item,
    DateTime now,
  ) {
    return CategoryEntriesCompanion.insert(
      id: Value(_requiredId(item, 'id')),
      name: _requiredString(item, 'name'),
      type: _requiredString(item, 'type'),
      groupName: _requiredString(item, 'group_name'),
      iconKey: _optionalString(item, 'icon_key') ?? 'category',
      colorValue: _requiredInt(item, 'color_value'),
      isDefault: Value(_optionalBool(item, 'is_default') ?? false),
      isArchived: Value(_optionalBool(item, 'is_archived') ?? false),
      createdAt: now,
      updatedAt: now,
    );
  }

  WalletEntriesCompanion _walletFromJson(
    Map<String, dynamic> item,
    DateTime now,
  ) {
    return WalletEntriesCompanion.insert(
      id: Value(_requiredId(item, 'id')),
      name: _requiredString(item, 'name'),
      type: _requiredString(item, 'type'),
      initialBalance: Value(_optionalInt(item, 'initial_balance') ?? 0),
      reservedBalance: Value(_optionalInt(item, 'reserved_balance') ?? 0),
      isArchived: Value(_optionalBool(item, 'is_archived') ?? false),
      deletedAt: Value(_optionalDate(item, 'deleted_at')),
      createdAt: now,
      updatedAt: now,
    );
  }

  BudgetEntriesCompanion _budgetFromJson(
    Map<String, dynamic> item,
    DateTime now,
  ) {
    return BudgetEntriesCompanion.insert(
      id: Value(_requiredId(item, 'id')),
      categoryId: Value(_optionalId(item, 'category_id')),
      month: _requiredString(item, 'month'),
      limitAmount: _requiredInt(item, 'limit_amount'),
      createdAt: now,
      updatedAt: now,
    );
  }

  AppSettingEntriesCompanion _settingsFromJson(
    Map<String, dynamic> item,
    DateTime now,
  ) {
    return AppSettingEntriesCompanion.insert(
      userName: Value(_optionalString(item, 'user_name')),
      currency: Value(_optionalString(item, 'currency') ?? 'IDR'),
      themeMode: Value(_optionalString(item, 'theme_mode') ?? 'system'),
      hideBalance: Value(_optionalBool(item, 'hide_balance') ?? false),
      onboardingCompleted: Value(
        _optionalBool(item, 'onboarding_completed') ?? true,
      ),
      monthlyResetDay: Value(_optionalInt(item, 'monthly_reset_day') ?? 1),
      createdAt: now,
      updatedAt: now,
    );
  }

  int _requiredId(Map<String, dynamic> item, String key) {
    final value = _requiredInt(item, key);
    if (value <= 0) throw FormatException('File cadangan tidak valid.');
    return value;
  }

  int _requiredInt(Map<String, dynamic> item, String key) {
    final value = item[key];
    if (value is! int) throw FormatException('File cadangan tidak valid.');
    return value;
  }

  int? _optionalInt(Map<String, dynamic> item, String key) {
    final value = item[key];
    if (value == null) return null;
    if (value is! int) throw FormatException('File cadangan tidak valid.');
    return value;
  }

  int? _optionalId(Map<String, dynamic> item, String key) {
    final value = _optionalInt(item, key);
    if (value == null) return null;
    if (value <= 0) throw FormatException('File cadangan tidak valid.');
    return value;
  }

  String _requiredString(
    Map<String, dynamic> item,
    String key, {
    Set<String>? allowed,
  }) {
    final value = item[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('File cadangan tidak valid.');
    }
    if (allowed != null && !allowed.contains(value)) {
      throw FormatException('File cadangan tidak valid.');
    }
    return value;
  }

  String? _optionalString(
    Map<String, dynamic> item,
    String key, {
    Set<String>? allowed,
  }) {
    final value = item[key];
    if (value == null) return null;
    if (value is! String) throw FormatException('File cadangan tidak valid.');
    if (allowed != null && !allowed.contains(value)) {
      throw FormatException('File cadangan tidak valid.');
    }
    return value;
  }

  bool? _optionalBool(Map<String, dynamic> item, String key) {
    final value = item[key];
    if (value == null) return null;
    if (value is! bool) throw FormatException('File cadangan tidak valid.');
    return value;
  }

  DateTime _requiredDate(Map<String, dynamic> item, String key) {
    final value = item[key];
    if (value is! String) throw FormatException('File cadangan tidak valid.');
    final date = DateTime.tryParse(value);
    if (date == null) throw FormatException('File cadangan tidak valid.');
    return date;
  }

  DateTime? _optionalDate(Map<String, dynamic> item, String key) {
    if (item[key] == null) return null;
    return _requiredDate(item, key);
  }
}

class BackupImportPreview {
  const BackupImportPreview({
    required this.payload,
    required this.transactions,
    required this.wallets,
    required this.categories,
    required this.budgets,
    this.recurringBills = 0,
    this.savingsGoals = 0,
  });

  final Map<String, dynamic> payload;
  final int transactions;
  final int wallets;
  final int categories;
  final int budgets;
  final int recurringBills;
  final int savingsGoals;
}
