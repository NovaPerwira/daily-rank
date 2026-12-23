import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/nav/nav.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../accounts/money_text.dart';
import '../auth/auth_store.dart';
import 'balance_check.dart';
import 'close_day_controller.dart';
import 'close_day_logic.dart';

/// Cek saldo 10 detik (V3-07): the user types the total they see in their own apps, the books say how far apart the
/// two are, and the day closes. The gap is shown as an estimate and never invented into a transaction.
class BalanceCheckScreen extends StatefulWidget {
  final CloseDayController? controller;
  final Future<List<TransactionModel>> Function()? loadTransactions;
  final BalanceSnapshot? Function()? readSnapshot;
  final void Function(BalanceSnapshot snapshot)? writeSnapshot;
  const BalanceCheckScreen({
    super.key,
    this.controller,
    this.loadTransactions,
    this.readSnapshot,
    this.writeSnapshot,
  });

  @override
  State<BalanceCheckScreen> createState() => _BalanceCheckScreenState();
}

class _BalanceCheckScreenState extends State<BalanceCheckScreen> {
  late final CloseDayController _c;
  final _amount = TextEditingController();
  List<TransactionModel> _txs = const [];
  BalanceSnapshot? _previous;
  int? _actual;
  bool _loaded = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _c = widget.controller ?? CloseDayController.live();
    _c.addListener(_onChange);
    _load();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    await _c.load();
    try {
      _txs = await (widget.loadTransactions ?? _liveTransactions)();
    } catch (_) {
      _txs = const [];
    }
    _previous = (widget.readSnapshot ?? BalanceSnapshotStore.read)();
    if (mounted) setState(() => _loaded = true);
  }

  static Future<List<TransactionModel>> _liveTransactions() async {
    final uid = AuthStore.current.userId;
    return uid == null ? const [] : UserStatsService.getTransactions(uid);
  }

  @override
  void dispose() {
    _c.removeListener(_onChange);
    if (widget.controller == null) _c.dispose();
    _amount.dispose();
    super.dispose();
  }

  BalanceReconciliation? get _result {
    final a = _actual;
    return a == null
        ? null
        : reconcileBalance(
            previous: _previous,
            actual: a,
            txs: _txs,
            today: _c.day,
          );
  }

  void _compare() {
    final m = parseMoneyInput(_amount.text);
    if (m == null || m.isNegative) {
      setState(() {
        _actual = null;
        _error = 'Tulis jumlahnya dengan angka, misalnya 412.000.';
      });
      return;
    }
    setState(() {
      _actual = m.minor ~/ 100;
      _error = null;
    });
  }

  Future<void> _save() async {
    final a = _actual;
    if (a == null || _saving) return;
    setState(() => _saving = true);
    final day = _c.day;
    (widget.writeSnapshot ?? BalanceSnapshotStore.write)(
      BalanceSnapshot(day, a, netRecorded(_txs, day, day)),
    );
    final result = await _c.close(CloseKind.balance);
    if (!mounted) return;
    setState(() => _saving = false);
    if (result != null) {
      AppNav.replace(Routes.dayClosed, extra: result);
      return;
    }
    // Already closed today, or rows are still waiting: the reading is saved either way, the day is left as it is.
    Snack.show(
      _c.alreadyClosed
          ? 'Saldo tersimpan. Hari ini sudah tertutup.'
          : 'Saldo tersimpan. Tinjau dulu item yang menunggu untuk menutup hari.',
    );
    AppNav.popOr(Routes.dashboard);
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        'Cek saldo',
        onBack: () => AppNav.popOr(Routes.dashboard),
      ),
      body: !_loaded
          ? const LoadingBox()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total saldo kamu sekarang',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      AppTextField(
                        key: const ValueKey('balance-input'),
                        controller: _amount,
                        prefix: 'Rp',
                        hint: '0',
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsFormatter()],
                        isError: _error != null,
                        supportingText: _error,
                        onSubmitted: _compare,
                        onChanged: (_) {
                          if (_actual != null) setState(() => _actual = null);
                        },
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Lihat di aplikasi bank atau dompet digitalmu lalu ketik di sini. Jumlahkan kalau lebih dari satu.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_actual == null)
                  PrimaryButton('Cocokkan', onPressed: _compare)
                else if (r == null)
                  _Baseline(actual: _actual!)
                else
                  _Comparison(r),
                if (_actual != null) ...[
                  const SizedBox(height: 16),
                  PrimaryButton(
                    _c.alreadyClosed ? 'Simpan saldo' : 'Simpan dan tutup hari',
                    loading: _saving,
                    onPressed: _save,
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: AppTextButton(
                      'Cari transaksinya',
                      onPressed: () => AppNav.open(Routes.cashflow),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Selisih hanya perkiraan dari pemasukan dan pengeluaran yang tercatat. Tabungan dan investasi tidak dihitung, jadi selisih bisa muncul dari sana. Tidak ada transaksi yang dibuat otomatis dan kekayaan bersihmu tidak berubah.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _Baseline extends StatelessWidget {
  final int actual;
  const _Baseline({required this.actual});

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Saldo awal ${rupiah(actual)}',
          key: const ValueKey('balance-baseline'),
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Ini cek pertamamu, jadi belum ada yang dibandingkan. Cek berikutnya akan dicocokkan dengan angka ini.',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    ),
  );
}

class _Comparison extends StatelessWidget {
  final BalanceReconciliation r;
  const _Comparison(this.r);

  Widget _row(String label, int value, {bool bold = false, Color? color}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ),
            Text(
              rupiah(value),
              style: TextStyle(
                color: color ?? AppColors.textPrimary,
                fontSize: 12,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Hasil pencocokan',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Pill('Perkiraan', color: AppColors.gold, fontSize: 10),
          ],
        ),
        const SizedBox(height: 8),
        _row('Saldo sebelumnya', r.previous),
        _row('Pemasukan dan pengeluaran tercatat', r.netSince),
        _row('Seharusnya sekarang', r.expected),
        const AppDivider(),
        _row(
          r.matches ? 'Cocok' : 'Belum terjelaskan',
          r.unexplained,
          bold: true,
          color: r.matches ? AppColors.xpGreen : AppColors.gold,
        ),
        if (!r.matches) ...[
          const SizedBox(height: 4),
          Text(
            r.unexplained < 0
                ? 'Mungkin pengeluaran tunai atau biaya yang belum tertangkap. Tidak apa-apa.'
                : 'Mungkin ada pemasukan yang belum kamu catat. Tidak apa-apa.',
            key: const ValueKey('balance-hint'),
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ],
    ),
  );
}
