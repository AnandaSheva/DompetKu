import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/app_providers.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_durations.dart';
import '../../app/theme/app_radius.dart';
import '../../app/theme/app_spacing.dart';
import '../../core/enums/transaction_type.dart';
import '../../core/formatters/date_formatter.dart';
import '../../core/helpers/monthly_period.dart';
import '../../core/helpers/transaction_csv_exporter.dart';
import '../../data/local/database/app_database.dart';
import '../../data/repositories/app_models.dart';
import '../widgets/app_form_actions.dart';
import '../widgets/pressable_surface.dart';
import '../widgets/top_toast.dart';

enum CsvExportPeriod {
  all('Semua'),
  thisMonth('Bulan ini'),
  thisWeek('Minggu ini'),
  today('Hari ini'),
  custom('Pilih tanggal');

  const CsvExportPeriod(this.label);

  final String label;
}

Future<void> showCsvExportSheet(
  BuildContext context, {
  CsvExportPeriod initialPeriod = CsvExportPeriod.all,
  TransactionType? initialType,
  int? initialWalletId,
  String? initialQuery,
}) async {
  final result = await showModalBottomSheet<TransactionCsvResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => CsvExportSheet(
      initialPeriod: initialPeriod,
      initialType: initialType,
      initialWalletId: initialWalletId,
      initialQuery: initialQuery,
    ),
  );
  if (result == null || !context.mounted) return;
  TopToast.show(
    context,
    '${result.rowCount} transaksi berhasil diekspor ke CSV.',
    type: TopToastType.success,
  );
}

class CsvExportSheet extends ConsumerStatefulWidget {
  const CsvExportSheet({
    super.key,
    this.initialPeriod = CsvExportPeriod.all,
    this.initialType,
    this.initialWalletId,
    this.initialQuery,
  });

  final CsvExportPeriod initialPeriod;
  final TransactionType? initialType;
  final int? initialWalletId;
  final String? initialQuery;

  @override
  ConsumerState<CsvExportSheet> createState() => _CsvExportSheetState();
}

class _CsvExportSheetState extends ConsumerState<CsvExportSheet> {
  late CsvExportPeriod _period;
  TransactionType? _selectedType;
  int? _selectedWalletId;
  DateTimeRange? _customRange;
  String _query = '';
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _period = widget.initialPeriod;
    _selectedType = widget.initialType;
    _selectedWalletId = widget.initialWalletId;
    _query = (widget.initialQuery ?? '').trim();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.colorScheme.brightness == Brightness.dark;
    final transactionsAsync = ref.watch(transactionDetailsProvider);
    final walletBalancesAsync = ref.watch(walletBalancesProvider);
    final settings = ref
        .watch(appSettingsProvider)
        .maybeWhen(data: (value) => value, orElse: () => null);
    final resetDay = settings?.monthlyResetDay ?? 1;
    final now = DateTime.now();

    final filter = _buildFilter(now: now, resetDay: resetDay);
    final details = transactionsAsync.maybeWhen(
      data: (value) => value,
      orElse: () => const <TransactionDetail>[],
    );
    final walletBalances = walletBalancesAsync.maybeWhen(
      data: (value) => value,
      orElse: () => const <WalletBalance>[],
    );
    final wallets = _collectWallets(walletBalances, details);
    final matchingCount = details
        .where(
          (detail) => filter.matches(
            detail.transaction,
            category: detail.category,
            wallet: detail.wallet,
            transferWallet: detail.transferWallet,
          ),
        )
        .length;
    final isLoading = transactionsAsync.isLoading;
    final hasError = transactionsAsync.hasError;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screen,
          AppSpacing.xs,
          AppSpacing.screen,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Ekspor Laporan CSV', style: theme.textTheme.headlineSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Pilih data transaksi untuk dibuka di Microsoft Excel atau Google Sheets.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xl),
            const _SectionLabel('Periode'),
            const SizedBox(height: AppSpacing.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.hardEdge,
              child: Row(
                children: [
                  for (final period in CsvExportPeriod.values) ...[
                    _OptionChip(
                      label: period.label,
                      selected: _period == period,
                      onTap: () => _selectPeriod(period, now),
                    ),
                    if (period != CsvExportPeriod.values.last)
                      const SizedBox(width: AppSpacing.sm),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const _SectionLabel('Jenis transaksi'),
            const SizedBox(height: AppSpacing.sm),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.hardEdge,
              child: Row(
                children: [
                  _OptionChip(
                    label: 'Semua',
                    selected: _selectedType == null,
                    onTap: () => setState(() => _selectedType = null),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  for (final type in const [
                    TransactionType.income,
                    TransactionType.expense,
                    TransactionType.transfer,
                  ]) ...[
                    _OptionChip(
                      label: type.label,
                      selected: _selectedType == type,
                      accentColor: _typeAccent(type),
                      onTap: () => setState(() => _selectedType = type),
                    ),
                    if (type != TransactionType.transfer)
                      const SizedBox(width: AppSpacing.sm),
                  ],
                ],
              ),
            ),
            if (wallets.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              const _SectionLabel('Dompet'),
              const SizedBox(height: AppSpacing.sm),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.hardEdge,
                child: Row(
                  children: [
                    _OptionChip(
                      label: 'Semua dompet',
                      selected: _selectedWalletId == null,
                      onTap: () => setState(() => _selectedWalletId = null),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    for (final wallet in wallets) ...[
                      _OptionChip(
                        label: wallet.deletedAt != null
                            ? '${wallet.name} (Dihapus)'
                            : wallet.name,
                        selected: _selectedWalletId == wallet.id,
                        onTap: () =>
                            setState(() => _selectedWalletId = wallet.id),
                      ),
                      if (wallet != wallets.last)
                        const SizedBox(width: AppSpacing.sm),
                    ],
                  ],
                ),
              ),
            ],
            if (_query.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkSurfaceSoft
                      : AppColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(
                    color: isDark
                        ? AppColors.darkBorderSubtle
                        : AppColors.borderSubtle,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded, size: 18),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Kata kunci: "$_query"',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Hapus kata kunci',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _query = ''),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkSurfaceElevated
                    : AppColors.surfaceSoft,
                borderRadius: BorderRadius.circular(AppRadius.xl),
                border: Border.all(
                  color: isDark
                      ? AppColors.darkBorderSubtle
                      : AppColors.borderSubtle,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.table_chart_rounded,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          isLoading
                              ? 'Menghitung transaksi...'
                              : hasError
                              ? 'Data transaksi belum bisa dimuat.'
                              : matchingCount == 0
                              ? 'Tidak ada transaksi sesuai filter ini'
                              : '$matchingCount transaksi siap diekspor',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Rentang: ${_periodSummary(filter)}',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Format CSV UTF-8 dengan pemisah standar, siap dipakai di Excel dan Google Sheets.',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            AppFormActions(
              secondaryLabel: 'Batal',
              primaryLabel: _exporting ? 'Mengekspor...' : 'Ekspor CSV',
              onSecondaryPressed: () => Navigator.pop(context),
              onPrimaryPressed:
                  _exporting || isLoading || hasError || matchingCount == 0
                  ? null
                  : () => _export(filter),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectPeriod(CsvExportPeriod period, DateTime now) async {
    if (period != CsvExportPeriod.custom) {
      setState(() => _period = period);
      return;
    }

    final initialRange =
        _customRange ??
        DateTimeRange(
          start: DateFormatter.startOfMonth(now),
          end: DateFormatter.startOfDay(now),
        );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialRange,
      helpText: 'Pilih rentang tanggal',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      saveText: 'Pilih',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customRange = picked;
      _period = CsvExportPeriod.custom;
    });
  }

  TransactionCsvFilter _buildFilter({
    required DateTime now,
    required int resetDay,
  }) {
    DateTime? startDate;
    DateTime? endDate;
    switch (_period) {
      case CsvExportPeriod.all:
        break;
      case CsvExportPeriod.thisMonth:
        final period = MonthlyPeriod.containing(now, resetDay);
        startDate = period.start;
        endDate = period.end.subtract(const Duration(days: 1));
      case CsvExportPeriod.thisWeek:
        startDate = DateFormatter.startOfWeek(now);
        endDate = DateFormatter.startOfDay(now);
      case CsvExportPeriod.today:
        startDate = DateFormatter.startOfDay(now);
        endDate = DateFormatter.startOfDay(now);
      case CsvExportPeriod.custom:
        startDate = _customRange?.start;
        endDate = _customRange?.end;
    }

    return TransactionCsvFilter(
      startDate: startDate,
      endDate: endDate,
      type: _selectedType,
      walletId: _selectedWalletId,
      query: _query.isEmpty ? null : _query,
    );
  }

  String _periodSummary(TransactionCsvFilter filter) {
    if (filter.startDate == null && filter.endDate == null) {
      return 'Semua tanggal';
    }
    if (filter.startDate != null && filter.endDate != null) {
      final startLabel = DateFormatter.shortDateLabel(filter.startDate!);
      final endLabel = DateFormatter.shortDateLabel(filter.endDate!);
      return startLabel == endLabel ? startLabel : '$startLabel – $endLabel';
    }
    if (filter.startDate != null) {
      return 'Mulai ${DateFormatter.shortDateLabel(filter.startDate!)}';
    }
    return 'Sampai ${DateFormatter.shortDateLabel(filter.endDate!)}';
  }

  List<WalletEntry> _collectWallets(
    List<WalletBalance> balances,
    List<TransactionDetail> details,
  ) {
    final byId = <int, WalletEntry>{
      for (final item in balances) item.wallet.id: item.wallet,
    };
    for (final detail in details) {
      byId.putIfAbsent(detail.wallet.id, () => detail.wallet);
      final transferWallet = detail.transferWallet;
      if (transferWallet != null) {
        byId.putIfAbsent(transferWallet.id, () => transferWallet);
      }
    }
    final wallets = byId.values.toList()
      ..sort((a, b) {
        final deletedA = a.deletedAt != null ? 1 : 0;
        final deletedB = b.deletedAt != null ? 1 : 0;
        if (deletedA != deletedB) return deletedA.compareTo(deletedB);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return wallets;
  }

  Future<void> _export(TransactionCsvFilter filter) async {
    setState(() => _exporting = true);
    try {
      final result = await ref
          .read(backupRepositoryProvider)
          .exportTransactionsCsv(filter: filter);
      if (!mounted) return;
      Navigator.pop(context, result);
    } catch (_) {
      if (!mounted) return;
      setState(() => _exporting = false);
      TopToast.show(
        context,
        'Laporan CSV belum bisa diekspor. Coba lagi.',
        type: TopToastType.warning,
      );
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: Theme.of(context).textTheme.labelLarge);
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.accentColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.colorScheme.brightness == Brightness.dark;
    final resolvedAccent = AppColors.readableAccent(
      accentColor ?? AppColors.primary,
      theme.brightness,
    );

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: PressableSurface(
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppDurations.normal,
          curve: AppDurations.easeOut,
          constraints: const BoxConstraints(minHeight: AppSpacing.iconTile),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: selected
                ? resolvedAccent.withValues(alpha: isDark ? 0.16 : 0.09)
                : (isDark ? AppColors.darkSurfaceSoft : AppColors.surfaceSoft),
            borderRadius: BorderRadius.circular(AppRadius.full),
            border: Border.all(
              color: selected
                  ? resolvedAccent.withValues(alpha: isDark ? 0.34 : 0.20)
                  : (isDark
                        ? AppColors.darkBorderSubtle
                        : AppColors.borderSubtle),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: selected
                  ? resolvedAccent
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

Color _typeAccent(TransactionType type) {
  switch (type) {
    case TransactionType.income:
      return AppColors.incomeBlue;
    case TransactionType.expense:
      return AppColors.expenseBlue;
    case TransactionType.transfer:
      return AppColors.infoBlue;
  }
}
