import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:life_rank/core/constants/app_colors.dart';
import 'package:life_rank/core/models/category_models.dart';
import 'package:life_rank/core/models/receipt_item_model.dart';
import 'package:life_rank/core/models/wallet_pocket_model.dart';
import 'package:life_rank/core/services/user_stats_service.dart';
import 'package:life_rank/features/auth/providers/auth_provider.dart';
import 'package:life_rank/features/cashflow/providers/wallet_provider.dart';
import 'package:life_rank/features/cashflow/widgets/manage_categories_sheet.dart';

class AddTransactionBottomSheet extends StatefulWidget {
  final VoidCallback onTransactionAdded;
  final TransactionModel? existingTransaction;

  const AddTransactionBottomSheet({
    super.key,
    required this.onTransactionAdded,
    this.existingTransaction,
  });

  @override
  State<AddTransactionBottomSheet> createState() =>
      _AddTransactionBottomSheetState();
}

class _AddTransactionBottomSheetState
    extends State<AddTransactionBottomSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _categoryCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  // 'income', 'expense', 'saving', 'investment'
  String _type = 'income';
  DateTime _selectedDate = DateTime.now();
  bool _isLoading = false;
  String? _selectedWalletId;

  bool get _isEditMode => widget.existingTransaction != null;

  static const _typeOptions = [
    _TxType('income', '💵', 'Pemasukan', AppColors.xpGreen),
    _TxType('expense', '💸', 'Pengeluaran', AppColors.danger),
  ];

  _TxType get _selected =>
      _typeOptions.firstWhere((t) => t.value == _type);

  @override
  void initState() {
    super.initState();
    // Load wallet + categories if not already loaded
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<WalletProvider>().load();
    });

    if (widget.existingTransaction != null) {
      _type = widget.existingTransaction!.type;
      if (_type != 'income' && _type != 'expense') _type = 'expense';
      _amountCtrl.text =
          widget.existingTransaction!.amount.toStringAsFixed(0);
      _categoryCtrl.text = widget.existingTransaction!.category ?? '';

      // Decode wallet id & note dari note field
      final rawNote = widget.existingTransaction!.note ?? '';
      _selectedWalletId =
          WalletProvider.extractWalletId(rawNote).isEmpty
              ? null
              : WalletProvider.extractWalletId(rawNote);
      if (widget.existingTransaction!.isReceiptGroup) {
        _noteCtrl.text = widget.existingTransaction!.receiptMerchant ?? '';
      } else {
        _noteCtrl.text = WalletProvider.decodeNote(rawNote);
      }
      _selectedDate = widget.existingTransaction!.date;
    }
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _categoryCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectDate(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2101),
      builder: (context, child) => Theme(
        data: ThemeData.dark().copyWith(
          colorScheme: const ColorScheme.dark(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            surface: AppColors.card,
            onSurface: AppColors.textPrimary,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _saveTransaction() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();
    if (auth.supabaseUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Kamu belum login'),
            backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final rawText = _amountCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
      final amount = double.tryParse(rawText) ?? 0;
      if (amount <= 0) return;

      final defaultCategory = switch (_type) {
        'income' => 'Pemasukan',
        'expense' => 'Pengeluaran',
        'saving' => 'Tabungan',
        'investment' => 'Investasi',
        _ => 'Lain-lain',
      };

      // Encode wallet id into note
      String? finalNote;
      if (_isEditMode && widget.existingTransaction!.isReceiptGroup) {
        final oldData = widget.existingTransaction!.receiptData!;
        final updatedMerchant = _noteCtrl.text.trim().isNotEmpty
            ? _noteCtrl.text.trim()
            : oldData.merchant;
        final updatedData = ReceiptGroupData(
            merchant: updatedMerchant, items: oldData.items);
        // Keep receipt data as-is but prepend wallet
        finalNote = WalletProvider.encodeNote(
            updatedData.toEncodedNote(), _selectedWalletId);
      } else {
        final noteText =
            _noteCtrl.text.trim().isNotEmpty ? _noteCtrl.text.trim() : null;
        finalNote = WalletProvider.encodeNote(noteText, _selectedWalletId);
        if (finalNote.isEmpty) finalNote = null;
      }

      final tx = TransactionModel(
        id: _isEditMode ? widget.existingTransaction!.id : '',
        userId: auth.supabaseUser!.id,
        type: _type,
        amount: amount,
        date: _selectedDate,
        category: _categoryCtrl.text.trim().isNotEmpty
            ? _categoryCtrl.text.trim()
            : defaultCategory,
        incomeType: _type == 'income' ? 'fixed' : null,
        note: finalNote,
      );

      if (_isEditMode) {
        await UserStatsService.updateTransaction(tx);
      } else {
        await UserStatsService.addTransaction(tx);
      }

      if (mounted) widget.onTransactionAdded();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sel = _selected;
    return Consumer<WalletProvider>(
      builder: (context, walletProvider, _) {
        final categories = walletProvider.getCategories(_type);
        final pockets = walletProvider.pockets;

        return Container(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ─────────────────────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _isEditMode ? 'Edit Transaksi' : 'Tambah Transaksi',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close,
                          color: AppColors.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Tipe transaksi ──────────────────────────────────────────
                const _Label(text: 'TIPE TRANSAKSI'),
                const SizedBox(height: 10),
                Row(
                  children: _typeOptions.map((opt) {
                    final isActive = _type == opt.value;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _type = opt.value;
                          _categoryCtrl.clear();
                        }),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: EdgeInsets.only(
                            right: opt == _typeOptions.last ? 0 : 8,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isActive
                                ? opt.color.withValues(alpha: 0.18)
                                : AppColors.card,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isActive
                                  ? opt.color
                                  : AppColors.cardBorder,
                              width: isActive ? 1.5 : 1,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(opt.emoji,
                                  style: const TextStyle(fontSize: 18)),
                              const SizedBox(height: 4),
                              Text(
                                opt.label,
                                style: TextStyle(
                                  color: isActive
                                      ? opt.color
                                      : AppColors.textMuted,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // ── Kantong ─────────────────────────────────────────────────
                const _Label(text: 'KANTONG'),
                const SizedBox(height: 8),
                _WalletSelector(
                  pockets: pockets,
                  selectedId: _selectedWalletId,
                  accentColor: sel.color,
                  onChanged: (id) => setState(() => _selectedWalletId = id),
                ),
                const SizedBox(height: 16),

                // ── Jumlah ──────────────────────────────────────────────────
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType: TextInputType.number,
                  style: TextStyle(
                      color: sel.color,
                      fontWeight: FontWeight.w700,
                      fontSize: 18),
                  decoration: InputDecoration(
                    labelText: 'Jumlah (Rp)',
                    labelStyle:
                        const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: sel.color),
                    ),
                    prefixText: 'Rp ',
                    prefixStyle: TextStyle(
                        color: sel.color.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w600),
                  ),
                  validator: (v) {
                    if (v == null || v.isEmpty) return 'Harap isi jumlah';
                    final val = double.tryParse(
                        v.replaceAll(RegExp(r'[^0-9]'), ''));
                    if (val == null || val <= 0) return 'Jumlah harus > 0';
                    return null;
                  },
                ),
                const SizedBox(height: 14),

                // ── Kategori ────────────────────────────────────────────────
                Row(
                  children: [
                    const _Label(text: 'KATEGORI'),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => _openCategoryManager(),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.tune_rounded,
                              color: sel.color, size: 13),
                          const SizedBox(width: 4),
                          Text(
                            'Kelola',
                            style: TextStyle(
                              color: sel.color,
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
                TextFormField(
                  controller: _categoryCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Pilih atau ketik kategori...',
                    hintStyle: const TextStyle(
                        color: AppColors.textMuted, fontSize: 13),
                    filled: true,
                    fillColor: AppColors.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: sel.color),
                    ),
                    prefixIcon: const Icon(Icons.category,
                        color: AppColors.textSecondary, size: 18),
                  ),
                ),
                const SizedBox(height: 8),

                // Category chips (dynamic)
                if (walletProvider.isLoaded) ...[
                  SizedBox(
                    height: 34,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: categories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (ctx, i) {
                        final cat = categories[i];
                        final isSelected =
                            _categoryCtrl.text == cat.name;
                        return GestureDetector(
                          onTap: () => setState(
                              () => _categoryCtrl.text = cat.name),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? sel.color.withValues(alpha: 0.2)
                                  : AppColors.card,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isSelected
                                    ? sel.color
                                    : AppColors.cardBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(cat.emoji,
                                    style: const TextStyle(fontSize: 12)),
                                const SizedBox(width: 5),
                                Text(
                                  cat.name,
                                  style: TextStyle(
                                    color: isSelected
                                        ? sel.color
                                        : AppColors.textSecondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // ── Catatan ─────────────────────────────────────────────────
                TextFormField(
                  controller: _noteCtrl,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    labelText: _type == 'expense'
                        ? 'Pengeluaran untuk apa? (Catatan)'
                        : 'Pemasukan dari apa? (Catatan)',
                    hintText: _type == 'expense'
                        ? 'Contoh: Nasi padang, bayar wifi, beli baju'
                        : 'Contoh: Gaji pokok, freelance web, bonus',
                    hintStyle: const TextStyle(
                        color: AppColors.textMuted, fontSize: 13),
                    labelStyle:
                        const TextStyle(color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    prefixIcon: Icon(
                      _type == 'expense'
                          ? Icons.receipt_long_outlined
                          : Icons.account_balance_wallet_outlined,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // ── Tanggal ─────────────────────────────────────────────────
                GestureDetector(
                  onTap: () => _selectDate(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 16),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today,
                            color: AppColors.textSecondary, size: 18),
                        const SizedBox(width: 12),
                        Text(
                          DateFormat('dd MMM yyyy').format(_selectedDate),
                          style: const TextStyle(
                              color: AppColors.textPrimary, fontSize: 16),
                        ),
                        const Spacer(),
                        const Icon(Icons.arrow_drop_down,
                            color: AppColors.textSecondary),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Tombol Simpan ───────────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _saveTransaction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: sel.color,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(sel.emoji,
                                  style: const TextStyle(fontSize: 18)),
                              const SizedBox(width: 8),
                              Text(
                                _isEditMode
                                    ? 'Simpan Perubahan'
                                    : 'Simpan Transaksi',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openCategoryManager() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ManageCategoriesSheet(txType: _type),
    );
  }
}

// ── Wallet Selector ───────────────────────────────────────────────────────────

class _WalletSelector extends StatelessWidget {
  final List<WalletPocket> pockets;
  final String? selectedId;
  final Color accentColor;
  final void Function(String?) onChanged;

  const _WalletSelector({
    required this.pockets,
    required this.selectedId,
    required this.accentColor,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (pockets.isEmpty) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 56,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: pockets.length + 1, // +1 for "Semua/Tidak ada"
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (ctx, i) {
          if (i == 0) {
            // "Tidak ada" option
            final isSelected = selectedId == null;
            return GestureDetector(
              onTap: () => onChanged(null),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? accentColor.withValues(alpha: 0.15)
                      : AppColors.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? accentColor : AppColors.cardBorder,
                    width: isSelected ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('🚫', style: TextStyle(fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(
                      'Umum',
                      style: TextStyle(
                        color: isSelected
                            ? accentColor
                            : AppColors.textMuted,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          final pocket = pockets[i - 1];
          final isSelected = selectedId == pocket.id;
          return GestureDetector(
            onTap: () => onChanged(pocket.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected
                    ? pocket.color.withValues(alpha: 0.18)
                    : AppColors.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? pocket.color : AppColors.cardBorder,
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(pocket.emoji, style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(
                    pocket.name,
                    style: TextStyle(
                      color: isSelected
                          ? pocket.color
                          : AppColors.textMuted,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

class _Label extends StatelessWidget {
  final String text;

  const _Label({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 2,
      ),
    );
  }
}

class _TxType {
  final String value;
  final String emoji;
  final String label;
  final Color color;

  const _TxType(this.value, this.emoji, this.label, this.color);
}
