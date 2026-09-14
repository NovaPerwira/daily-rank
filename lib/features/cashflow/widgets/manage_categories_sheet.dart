import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:life_rank/core/constants/app_colors.dart';
import 'package:life_rank/core/models/custom_category_model.dart';
import 'package:life_rank/features/cashflow/providers/wallet_provider.dart';

class ManageCategoriesSheet extends StatefulWidget {
  final String txType; // 'income' or 'expense'

  const ManageCategoriesSheet({super.key, required this.txType});

  @override
  State<ManageCategoriesSheet> createState() => _ManageCategoriesSheetState();
}

class _ManageCategoriesSheetState extends State<ManageCategoriesSheet> {
  @override
  Widget build(BuildContext context) {
    final isIncome = widget.txType == 'income';
    final accentColor = isIncome ? AppColors.xpGreen : AppColors.danger;

    return Consumer<WalletProvider>(
      builder: (context, provider, _) {
        final categories = provider.getCategories(widget.txType);
        final defaults = isIncome
            ? CustomCategory.defaultIncome
            : CustomCategory.defaultExpense;
        final customs = categories.where((c) => !c.isDefault).toList();

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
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
                        color: accentColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.label_rounded,
                          color: accentColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Kategori ${isIncome ? 'Pemasukan' : 'Pengeluaran'}',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const Text(
                          'Tambah & edit kategori kustom',
                          style: TextStyle(
                              color: AppColors.textMuted, fontSize: 12),
                        ),
                      ],
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close,
                          color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              const Divider(color: AppColors.cardBorder, height: 1),

              // Content
              Flexible(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  children: [
                    // Default categories section
                    _SectionLabel(
                      text: 'KATEGORI BAWAAN',
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: defaults
                          .map((cat) => _CategoryChip(
                                category: cat,
                                accentColor: accentColor,
                                onEdit: null, // tidak bisa edit
                                onDelete: null, // tidak bisa hapus
                              ))
                          .toList(),
                    ),
                    const SizedBox(height: 20),

                    // Custom categories section
                    Row(
                      children: [
                        _SectionLabel(
                          text: 'KATEGORI KUSTOM (${customs.length})',
                          color: AppColors.textSecondary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    if (customs.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: AppColors.cardBorder,
                              style: BorderStyle.solid),
                        ),
                        child: const Center(
                          child: Column(
                            children: [
                              Text('🏷️',
                                  style: TextStyle(fontSize: 28)),
                              SizedBox(height: 8),
                              Text(
                                'Belum ada kategori kustom',
                                style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 13),
                              ),
                              Text(
                                'Tekan tombol di bawah untuk menambah',
                                style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      ...customs.map((cat) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _CategoryTile(
                              category: cat,
                              accentColor: accentColor,
                              onEdit: () => _showCategoryForm(cat),
                              onDelete: () => _confirmDelete(cat),
                            ),
                          )),

                    const SizedBox(height: 80),
                  ],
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
                    onPressed: () => _showCategoryForm(null),
                    icon: const Icon(Icons.add_rounded, color: Colors.white),
                    label: const Text(
                      'Tambah Kategori Kustom',
                      style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: accentColor,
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

  void _showCategoryForm(CustomCategory? existing) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CategoryFormSheet(
        txType: widget.txType,
        existing: existing,
      ),
    );
  }

  void _confirmDelete(CustomCategory cat) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Hapus ${cat.emoji} ${cat.name}?',
          style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700),
        ),
        content: const Text(
          'Transaksi dengan kategori ini tidak akan terpengaruh.',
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
              context
                  .read<WalletProvider>()
                  .deleteCategory(cat.id, widget.txType);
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

// ── Section Label ─────────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String text;
  final Color color;

  const _SectionLabel({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 2,
      ),
    );
  }
}

// ── Category Chip (for defaults display) ─────────────────────────────────────

class _CategoryChip extends StatelessWidget {
  final CustomCategory category;
  final Color accentColor;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _CategoryChip({
    required this.category,
    required this.accentColor,
    this.onEdit,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(category.emoji, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 6),
          Text(
            category.name,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (category.isDefault) ...[
            const SizedBox(width: 4),
            const Icon(Icons.lock_outline_rounded,
                size: 10, color: AppColors.textMuted),
          ],
        ],
      ),
    );
  }
}

// ── Category Tile (for custom, with edit/delete) ──────────────────────────────

class _CategoryTile extends StatelessWidget {
  final CustomCategory category;
  final Color accentColor;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _CategoryTile({
    required this.category,
    required this.accentColor,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: accentColor.withValues(alpha: 0.25), width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child:
                  Text(category.emoji, style: const TextStyle(fontSize: 16)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              category.name,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TileAction(
                icon: Icons.edit_rounded,
                color: AppColors.primary,
                onTap: onEdit,
              ),
              const SizedBox(width: 6),
              _TileAction(
                icon: Icons.delete_outline_rounded,
                color: AppColors.danger,
                onTap: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TileAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _TileAction(
      {required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: color, size: 15),
      ),
    );
  }
}

// ── Category Form Sheet ───────────────────────────────────────────────────────

class _CategoryFormSheet extends StatefulWidget {
  final String txType;
  final CustomCategory? existing;

  const _CategoryFormSheet({required this.txType, this.existing});

  @override
  State<_CategoryFormSheet> createState() => _CategoryFormSheetState();
}

class _CategoryFormSheetState extends State<_CategoryFormSheet> {
  final _nameCtrl = TextEditingController();
  String _selectedEmoji = '🏷️';
  bool _isSaving = false;

  bool get _isEdit => widget.existing != null;

  Color get _accentColor =>
      widget.txType == 'income' ? AppColors.xpGreen : AppColors.danger;

  @override
  void initState() {
    super.initState();
    if (widget.existing != null) {
      _nameCtrl.text = widget.existing!.name;
      _selectedEmoji = widget.existing!.emoji;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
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
            Row(
              children: [
                Text(
                  _isEdit ? 'Edit Kategori' : 'Kategori Baru',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close,
                      color: AppColors.textMuted, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Preview
            Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 20, vertical: 12),
                decoration: BoxDecoration(
                  color: _accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: _accentColor.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_selectedEmoji,
                        style: const TextStyle(fontSize: 24)),
                    const SizedBox(width: 10),
                    Text(
                      _nameCtrl.text.isEmpty ? 'Nama Kategori' : _nameCtrl.text,
                      style: TextStyle(
                        color: _accentColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Name field
            const _FieldLabel(text: 'NAMA KATEGORI'),
            const SizedBox(height: 8),
            TextField(
              controller: _nameCtrl,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(
                  color: AppColors.textPrimary, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: 'Contoh: Side Income, Arisan, Nongkrong...',
                hintStyle:
                    const TextStyle(color: AppColors.textMuted, fontSize: 13),
                filled: true,
                fillColor: AppColors.card,
                prefixIcon: const Icon(Icons.label_outline_rounded,
                    color: AppColors.textSecondary, size: 18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: _accentColor, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Emoji picker
            const _FieldLabel(text: 'IKON'),
            const SizedBox(height: 8),
            SizedBox(
              height: 46,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: CategoryEmojis.presets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (ctx, i) {
                  final em = CategoryEmojis.presets[i];
                  final isSel = em == _selectedEmoji;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedEmoji = em),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: isSel
                            ? _accentColor.withValues(alpha: 0.2)
                            : AppColors.card,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isSel ? _accentColor : AppColors.cardBorder,
                          width: isSel ? 2 : 1,
                        ),
                      ),
                      child: Center(
                          child: Text(em,
                              style: const TextStyle(fontSize: 18))),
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
                  backgroundColor: _accentColor,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                  elevation: 0,
                ),
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        _isEdit ? 'Simpan Perubahan' : 'Tambah Kategori',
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

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nama kategori tidak boleh kosong'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    final provider = context.read<WalletProvider>();

    if (_isEdit) {
      final updated = widget.existing!.copyWith(
        name: name,
        emoji: _selectedEmoji,
      );
      await provider.updateCategory(updated);
    } else {
      await provider.addCategory(
        name: name,
        emoji: _selectedEmoji,
        txType: widget.txType,
      );
    }

    if (mounted) {
      HapticFeedback.lightImpact();
      Navigator.pop(context);
    }
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;

  const _FieldLabel({required this.text});

  @override
  Widget build(BuildContext context) {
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
}
