import 'package:flutter/material.dart';

import '../../../core/model/models.dart';
import '../../../core/nav/nav.dart';
import '../../../core/services/user_stats_service.dart';
import '../../../core/ui/choices.dart';
import '../../../core/ui/components.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/util/format.dart';
import '../../auth/auth_store.dart';
import '../cashflow_logic.dart';
import 'manage_sheets.dart';

class _TxType {
  final String value;
  final String emoji;
  final String label;
  final Color Function() color;
  const _TxType(this.value, this.emoji, this.label, this.color);
}

final _sheetTypes = [
  _TxType('income', '💵', 'Pemasukan', () => AppColors.xpGreen),
  _TxType('expense', '💸', 'Pengeluaran', () => AppColors.danger),
];

/// Compact add/edit sheet with wallet pocket and custom categories. Returns true when saved.
Future<bool> showTransactionSheet(
  BuildContext context,
  TransactionModel? existing,
) async {
  final r = await showAppSheet<bool>(
    context,
    backgroundColor: AppColors.surface,
    builder: (_) => _TransactionSheet(existing: existing),
  );
  return r == true;
}

class _TransactionSheet extends StatefulWidget {
  final TransactionModel? existing;
  const _TransactionSheet({this.existing});
  @override
  State<_TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<_TransactionSheet> {
  TransactionModel? get _ex => widget.existing;
  bool get _isEdit => _ex != null;

  late String _type = (_ex?.type == 'income' || _ex?.type == 'expense')
      ? _ex!.type
      : (_ex != null ? 'expense' : 'income');
  late String _amount = _ex == null ? '' : _ex!.amount.round().toString();
  late final TextEditingController _category = TextEditingController(
    text: _ex?.category ?? '',
  );
  late String? _walletId = WalletStore.extractWalletId(_ex?.note).isEmpty
      ? null
      : WalletStore.extractWalletId(_ex?.note);
  late final TextEditingController _note = TextEditingController(
    text: _ex == null
        ? ''
        : (_ex!.isReceiptGroup
              ? (_ex!.receiptMerchant ?? '')
              : WalletStore.decodeNote(_ex!.note)),
  );
  late DateTime _date = _ex?.date ?? Dates.today();
  bool _loading = false;
  String? _amountError;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
  }

  @override
  void dispose() {
    _category.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final value = double.tryParse(_amount);
    setState(() {
      _amountError = _amount.isEmpty
          ? 'Harap isi jumlah'
          : ((value == null || value <= 0) ? 'Jumlah harus > 0' : null);
    });
    if (_amountError != null) return;
    final user = AuthStore.current.userId;
    if (user == null) {
      Snack.show('Kamu belum login', isError: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final defaultCategory = TransactionComposer.defaultCategory(_type);
      final noteText = _note.text.trim();
      String? finalNote;
      if (_isEdit && _ex!.isReceiptGroup) {
        // Keep receipt data, update the merchant, prepend the wallet tag.
        final old = _ex!.receiptData!;
        final updated = ReceiptGroupData(
          noteText.isEmpty ? old.merchant : noteText,
          old.items,
        );
        finalNote = WalletStore.encodeNote(updated.toEncodedNote(), _walletId);
      } else {
        final n = WalletStore.encodeNote(
          noteText.isEmpty ? null : noteText,
          _walletId,
        );
        finalNote = n.isEmpty ? null : n;
      }
      final cat = _category.text.trim().isEmpty
          ? defaultCategory
          : _category.text.trim();
      if (_isEdit) {
        await UserStatsService.updateTransaction(
          TransactionModel(
            id: _ex!.id,
            userId: user,
            type: _type,
            amount: value!,
            date: _date,
            category: cat,
            incomeType: _type == 'income' ? 'fixed' : null,
            note: finalNote,
          ),
        );
      } else {
        await TransactionComposer.record(
          TransactionComposer.compose(
            userId: user,
            type: _type,
            amount: value!,
            date: _date,
            category: _category.text,
            note: finalNote,
          ),
          AuthStore.current.stats?.financialXp ?? 0,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      Snack.show('Gagal menyimpan. ${friendlyError(e)}.', isError: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _label(String t) => Text(
    t,
    style: TextStyle(
      color: AppColors.textSecondary,
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 2,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final sel = _sheetTypes.firstWhere((t) => t.value == _type);
    final selColor = sel.color();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: ListenableBuilder(
          listenable: WalletStore.instance,
          builder: (context, _) {
            final wallet = WalletStore.instance.state;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEdit ? 'Ubah Transaksi' : 'Tambah Transaksi',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(
                        Icons.close_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _label('TIPE TRANSAKSI'),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final opt in _sheetTypes)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: opt == _sheetTypes.last ? 0 : 8,
                          ),
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _type = opt.value;
                              _category.clear();
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: _type == opt.value
                                    ? opt.color().al(0.18)
                                    : AppColors.card,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _type == opt.value
                                      ? opt.color()
                                      : AppColors.cardBorder,
                                  width: _type == opt.value ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    opt.emoji,
                                    style: const TextStyle(fontSize: 18),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    opt.label,
                                    style: TextStyle(
                                      color: _type == opt.value
                                          ? opt.color()
                                          : AppColors.textMuted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (wallet.pockets.isNotEmpty) ...[
                  _label('KANTONG'),
                  const SizedBox(height: 8),
                  // Sized by its chips, not a fixed height: a selected chip's thicker border and larger
                  // system text sizes no longer overflow.
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _PocketChip(
                          '🚫',
                          'Umum',
                          _walletId == null,
                          selColor,
                          () => setState(() => _walletId = null),
                        ),
                        for (final p in wallet.pockets)
                          _PocketChip(
                            p.emoji,
                            p.name,
                            _walletId == p.id,
                            p.color,
                            () => setState(() => _walletId = p.id),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                MoneyInput(
                  value: _amount,
                  onChanged: (v) => setState(() {
                    _amount = v;
                    _amountError = null;
                  }),
                  label: 'Jumlah (Rp)',
                  isError: _amountError != null,
                  supportingText: _amountError,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _label('KATEGORI'),
                    const Spacer(),
                    InkWell(
                      onTap: () => showManageCategoriesSheet(context, _type),
                      child: Row(
                        children: [
                          Icon(Icons.tune_rounded, color: selColor, size: 13),
                          const SizedBox(width: 4),
                          Text(
                            'Kelola',
                            style: TextStyle(
                              color: selColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                AppTextField(
                  controller: _category,
                  hint: 'Pilih atau ketik kategori...',
                  leadingIcon: const Icon(Icons.category_rounded, size: 18),
                  focusColor: selColor,
                  radius: 12,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                if (wallet.isLoaded) ...[
                  SizedBox(
                    height: 34,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final cat in wallet.categories(_type))
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: GestureDetector(
                              onTap: () =>
                                  setState(() => _category.text = cat.name),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _category.text == cat.name
                                      ? selColor.al(0.2)
                                      : AppColors.card,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: _category.text == cat.name
                                        ? selColor
                                        : AppColors.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      cat.emoji,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      cat.name,
                                      style: TextStyle(
                                        color: _category.text == cat.name
                                            ? selColor
                                            : AppColors.textSecondary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                AppTextField(
                  controller: _note,
                  label: _type == 'expense'
                      ? 'Pengeluaran untuk apa? (Catatan)'
                      : 'Pemasukan dari apa? (Catatan)',
                  hint: _type == 'expense'
                      ? 'Contoh: Nasi padang, bayar wifi, beli baju'
                      : 'Contoh: Gaji pokok, freelance web, bonus',
                  leadingIcon: Icon(
                    _type == 'expense'
                        ? Icons.receipt_long_outlined
                        : Icons.account_balance_wallet_outlined,
                  ),
                  radius: 12,
                ),
                const SizedBox(height: 14),
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    final d = await pickAppDate(context, _date);
                    if (d != null) setState(() => _date = d);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          color: AppColors.textSecondary,
                          size: 18,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            Dates.format(_date, 'dd MMM yyyy'),
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_drop_down_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  _isEdit ? 'Simpan Perubahan' : 'Simpan Transaksi',
                  onPressed: _save,
                  loading: _loading,
                  color: selColor,
                  height: 52,
                  radius: 14,
                  leading: Text(
                    sel.emoji,
                    style: const TextStyle(fontSize: 18),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PocketChip extends StatelessWidget {
  final String emoji;
  final String name;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  const _PocketChip(
    this.emoji,
    this.name,
    this.selected,
    this.color,
    this.onTap,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color.al(0.18) : AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? color : AppColors.cardBorder,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 2),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? color : AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
