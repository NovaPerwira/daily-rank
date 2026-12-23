import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/model/models.dart';
import '../../../core/nav/nav.dart';
import '../../../core/ui/choices.dart';
import '../../../core/ui/components.dart';
import '../../../core/util/format.dart';
import '../cashflow_logic.dart';

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: AppColors.textSecondary,
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 2,
    ),
  );
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double padding;
  final double size;
  final VoidCallback onTap;
  const _ActionIcon(
    this.icon,
    this.color,
    this.onTap, {
    this.padding = 8,
    this.size = 16,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(8),
    onTap: onTap,
    child: Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: color.al(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: color, size: size),
    ),
  );
}

class _SheetHeader extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onClose;
  const _SheetHeader(
    this.icon,
    this.color,
    this.title,
    this.subtitle,
    this.onClose,
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.al(0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onClose,
          icon: Icon(Icons.close_rounded, color: AppColors.textMuted),
        ),
      ],
    ),
  );
}

Future<void> _confirmDelete(
  BuildContext context,
  String title,
  String body,
  VoidCallback onConfirm,
) async {
  if (await confirmDialog(
    context,
    title: title,
    message: body,
    confirmLabel: 'Hapus',
    destructive: true,
  ))
    onConfirm();
}

/// "Kantong Uang" — list, add, edit and delete money pockets.
Future<void> showManageWalletsSheet(BuildContext context) => showAppSheet<void>(
  context,
  backgroundColor: AppColors.surface,
  builder: (_) => const _ManageWalletsSheet(),
);

class _ManageWalletsSheet extends StatefulWidget {
  const _ManageWalletsSheet();
  @override
  State<_ManageWalletsSheet> createState() => _ManageWalletsSheetState();
}

class _ManageWalletsSheetState extends State<_ManageWalletsSheet> {
  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: WalletStore.instance,
    builder: (context, _) {
      final pockets = WalletStore.instance.state.pockets;
      return SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          children: [
            const SizedBox(height: 12),
            const SheetHandle(),
            const SizedBox(height: 20),
            _SheetHeader(
              Icons.account_balance_wallet_rounded,
              AppColors.primary,
              'Kantong Uang',
              'Kelola rekening & dompet kamu',
              () => Navigator.pop(context),
            ),
            const SizedBox(height: 16),
            const AppDivider(thickness: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                children: [
                  for (final p in pockets)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: p.color.al(0.3)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: p.color.al(0.15),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              p.emoji,
                              style: const TextStyle(fontSize: 20),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  p.name,
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Saldo awal: Rp ${idrGroup(p.initialBalance)}',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          _ActionIcon(
                            Icons.edit_rounded,
                            AppColors.primary,
                            () => _showWalletForm(context, p),
                          ),
                          if (p.id != 'cash') ...[
                            const SizedBox(width: 4),
                            _ActionIcon(
                              Icons.delete_outline_rounded,
                              AppColors.danger,
                              () => _confirmDelete(
                                context,
                                'Hapus ${p.emoji} ${p.name}?',
                                'Histori transaksi yang ditag ke kantong ini tidak akan ikut terhapus.',
                                () => WalletStore.instance.deletePocket(p.id),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SafeArea(
                top: false,
                child: PrimaryButton(
                  'Tambah Kantong Baru',
                  height: 52,
                  radius: 14,
                  fontSize: 15,
                  leading: const Icon(Icons.add_rounded),
                  onPressed: () => _showWalletForm(context, null),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

Future<void> _showWalletForm(BuildContext context, WalletPocket? existing) =>
    showAppSheet<void>(
      context,
      backgroundColor: AppColors.surface,
      builder: (_) => _WalletForm(existing: existing),
    );

class _WalletForm extends StatefulWidget {
  final WalletPocket? existing;
  const _WalletForm({this.existing});
  @override
  State<_WalletForm> createState() => _WalletFormState();
}

class _WalletFormState extends State<_WalletForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late String _balance =
      widget.existing == null || widget.existing!.initialBalance == 0
      ? ''
      : widget.existing!.initialBalance.round().toString();
  late String _emoji = widget.existing?.emoji ?? '🏦';
  late Color _color = widget.existing?.color ?? WalletColors.presets[0];
  late AccountType _type = widget.existing?.type ?? AccountType.bank;
  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Ubah Kantong' : 'Kantong Baru',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(
                    Icons.close_rounded,
                    color: AppColors.textMuted,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.al(0.3), color.al(0.1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: color.al(0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_emoji, style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _name.text.isEmpty ? 'Nama Kantong' : _name.text,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          'Saldo Awal',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const _FieldLabel('JENIS AKUN'),
            const SizedBox(height: 8),
            ChipRow<AccountType>(
              options: AccountType.values,
              selected: _type,
              label: (t) => '${t.emoji} ${t.label}',
              onSelect: (t) => setState(() {
                _type = t;
                if (!_isEdit) _emoji = t.emoji;
              }),
            ),
            const SizedBox(height: 16),
            const _FieldLabel('NAMA KANTONG'),
            const SizedBox(height: 8),
            AppTextField(
              controller: _name,
              hint: 'Contoh: BCA, SeaBank, Dompet...',
              leadingIcon: const Icon(
                Icons.account_balance_wallet_rounded,
                size: 18,
              ),
              focusColor: color,
              radius: 12,
              onChanged: (_) => setState(() {}),
              textStyle: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            _FieldLabel(
              _type.liability
                  ? 'TAGIHAN / UTANG SAAT INI (Rp)'
                  : 'SALDO AWAL (Rp)',
            ),
            const SizedBox(height: 8),
            MoneyInput(
              value: _balance,
              onChanged: (v) => setState(() => _balance = v),
              label: '',
            ),
            const SizedBox(height: 16),
            const _FieldLabel('IKON'),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: WalletEmojis.presets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final em = WalletEmojis.presets[i];
                  final sel = em == _emoji;
                  return GestureDetector(
                    onTap: () => setState(() => _emoji = em),
                    child: Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: sel ? color.al(0.2) : AppColors.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: sel ? color : AppColors.cardBorder,
                          width: sel ? 2 : 1,
                        ),
                      ),
                      child: Text(em, style: const TextStyle(fontSize: 20)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            const _FieldLabel('WARNA'),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: WalletColors.presets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final c = WalletColors.presets[i];
                  final sel = c == _color;
                  return GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sel ? Colors.white : Colors.transparent,
                          width: 2.5,
                        ),
                        boxShadow: sel ? glow(c.al(0.5), 8) : null,
                      ),
                      child: sel
                          ? const Icon(
                              Icons.check_rounded,
                              color: Colors.white,
                              size: 16,
                            )
                          : null,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              _isEdit ? 'Simpan Perubahan' : 'Buat Kantong',
              color: color,
              height: 52,
              radius: 14,
              fontSize: 15,
              onPressed: () {
                final n = _name.text.trim();
                if (n.isEmpty) {
                  Snack.show('Nama kantong tidak boleh kosong', isError: true);
                  return;
                }
                final b = double.tryParse(_balance) ?? 0.0;
                if (_isEdit) {
                  WalletStore.instance.updatePocket(
                    widget.existing!.copyWith(
                      name: n,
                      emoji: _emoji,
                      color: _color,
                      initialBalance: b,
                      type: _type,
                    ),
                  );
                } else {
                  WalletStore.instance.addPocket(n, _emoji, _color, b, _type);
                }
                HapticFeedback.selectionClick();
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Built-in (locked) plus custom categories for income or expense.
Future<void> showManageCategoriesSheet(BuildContext context, String txType) =>
    showAppSheet<void>(
      context,
      backgroundColor: AppColors.surface,
      builder: (_) => _ManageCategoriesSheet(txType: txType),
    );

class _ManageCategoriesSheet extends StatefulWidget {
  final String txType;
  const _ManageCategoriesSheet({required this.txType});
  @override
  State<_ManageCategoriesSheet> createState() => _ManageCategoriesSheetState();
}

class _ManageCategoriesSheetState extends State<_ManageCategoriesSheet> {
  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: WalletStore.instance,
    builder: (context, _) {
      final txType = widget.txType;
      final isIncome = txType == 'income';
      final accent = isIncome ? AppColors.xpGreen : AppColors.danger;
      final defaults = isIncome
          ? CustomCategory.defaultIncome
          : CustomCategory.defaultExpense;
      final customs = WalletStore.instance.state
          .categories(txType)
          .where((c) => !c.isDefault)
          .toList();
      return SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: Column(
          children: [
            const SizedBox(height: 12),
            const SheetHandle(),
            const SizedBox(height: 20),
            _SheetHeader(
              Icons.label_rounded,
              accent,
              'Kategori ${isIncome ? 'Pemasukan' : 'Pengeluaran'}',
              'Tambah & edit kategori kustom',
              () => Navigator.pop(context),
            ),
            const SizedBox(height: 12),
            const AppDivider(thickness: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                children: [
                  const _FieldLabel('KATEGORI BAWAAN'),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final cat in defaults)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: AppColors.cardBorder,
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                cat.emoji,
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                cat.name,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.lock_outline_rounded,
                                color: AppColors.textMuted,
                                size: 10,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  _FieldLabel('KATEGORI KUSTOM (${customs.length})'),
                  const SizedBox(height: 8),
                  if (customs.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.cardBorder,
                          width: 1.2,
                        ),
                      ),
                      child: Column(
                        children: [
                          const Text('🏷️', style: TextStyle(fontSize: 28)),
                          const SizedBox(height: 8),
                          Text(
                            'Belum ada kategori kustom',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Tekan tombol di bawah untuk menambah',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (final cat in customs)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: accent.al(0.25)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: accent.al(0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                cat.emoji,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                cat.name,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            _ActionIcon(
                              Icons.edit_rounded,
                              AppColors.primary,
                              () => _showCategoryForm(context, txType, cat),
                              padding: 6,
                              size: 15,
                            ),
                            const SizedBox(width: 6),
                            _ActionIcon(
                              Icons.delete_outline_rounded,
                              AppColors.danger,
                              () => _confirmDelete(
                                context,
                                'Hapus ${cat.emoji} ${cat.name}?',
                                'Transaksi dengan kategori ini tidak akan terpengaruh.',
                                () => WalletStore.instance.deleteCategory(
                                  cat.id,
                                  txType,
                                ),
                              ),
                              padding: 6,
                              size: 15,
                            ),
                          ],
                        ),
                      ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: SafeArea(
                top: false,
                child: PrimaryButton(
                  'Tambah Kategori Kustom',
                  color: accent,
                  height: 52,
                  radius: 14,
                  fontSize: 15,
                  leading: const Icon(Icons.add_rounded),
                  onPressed: () => _showCategoryForm(context, txType, null),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

Future<void> _showCategoryForm(
  BuildContext context,
  String txType,
  CustomCategory? existing,
) => showAppSheet<void>(
  context,
  backgroundColor: AppColors.surface,
  builder: (_) => _CategoryForm(txType: txType, existing: existing),
);

class _CategoryForm extends StatefulWidget {
  final String txType;
  final CustomCategory? existing;
  const _CategoryForm({required this.txType, this.existing});
  @override
  State<_CategoryForm> createState() => _CategoryFormState();
}

class _CategoryFormState extends State<_CategoryForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late String _emoji = widget.existing?.emoji ?? '🏷️';
  bool get _isEdit => widget.existing != null;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.txType == 'income'
        ? AppColors.xpGreen
        : AppColors.danger;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? 'Ubah Kategori' : 'Kategori Baru',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(
                    Icons.close_rounded,
                    color: AppColors.textMuted,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: accent.al(0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: accent.al(0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_emoji, style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 10),
                    Text(
                      _name.text.isEmpty ? 'Nama Kategori' : _name.text,
                      style: TextStyle(
                        color: accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const _FieldLabel('NAMA KATEGORI'),
            const SizedBox(height: 8),
            AppTextField(
              controller: _name,
              hint: 'Contoh: Side Income, Arisan, Nongkrong...',
              leadingIcon: const Icon(Icons.label_outline_rounded, size: 18),
              focusColor: accent,
              radius: 12,
              onChanged: (_) => setState(() {}),
              textStyle: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 16),
            const _FieldLabel('IKON'),
            const SizedBox(height: 8),
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: CategoryEmojis.presets.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final em = CategoryEmojis.presets[i];
                  final sel = em == _emoji;
                  return GestureDetector(
                    onTap: () => setState(() => _emoji = em),
                    child: Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: sel ? accent.al(0.2) : AppColors.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: sel ? accent : AppColors.cardBorder,
                          width: sel ? 2 : 1,
                        ),
                      ),
                      child: Text(em, style: const TextStyle(fontSize: 18)),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            PrimaryButton(
              _isEdit ? 'Simpan Perubahan' : 'Tambah Kategori',
              color: accent,
              height: 52,
              radius: 14,
              fontSize: 15,
              onPressed: () {
                final n = _name.text.trim();
                if (n.isEmpty) {
                  Snack.show('Nama kategori tidak boleh kosong', isError: true);
                  return;
                }
                if (_isEdit) {
                  WalletStore.instance.updateCategory(
                    widget.existing!.copyWith(name: n, emoji: _emoji),
                  );
                } else {
                  WalletStore.instance.addCategory(n, _emoji, widget.txType);
                }
                HapticFeedback.selectionClick();
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}
