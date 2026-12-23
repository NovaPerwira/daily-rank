import 'package:flutter/material.dart';

import '../../../core/model/models.dart';
import '../../../core/nav/nav.dart';
import '../../../core/services/receipt_parser_service.dart';
import '../../../core/ui/choices.dart';
import '../../../core/ui/components.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/util/format.dart';

const _receiptCategories = [
  'Makanan',
  'Transport',
  'Belanja',
  'Kesehatan',
  'Hiburan',
  'Tagihan',
  'Cicilan',
  'Dana Darurat',
];

Color chargeColor(String? tag) => switch (tag) {
  'Pajak' => AppColors.orange,
  'Service' => AppColors.blue,
  _ => AppColors.financial,
};

typedef ReceiptSaveCallback =
    void Function(
      List<ReceiptItem> items,
      String category,
      DateTime date,
      String merchant,
      double amount,
    );

/// Lists items found on a scanned receipt; the user can (un)check, edit and delete lines,
/// confirm the total, category, date and merchant, then save everything as one receipt group.
Future<void> showReceiptItemsSheet(
  BuildContext context, {
  required ReceiptParseResult parseResult,
  required DateTime transactionDate,
  required VoidCallback onRetake,
  required ReceiptSaveCallback onSave,
}) => showAppSheet<void>(
  context,
  backgroundColor: AppColors.surface,
  builder: (ctx) => _ReceiptItemsSheet(
    parseResult: parseResult,
    transactionDate: transactionDate,
    onRetake: onRetake,
    onSave: onSave,
  ),
);

class _ReceiptItemsSheet extends StatefulWidget {
  final ReceiptParseResult parseResult;
  final DateTime transactionDate;
  final VoidCallback onRetake;
  final ReceiptSaveCallback onSave;
  const _ReceiptItemsSheet({
    required this.parseResult,
    required this.transactionDate,
    required this.onRetake,
    required this.onSave,
  });

  @override
  State<_ReceiptItemsSheet> createState() => _ReceiptItemsSheetState();
}

class _ReceiptItemsSheetState extends State<_ReceiptItemsSheet> {
  late final List<ReceiptItem> _items = [...widget.parseResult.items];
  late final List<bool> _checked = List.filled(
    widget.parseResult.items.length,
    true,
    growable: true,
  );
  late String _category = widget.parseResult.suggestedCategory;
  late String _merchant =
      (widget.parseResult.merchant?.trim().isNotEmpty ?? false)
      ? widget.parseResult.merchant!.trim()
      : 'Struk Belanja';
  late DateTime _date =
      widget.parseResult.transactionDate ?? widget.transactionDate;
  late String _amount =
      (widget.parseResult.grandTotal ??
              widget.parseResult.items.fold<double>(
                0.0,
                (a, i) => a + i.effectiveTotal,
              ))
          .round()
          .toString();

  int get _selectedCount => _checked.where((c) => c).length;
  double get _selectedTotal {
    var t = 0.0;
    for (var i = 0; i < _items.length; i++) {
      if (_checked[i]) t += _items[i].effectiveTotal;
    }
    return t;
  }

  Future<void> _editItem(int index) async {
    final item = _items[index];
    final name = TextEditingController(text: item.name);
    var price = item.effectiveTotal.round().toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: AppColors.card,
          title: Text(
            'Ubah item',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppTextField(
                controller: name,
                label: 'Nama Item',
                leadingIcon: const Icon(Icons.label_outline_rounded),
                containerColor: AppColors.surface,
              ),
              const SizedBox(height: 12),
              MoneyInput(
                value: price,
                onChanged: (v) => setS(() => price = v),
                label: 'Harga (Rp)',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Batal',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                'Simpan',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      final p = double.tryParse(price) ?? item.effectiveTotal;
      setState(
        () => _items[index] = item.copyWith(
          name: name.text.trim().isEmpty ? item.name : name.text.trim(),
          total: p,
          unitPrice: p,
        ),
      );
    }
    name.dispose();
  }

  Future<void> _editMerchant() async {
    final c = TextEditingController(text: _merchant);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(
          'Nama Toko / Tempat',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: AppTextField(
          controller: c,
          label: 'Nama Toko',
          leadingIcon: const Icon(Icons.storefront_rounded),
          containerColor: AppColors.surface,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Batal',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Simpan',
              style: TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (ok == true && c.text.trim().isNotEmpty)
      setState(() => _merchant = c.text.trim());
    c.dispose();
  }

  Future<void> _pickCategory() async {
    final picked = await showAppSheet<String>(
      context,
      isScrollControlled: false,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pilih Kategori',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in _receiptCategories)
                    GestureDetector(
                      onTap: () => Navigator.pop(ctx, c),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: c == _category
                              ? AppColors.primary.al(0.2)
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: c == _category
                                ? AppColors.primary
                                : AppColors.cardBorder,
                          ),
                        ),
                        child: Text(
                          c,
                          style: TextStyle(
                            color: c == _category
                                ? AppColors.primary
                                : AppColors.textSecondary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _category = picked);
  }

  void _showText() {
    showAppSheet<void>(
      context,
      backgroundColor: AppColors.surface,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: SelectableText(
            widget.parseResult.detectedText ?? '',
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pr = widget.parseResult;
    final h =
        MediaQuery.of(context).size.height * (_items.length > 3 ? 0.88 : 0.72);
    return SizedBox(
      height: h,
      child: Column(
        children: [
          const SizedBox(height: 12),
          const SheetHandle(width: 40),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.al(0.15),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.receipt_long_rounded,
                    color: AppColors.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: _editMerchant,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                _merchant,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.edit_outlined,
                              color: AppColors.primary,
                              size: 14,
                            ),
                          ],
                        ),
                        Text(
                          '${_items.length} item ditemukan • Ketuk ubah toko',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    final v = _selectedCount < _items.length;
                    for (var i = 0; i < _checked.length; i++) {
                      _checked[i] = v;
                    }
                  }),
                  child: Text(
                    _selectedCount == _items.length
                        ? 'Batal Semua'
                        : 'Pilih Semua',
                    style: TextStyle(
                      color: AppColors.primary,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const AppDivider(thickness: 1),
          if (pr.needsConfirmation || pr.totalCandidates.length > 1)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.al(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.warning.al(0.35)),
              ),
              child: Text(
                pr.totalCandidates.length > 1
                    ? 'Several totals were detected. Please confirm the amount.'
                    : 'Some details are unclear. Please check the amount and fields below.',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ),
          Expanded(
            child: _items.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.search_off_rounded,
                          color: AppColors.textMuted,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Tidak ada item terdeteksi',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Coba foto ulang dengan pencahayaan lebih baik',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: _items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, i) => Appear(
                      key: ObjectKey(_items[i]),
                      delayMs: i * 40,
                      durationMs: 250,
                      slideX: 0.1,
                      child: _ItemTile(
                        item: _items[i],
                        checked: _checked[i],
                        onToggle: (v) => setState(() => _checked[i] = v),
                        onEdit: () => _editItem(i),
                        onDelete: () => setState(() {
                          _items.removeAt(i);
                          _checked.removeAt(i);
                        }),
                      ),
                    ),
                  ),
          ),
          const AppDivider(thickness: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                16 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  MoneyInput(
                    value: _amount,
                    onChanged: (v) => setState(() => _amount = v),
                    label: pr.hasAmount
                        ? 'Receipt total'
                        : 'Receipt total — confirmation required',
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _FooterDropdown(
                          Icons.label_outline_rounded,
                          _category,
                          AppColors.financial,
                          _pickCategory,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _FooterDropdown(
                          Icons.calendar_today_rounded,
                          Dates.id(_date, 'dd MMM yyyy'),
                          AppColors.career,
                          () async {
                            final d = await pickAppDate(context, _date);
                            if (d != null) setState(() => _date = d);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.cardBorder,
                              width: 1.2,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$_selectedCount item dipilih',
                                style: TextStyle(
                                  color: AppColors.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                _items.isEmpty
                                    ? 'Tanpa rincian item'
                                    : rupiah(_selectedTotal),
                                style: TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: PrimaryButton(
                          'Confirm & save',
                          height: 52,
                          radius: 14,
                          fontSize: 13,
                          leading: const Icon(Icons.save_rounded, size: 18),
                          onPressed: () {
                            final amount = double.tryParse(_amount) ?? 0.0;
                            if (amount <= 0) {
                              Snack.show(
                                'Cek dulu total struk sebelum menyimpan.',
                              );
                              return;
                            }
                            final selected = [
                              for (var i = 0; i < _items.length; i++)
                                if (_checked[i]) _items[i],
                            ];
                            Navigator.pop(context);
                            widget.onSave(
                              selected,
                              _category,
                              _date,
                              _merchant,
                              amount,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(context);
                          widget.onRetake();
                        },
                        icon: Icon(
                          Icons.refresh_rounded,
                          color: AppColors.primary,
                          size: 16,
                        ),
                        label: Text(
                          'Retake / reselect',
                          style: TextStyle(color: AppColors.primary),
                        ),
                      ),
                      if (pr.detectedText?.trim().isNotEmpty ?? false)
                        TextButton(
                          onPressed: _showText,
                          child: Text(
                            'Teks terdeteksi',
                            style: TextStyle(color: AppColors.primary),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemTile extends StatelessWidget {
  final ReceiptItem item;
  final bool checked;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ItemTile({
    required this.item,
    required this.checked,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(20);
    final tag = item.chargeTag;
    return InkWell(
      borderRadius: r,
      onTap: () => onToggle(!checked),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: checked ? AppColors.card : AppColors.card.al(0.5),
          borderRadius: r,
          border: Border.all(
            color: checked
                ? AppColors.primary.al(0.3)
                : AppColors.cardBorder.al(0.4),
          ),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: checked,
                onChanged: (v) => onToggle(v ?? false),
                activeColor: AppColors.primary,
                side: BorderSide(color: AppColors.textMuted, width: 1.5),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (tag != null)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: chargeColor(tag).al(0.15),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: chargeColor(tag).al(0.4)),
                          ),
                          child: Text(
                            tag,
                            style: TextStyle(
                              color: chargeColor(tag),
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      Flexible(
                        child: Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: checked
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (item.qty > 1)
                    Text(
                      '${item.qty}x  ×  ${rupiah(item.unitPrice)}',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              rupiah(item.effectiveTotal),
              style: TextStyle(
                color: checked ? AppColors.danger : AppColors.textMuted,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            PopupMenuButton<String>(
              color: AppColors.card,
              icon: Icon(
                Icons.more_vert_rounded,
                color: AppColors.textMuted,
                size: 18,
              ),
              onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(
                    'Ubah',
                    style: TextStyle(color: AppColors.textPrimary),
                  ),
                ),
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
    );
  }
}

class _FooterDropdown extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _FooterDropdown(this.icon, this.label, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.al(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.al(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 15),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Icon(Icons.arrow_drop_down_rounded, color: color, size: 18),
        ],
      ),
    ),
  );
}
