import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/model/models.dart';
import '../../../core/nav/nav.dart';
import '../../../core/services/user_stats_service.dart';
import '../../../core/ui/components.dart';
import '../../../core/ui/overlays.dart';
import '../../../core/ui/subnav.dart';
import '../../../core/util/format.dart';
import '../../../core/util/year_month.dart';
import '../../auth/auth_store.dart';
import '../../importer/daily_expense_card.dart';
import '../../importer/inbox.dart';
import '../../journey/journey.dart';
import '../../web3/web3_tracking.dart';
import '../cashflow_logic.dart';
import 'receipt_items_sheet.dart';
import 'transaction_sheet.dart';

/// True for expense rows that are really asset allocation (savings / investment / emergency fund).
bool isAssetCategory(String? category) {
  final c = category?.toLowerCase();
  if (c == null) return false;
  return c.contains('investasi') ||
      c.contains('tabungan') ||
      c.contains('dana darurat');
}

String categoryEmoji(TransactionModel tx) {
  final c = (tx.category ?? '').toLowerCase();
  if (c.contains('makan') || c.contains('food')) return '🍜';
  if (c.contains('transport') || c.contains('bensin')) return '🚗';
  if (c.contains('belanja') || c.contains('shopping')) return '🛍️';
  if (tx.type == 'income') return '↙️';
  if (tx.type == 'saving') return '🏦';
  if (tx.type == 'investment') return '📈';
  if (tx.isReceiptGroup) return '🧾';
  return '•';
}

/// The other half of a transfer: same day and amount, opposite direction.
TransactionModel? _transferPartner(
  TransactionModel tx,
  List<TransactionModel> all,
) {
  if (!tx.isTransfer) return null;
  final other = tx.type == 'expense' ? 'income' : 'expense';
  for (final t in all) {
    if (t.id != tx.id &&
        t.type == other &&
        t.date == tx.date &&
        t.amount == tx.amount &&
        t.isTransfer)
      return t;
  }
  return null;
}

/// Transaction ledger with month / type / wallet filters, search, edit and delete.
class CashflowScreen extends StatefulWidget {
  const CashflowScreen({super.key});
  @override
  State<CashflowScreen> createState() => _CashflowScreenState();
}

class _CashflowScreenState extends State<CashflowScreen> {
  bool _loading = true;
  bool _loadError = false;
  bool _monthInitialised = false;
  List<TransactionModel> _transactions = const [];
  YearMonth? _selectedMonth;
  String _typeFilter = 'all';
  String? _walletFilter;
  final _query = TextEditingController();
  bool _searching = false;
  final Set<String> _expanded = {};
  int _web3Revision = 0;

  late final Listenable _listen = Listenable.merge([
    WalletStore.instance,
    Web3TrackingController.instance,
    InboxStore.instance,
  ]);

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
    InboxStore.instance.load();
    Web3TrackingController.instance.addListener(_onWeb3);
    _web3Revision = Web3TrackingController.instance.state.revision;
    _load();
  }

  @override
  void dispose() {
    Web3TrackingController.instance.removeListener(_onWeb3);
    _query.dispose();
    super.dispose();
  }

  void _onWeb3() {
    final r = Web3TrackingController.instance.state.revision;
    if (r != _web3Revision) {
      _web3Revision = r;
      if (r > 0) _load();
    }
  }

  Future<void> _load() async {
    final user = AuthStore.current.userId;
    if (user == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final list = await UserStatsService.fetchTransactions(user);
      if (!mounted) return;
      _transactions = [...list]..sort((a, b) => b.date.compareTo(a.date));
      _loadError = false;
      // First open lands on the current month so the totals mean "this month", not "ever".
      if (!_monthInitialised) {
        _monthInitialised = true;
        final now = YearMonth.now();
        if (_transactions.any((t) => YearMonth.from(t.date) == now))
          _selectedMonth = now;
      }
    } catch (_) {
      _loadError = true;
      // Keep what is already on screen; only say that it may be stale.
      if (_transactions.isNotEmpty)
        Snack.show(
          'Tidak bisa memperbarui. Data yang tampil mungkin belum terbaru.',
          actionLabel: 'Coba lagi',
          isError: true,
          onAction: _load,
        );
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pushAndReload(String route) async {
    await AppNav.push<void>(route);
    if (mounted) await _load();
  }

  Future<void> _delete(TransactionModel tx) async {
    final ok = await confirmDialog(
      context,
      title: 'Hapus transaksi?',
      message:
          '"${tx.category ?? tx.type}" sebesar Rp ${idrGroup(tx.amount)} akan dihapus permanen.',
      confirmLabel: 'Hapus',
      destructive: true,
    );
    if (!ok) return;
    try {
      await UserStatsService.deleteTransaction(tx.id);
      // A transfer is two rows; leaving one behind would change a balance.
      final partner = _transferPartner(tx, _transactions);
      if (partner != null) await UserStatsService.deleteTransaction(partner.id);
      Snack.show('Transaksi dihapus');
      await _load();
    } catch (_) {
      Snack.show(
        'Transaksi belum terhapus. Periksa koneksi lalu coba lagi.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _listen,
    builder: (context, _) {
      final wallet = WalletStore.instance.state;
      final months =
          _transactions.map((t) => YearMonth.from(t.date)).toSet().toList()
            ..sort((a, b) => b.compareTo(a));
      final monthTx = _selectedMonth == null
          ? _transactions
          : _transactions
                .where((t) => YearMonth.from(t.date) == _selectedMonth)
                .toList();
      final q = _query.text.trim().toLowerCase();
      final filtered = monthTx.where((tx) {
        return (_typeFilter == 'all' || tx.type == _typeFilter) &&
            (_walletFilter == null ||
                WalletStore.extractWalletId(tx.note) == _walletFilter) &&
            (q.isEmpty ||
                (tx.category ?? '').toLowerCase().contains(q) ||
                tx.displayNote.toLowerCase().contains(q));
      }).toList();
      var income = 0.0, pureExpense = 0.0;
      for (final tx in filtered) {
        // Internal transfers are neither income nor spending; refunds give spending back.
        if (tx.isTransfer) continue;
        if (tx.isRefund) {
          pureExpense -= tx.amount;
        } else if (tx.type == 'income') {
          income += tx.amount;
        } else if (tx.type == 'expense' && !isAssetCategory(tx.category)) {
          pureExpense += tx.amount;
        }
      }
      if (pureExpense < 0) pureExpense = 0;
      final waiting = InboxStore.instance.pendingOnly;
      return Scaffold(
        backgroundColor: AppColors.background,
        floatingActionButton: GestureDetector(
          // Tap opens the composer; long-press opens the compact quick-add sheet.
          onLongPress: () async {
            if (await showTransactionSheet(context, null)) {
              unawaited(_load());
              // "Respect+" popup after logging through the quick sheet.
              Overlays.respect();
            }
          },
          child: Semantics(
            button: true,
            label: 'Catat transaksi',
            child: Material(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => _pushAndReload(Routes.addTransaction),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, color: AppColors.onPrimary),
                      const SizedBox(width: 8),
                      Text(
                        'Tambah',
                        style: TextStyle(
                          color: AppColors.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        body: _loading
            ? Center(child: CircularProgressIndicator(color: AppColors.primary))
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    MediaQuery.of(context).padding.top + 16,
                    16,
                    100,
                  ),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Catatan',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 28,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.8,
                                ),
                              ),
                              Text(
                                'Semua uang masuk dan keluar',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _RoundAction(
                          icon: Icons.search_rounded,
                          tooltip: 'Cari transaksi',
                          onTap: () => setState(() => _searching = !_searching),
                        ),
                        const SizedBox(width: 8),
                        _RoundAction(
                          icon: Icons.file_upload_outlined,
                          tooltip: 'Impor transaksi',
                          onTap: () => _pushAndReload(Routes.importer),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    CatatanSubnav(current: Routes.cashflow, waiting: waiting),
                    const SizedBox(height: 14),
                    _MonthNav(
                      selected: _selectedMonth,
                      months: months,
                      income: income,
                      expense: pureExpense,
                      onChange: (m) => setState(() => _selectedMonth = m),
                    ),
                    const SizedBox(height: 12),
                    _FilterChips(
                      typeValue: _typeFilter,
                      typeOptions: const {
                        'all': 'Semua jenis',
                        'expense': 'Pengeluaran',
                        'income': 'Pemasukan',
                        'saving': 'Tabungan',
                        'investment': 'Investasi',
                      },
                      onType: (v) => setState(() => _typeFilter = v),
                      walletValue: _walletFilter,
                      walletOptions: wallet.pockets.isEmpty
                          ? null
                          : {
                              null: 'Semua akun',
                              for (final p in wallet.pockets) p.id: p.name,
                            },
                      onWallet: (v) => setState(() => _walletFilter = v),
                    ),
                    if (_searching || _query.text.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      AppTextField(
                        controller: _query,
                        hint: 'Cari transaksi',
                        radius: 12,
                        leadingIcon: const Icon(Icons.search_rounded),
                        trailingIcon: _query.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Hapus pencarian',
                                onPressed: () => setState(_query.clear),
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: AppColors.textMuted,
                                ),
                              ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (_transactions.length >=
                        UserStatsService.transactionLimit) ...[
                      Text(
                        'Menampilkan ${UserStatsService.transactionLimit} transaksi terbaru.',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (filtered.isEmpty)
                      _empty()
                    else
                      for (final day in _byDay(filtered)) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  Dates.sameDay(day.first.date, Dates.today())
                                      ? 'Hari ini'
                                      : Dates.id(
                                          day.first.date,
                                          'EEEE, dd MMM',
                                        ),
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                _net(day),
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.only(bottom: 16),
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: softShadow(),
                          ),
                          child: Column(
                            children: [for (final tx in day) _tileFor(tx)],
                          ),
                        ),
                      ],
                    const SizedBox(height: 4),
                    DailyExpenseCard(transactions: _transactions),
                  ],
                ),
              ),
      );
    },
  );

  /// Consecutive transactions of the same day, in list order.
  List<List<TransactionModel>> _byDay(List<TransactionModel> list) {
    final out = <List<TransactionModel>>[];
    for (final tx in list) {
      if (out.isNotEmpty && Dates.sameDay(out.last.first.date, tx.date)) {
        out.last.add(tx);
      } else {
        out.add([tx]);
      }
    }
    return out;
  }

  /// "Net +Rp 5.800.000": income minus spending of one day; transfers are neither.
  String _net(List<TransactionModel> day) {
    var n = 0.0;
    for (final tx in day) {
      if (tx.isTransfer) continue;
      if (tx.isRefund) {
        n += tx.amount;
      } else if (tx.type == 'income') {
        n += tx.amount;
      } else if (tx.type == 'expense' && !isAssetCategory(tx.category)) {
        n -= tx.amount;
      }
    }
    return 'Net ${n < 0 ? '-' : '+'}Rp ${idrGroup(n.abs())}';
  }

  Widget _tileFor(TransactionModel tx) => _TransactionTile(
    key: ValueKey(tx.id),
    tx: tx,
    expanded: _expanded.contains(tx.id),
    onToggle: () => setState(
      () => _expanded.contains(tx.id)
          ? _expanded.remove(tx.id)
          : _expanded.add(tx.id),
    ),
    onEdit: () async {
      if (await showTransactionSheet(context, tx)) unawaited(_load());
    },
    onDelete: () => _delete(tx),
  );

  Widget _empty() {
    final filtering = _transactions.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        children: [
          if (_loadError && _transactions.isEmpty) ...[
            Icon(
              Icons.error_outline_rounded,
              color: AppColors.danger,
              size: 44,
            ),
            const SizedBox(height: 12),
            Text(
              'Transaksi belum bisa dimuat',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Periksa koneksi internetmu, lalu coba lagi.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              'Coba lagi',
              expand: false,
              height: 46,
              radius: 23,
              fontSize: 15,
              onPressed: () {
                setState(() => _loading = true);
                _load();
              },
            ),
          ] else ...[
            const Text('📭', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 12),
            Text(
              filtering
                  ? 'Tidak ada transaksi yang cocok'
                  : 'Belum ada transaksi',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              filtering
                  ? 'Coba ubah bulan, jenis, atau kata kunci pencarian.'
                  : 'Catat pengeluaran atau pemasukan pertamamu — cukup satu kalimat.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            if (filtering)
              TonalButton(
                'Reset filter',
                expand: false,
                onPressed: () {
                  setState(() {
                    _selectedMonth = null;
                    _typeFilter = 'all';
                    _walletFilter = null;
                    _query.clear();
                  });
                },
              )
            else
              PrimaryButton(
                'Catat transaksi pertama',
                expand: false,
                height: 46,
                radius: 23,
                fontSize: 15,
                onPressed: () => _pushAndReload(Routes.addTransaction),
              ),
          ],
        ],
      ),
    );
  }
}

/// "< November 2026 >" with the month's totals under it; arrows walk through the months that have records.
class _MonthNav extends StatelessWidget {
  final YearMonth? selected;
  final List<YearMonth> months;
  final double income;
  final double expense;
  final ValueChanged<YearMonth?> onChange;
  const _MonthNav({
    required this.selected,
    required this.months,
    required this.income,
    required this.expense,
    required this.onChange,
  });

  Widget _arrow(IconData icon, String tip, VoidCallback? onTap) => Semantics(
    button: true,
    label: tip,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.card,
          shape: BoxShape.circle,
          boxShadow: softShadow(),
        ),
        child: Icon(
          icon,
          size: 20,
          color: onTap == null ? AppColors.textMuted : AppColors.textPrimary,
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final i = selected == null ? -1 : months.indexOf(selected!);
    final older = months.isEmpty || i + 1 >= months.length
        ? null
        : () => onChange(months[i + 1]);
    final newer = i <= 0 ? null : () => onChange(months[i - 1]);
    return Row(
      children: [
        _arrow(Icons.chevron_left_rounded, 'Bulan sebelumnya', older),
        Expanded(
          child: Column(
            children: [
              Text(
                selected == null
                    ? 'Semua waktu'
                    : Dates.id(selected!.atDay(1), 'MMMM yyyy'),
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Pemasukan Rp ${idrGroup(income)} · Pengeluaran Rp ${idrGroup(expense)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ),
        _arrow(Icons.chevron_right_rounded, 'Bulan berikutnya', newer),
      ],
    );
  }
}

/// Pill filters under the month: Semua resets, Jenis and Akun open a menu and light up while one is chosen.
class _FilterChips extends StatelessWidget {
  final String typeValue;
  final Map<String, String> typeOptions;
  final ValueChanged<String> onType;
  final String? walletValue;
  final Map<String?, String>? walletOptions;
  final ValueChanged<String?> onWallet;
  const _FilterChips({
    required this.typeValue,
    required this.typeOptions,
    required this.onType,
    required this.walletValue,
    required this.walletOptions,
    required this.onWallet,
  });

  Widget _chip(String label, bool on) => Container(
    constraints: const BoxConstraints(minHeight: 36),
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    decoration: BoxDecoration(
      color: on ? AppColors.primary : AppColors.fill,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: on ? Colors.white : AppColors.textSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final none = typeValue == 'all' && walletValue == null;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              onType('all');
              onWallet(null);
            },
            child: _chip('Semua', none),
          ),
          const SizedBox(width: 8),
          if (walletOptions != null) ...[
            PopupMenuButton<String?>(
              color: AppColors.card,
              tooltip: 'Pilih akun',
              onSelected: onWallet,
              itemBuilder: (_) => [
                for (final e in walletOptions!.entries)
                  PopupMenuItem<String?>(value: e.key, child: Text(e.value)),
              ],
              child: _chip(
                walletValue == null
                    ? 'Akun'
                    : (walletOptions![walletValue] ?? 'Akun'),
                walletValue != null,
              ),
            ),
            const SizedBox(width: 8),
          ],
          PopupMenuButton<String>(
            color: AppColors.card,
            tooltip: 'Pilih jenis',
            onSelected: onType,
            itemBuilder: (_) => [
              for (final e in typeOptions.entries)
                PopupMenuItem<String>(value: e.key, child: Text(e.value)),
            ],
            child: _chip(
              typeValue == 'all'
                  ? 'Jenis'
                  : (typeOptions[typeValue] ?? 'Jenis'),
              typeValue != 'all',
            ),
          ),
        ],
      ),
    );
  }
}

class _TransactionTile extends StatelessWidget {
  final TransactionModel tx;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _TransactionTile({
    super.key,
    required this.tx,
    required this.expanded,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isIncome = tx.type == 'income';
    final prefix = isIncome ? '+' : '-';
    final note = tx.isReceiptGroup
        ? (tx.receiptMerchant ?? tx.displayNote)
        : WalletStore.decodeNote(tx.note);
    final date = Dates.sameDay(tx.date, Dates.today())
        ? 'Hari ini'
        : Dates.id(tx.date, 'dd MMM yyyy');
    final group = tx.receiptData;
    final tint = isIncome ? AppColors.xpGreen : AppColors.primary;
    final walletId = WalletStore.extractWalletId(tx.note);
    final walletName = WalletStore.instance.state.pockets
        .where((p) => p.id == walletId)
        .map((p) => p.name)
        .firstOrNull;
    final cat = tx.category ?? 'Tanpa kategori';
    final title = note.trim().isNotEmpty ? note.trim() : cat;
    final sub = [if (note.trim().isNotEmpty) cat, ?walletName].join(' · ');
    return Padding(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: tx.isReceiptGroup ? onToggle : onEdit,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: tint.al(0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        categoryEmoji(tx),
                        style: const TextStyle(fontSize: 20),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            sub.isEmpty ? date : sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$prefix Rp ${idrGroup(tx.amount)}',
                      style: TextStyle(
                        color: isIncome
                            ? AppColors.xpGreen
                            : AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    PopupMenuButton<String>(
                      color: AppColors.card,
                      tooltip: 'Aksi transaksi',
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: AppColors.textMuted,
                        size: 18,
                      ),
                      onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                      itemBuilder: (_) => [
                        const PopupMenuItem(value: 'edit', child: Text('Ubah')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Hapus',
                            style: TextStyle(color: AppColors.danger),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (expanded && group != null)
              _ReceiptDetail(items: group.items, total: tx.amount),
          ],
        ),
      ),
    );
  }
}

/// Expandable receipt breakdown (DETAIL PEMBELIAN / PAJAK & BIAYA LAINNYA).
class _ReceiptDetail extends StatelessWidget {
  final List<ReceiptItem> items;
  final double total;
  const _ReceiptDetail({required this.items, required this.total});

  @override
  Widget build(BuildContext context) {
    final products = items.where((i) => !i.isChargeOrTax).toList();
    final charges = items.where((i) => i.isChargeOrTax).toList();
    Widget header(String t) => Text(
      t,
      style: TextStyle(
        color: AppColors.textSecondary,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.5,
      ),
    );
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.al(0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (products.isNotEmpty) ...[
            header('DETAIL PEMBELIAN'),
            const SizedBox(height: 6),
            for (final i in products) _ReceiptRow(i, false),
          ],
          if (charges.isNotEmpty) ...[
            const SizedBox(height: 8),
            header('PAJAK & BIAYA LAINNYA'),
            const SizedBox(height: 6),
            for (final i in charges) _ReceiptRow(i, true),
          ],
          const SizedBox(height: 8),
          const AppDivider(thickness: 1),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Total',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Rp ${idrGroup(total)}',
                style: TextStyle(
                  color: AppColors.danger,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  final ReceiptItem item;
  final bool isCharge;
  const _ReceiptRow(this.item, this.isCharge);

  @override
  Widget build(BuildContext context) {
    final tag = item.chargeTag;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        children: [
          if (tag != null)
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: chargeColor(tag).al(0.12),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: chargeColor(tag).al(0.35)),
              ),
              child: Text(
                tag,
                style: TextStyle(
                  color: chargeColor(tag),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            Container(
              margin: const EdgeInsets.only(left: 1, right: 8),
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.textMuted,
                shape: BoxShape.circle,
              ),
            ),
          Expanded(
            child: Text(
              item.qty > 1 ? '${item.name} (${item.qty}×)' : item.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: isCharge
                    ? AppColors.textSecondary
                    : AppColors.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Rp ${idrGroup(item.effectiveTotal)}',
            style: TextStyle(
              color: isCharge ? AppColors.textSecondary : AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// White round icon button used in the Catatan header (search, import).
class _RoundAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _RoundAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.card,
          shape: BoxShape.circle,
          boxShadow: softShadow(),
        ),
        child: Icon(icon, size: 21, color: AppColors.textPrimary),
      ),
    ),
  );
}
