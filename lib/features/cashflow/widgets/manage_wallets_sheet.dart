import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:life_rank/core/constants/app_colors.dart';
import 'package:life_rank/core/models/wallet_pocket_model.dart';
import 'package:life_rank/features/cashflow/providers/wallet_provider.dart';

class ManageWalletsSheet extends StatefulWidget {
  const ManageWalletsSheet({super.key});

  @override
  State<ManageWalletsSheet> createState() => _ManageWalletsSheetState();
}

class _ManageWalletsSheetState extends State<ManageWalletsSheet> {
  final _formatter = NumberFormat('#,###', 'id_ID');

  @override
  Widget build(BuildContext context) {
    return Consumer<WalletProvider>(
      builder: (context, provider, _) {
        final pockets = provider.pockets;
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Handle bar
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.cardBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.account_balance_wallet_rounded,
                          color: AppColors.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kantong Uang',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          'Kelola rekening & dompet kamu',
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Divider(color: AppColors.cardBorder, height: 1),

              // List
              Flexible(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: pockets.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final pocket = pockets[i];
                    return _PocketTile(
                      pocket: pocket,
                      formatter: _formatter,
                      onEdit: () => _showEditSheet(pocket),
                      onDelete: pocket.id == 'cash'
                          ? null
                          : () => _confirmDelete(pocket),
                    );
                  },
                ),
              ),

              // Add button
              Padding(
                padding: EdgeInsets.fromLTRB(
                    16, 0, 16, 16 + MediaQuery.of(context).viewPadding.bottom),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: () => _showAddSheet(),
                    icon: const Icon(Icons.add_rounded, color: Colors.white),
                    label: const Text(
                      'Tambah Kantong Baru',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAddSheet([WalletPocket? existing]) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _WalletFormSheet(existing: existing),
    ).then((_) => setState(() {}));
  }

  void _showEditSheet(WalletPocket pocket) {
    _showAddSheet(pocket);
  }

  void _confirmDelete(WalletPocket pocket) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Hapus ${pocket.emoji} ${pocket.name}?',
          style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Histori transaksi yang ditag ke kantong ini tidak akan ikut terhapus.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal',
                style: TextStyle(color: AppColors.textSecondary)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              context.read<WalletProvider>().deletePocket(pocket.id);
              HapticFeedback.mediumImpact();
            },
            child: const Text('Hapus',
                style: TextStyle(
                    color: AppColors.danger, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ── Pocket Tile ───────────────────────────────────────────────────────────────

class _PocketTile extends StatelessWidget {
  final WalletPocket pocket;
  final NumberFormat formatter;
  final VoidCallback onEdit;
  final VoidCallback? onDelete;

  const _PocketTile({
    required this.pocket,
    required this.formatter,
    required this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: pocket.color.withValues(alpha: 0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          // Emoji circle
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: pocket.color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Text(pocket.emoji, style: const TextStyle(fontSize: 20)),
            ),
          ),
          const SizedBox(width: 14),

          // Info
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pocket.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Saldo awal: Rp ${formatter.format(pocket.initialBalance.round())}',
                  style: const TextStyle(
                      color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),

          // Action buttons
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ActionIcon(
                icon: Icons.edit_rounded,
                color: AppColors.primary,
                onTap: onEdit,
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 4),
                _ActionIcon(
                  icon: Icons.delete_outline_rounded,
                  color: AppColors.danger,
                  onTap: onDelete!,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ActionIcon(
      {required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 16),
      ),
    );
  }
}

// ── Form Sheet ────────────────────────────────────────────────────────────────

class _WalletFormSheet extends StatefulWidget {
  final WalletPocket? existing;

  const _WalletFormSheet({this.existing});

  @override
  State<_WalletFormSheet> createState() => _WalletFormSheetState();
}

class _WalletFormSheetState extends State<_WalletFormSheet> {
  final _nameCtrl = TextEditingController();
  final _balanceCtrl = TextEditingController();
  String _selectedEmoji = '🏦';
  Color _selectedColor = WalletColors.presets[0];
  bool _isSaving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _nameCtrl.text = widget.existing!.name;
      _balanceCtrl.text = widget.existing!.initialBalance.toStringAsFixed(0);
      _selectedEmoji = widget.existing!.emoji;
      _selectedColor = widget.existing!.color;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _balanceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Text(
                  _isEdit ? 'Edit Kantong' : 'Kantong Baru',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: AppColors.textMuted, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Preview card
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      _selectedColor.withValues(alpha: 0.3),
                      _selectedColor.withValues(alpha: 0.1),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: _selectedColor.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_selectedEmoji,
                        style: const TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _nameCtrl.text.isEmpty
                              ? 'Nama Kantong'
                              : _nameCtrl.text,
                          style: TextStyle(
                            color: _selectedColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const Text('Saldo Awal',
                            style: TextStyle(
                                color: AppColors.textMuted, fontSize: 11)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Name field
            _buildLabel('NAMA KANTONG'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _nameCtrl,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              onChanged: (_) => setState(() {}),
              decoration: _inputDec(
                hint: 'Contoh: BCA, SeaBank, Dompet...',
                icon: Icons.account_balance_wallet_rounded,
              ),
            ),
            const SizedBox(height: 16),

            // Balance field
            _buildLabel('SALDO AWAL (Rp)'),
            const SizedBox(height: 8),
            TextFormField(
              controller: _balanceCtrl,
              keyboardType: TextInputType.number,
              style: TextStyle(
                  color: _selectedColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 18),
              decoration: _inputDec(
                hint: '0',
                icon: Icons.payments_rounded,
                prefix: 'Rp ',
              ),
            ),
            const SizedBox(height: 16),

            // Emoji picker
            _buildLabel('IKON'),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: WalletEmojis.presets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final em = WalletEmojis.presets[i];
                  final isSel = em == _selectedEmoji;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedEmoji = em),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isSel
                            ? _selectedColor.withValues(alpha: 0.2)
                            : AppColors.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSel ? _selectedColor : AppColors.cardBorder,
                          width: isSel ? 2 : 1,
                        ),
                      ),
                      child: Center(
                          child: Text(em,
                              style: const TextStyle(fontSize: 20))),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // Color picker
            _buildLabel('WARNA'),
            const SizedBox(height: 8),
            SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: WalletColors.presets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final col = WalletColors.presets[i];
                  final isSel = col.toARGB32() == _selectedColor.toARGB32();
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = col),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: col,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSel ? Colors.white : Colors.transparent,
                          width: 2.5,
                        ),
                        boxShadow: isSel
                            ? [
                                BoxShadow(
                                    color: col.withValues(alpha: 0.5),
                                    blurRadius: 8,
                                    spreadRadius: 1)
                              ]
                            : null,
                      ),
                      child: isSel
                          ? const Icon(Icons.check_rounded,
                              color: Colors.white, size: 16)
                          : null,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),

            // Save button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _selectedColor,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child:
                            CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        _isEdit ? 'Simpan Perubahan' : 'Buat Kantong',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 2,
      ),
    );
  }

  InputDecoration _inputDec({
    required String hint,
    required IconData icon,
    String? prefix,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
      filled: true,
      fillColor: AppColors.card,
      prefixText: prefix,
      prefixStyle: TextStyle(
          color: _selectedColor.withValues(alpha: 0.8),
          fontWeight: FontWeight.w700,
          fontSize: 18),
      prefixIcon: prefix == null
          ? Icon(icon, color: AppColors.textSecondary, size: 18)
          : null,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: _selectedColor, width: 1.5),
      ),
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama kantong tidak boleh kosong'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final raw = _balanceCtrl.text.replaceAll(RegExp(r'[^0-9]'), '');
    final balance = double.tryParse(raw) ?? 0;

    setState(() => _isSaving = true);

    final provider = context.read<WalletProvider>();

    if (_isEdit) {
      final updated = widget.existing!.copyWith(
        name: name,
        emoji: _selectedEmoji,
        color: _selectedColor,
        initialBalance: balance,
      );
      await provider.updatePocket(updated);
    } else {
      await provider.addPocket(
        name: name,
        emoji: _selectedEmoji,
        colorValue: _selectedColor.toARGB32(),
        initialBalance: balance,
      );
    }

    if (mounted) {
      HapticFeedback.lightImpact();
      Navigator.pop(context);
    }
  }
}
