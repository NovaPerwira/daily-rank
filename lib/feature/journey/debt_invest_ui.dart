import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../../core/services/local_stores.dart' show newId;
import '../cashflow/cashflow_logic.dart';
import 'journey.dart';
import 'journey_data.dart';
import 'journey_ui.dart';

const _allocationColors = [
  Color(0xFF26A06A),
  Color(0xFF3B82F6),
  Color(0xFFDB8A00),
  Color(0xFF8B5CF6),
  Color(0xFF94A3B8),
];

final _decimalFormatter = FilteringTextInputFormatter.allow(RegExp(r'[0-9,.]'));

// ── Shared form bits ─────────────────────────────────────────────────────────

/// Modal form sheet with title, used by every Goals-tab form.
Future<T?> showJourneyFormSheet<T>(
  BuildContext context,
  String title,
  WidgetBuilder builder,
) => showFormSheet<T>(context, title, builder: builder);

class ConfirmDeleteDialog {
  static Future<bool> show(BuildContext context, String name) => confirmDialog(
    context,
    title: 'Hapus $name?',
    message: 'Data ini akan dihapus dari perangkat.',
    confirmLabel: 'Hapus',
    destructive: true,
  );
}

// ── Debts ────────────────────────────────────────────────────────────────────

class DebtTab extends StatelessWidget {
  final JourneyData d;
  const DebtTab(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final debts = d.state.debts;
    final total = debts.fold(0.0, (a, b) => a + b.total);
    final left = debts.fold(0.0, (a, b) => a + b.remaining);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (debts.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CardTitle(
                  'Total sisa utang',
                  trailing: left <= 0 ? 'Lunas 🕊️' : null,
                  trailingColor: AppColors.xpGreen,
                ),
                const SizedBox(height: 4),
                Text(
                  money(left),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'dari ${money(total)} · ${debts.where((e) => e.paidOff).length}/${debts.length} lunas',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(height: 10),
                AppProgressBar(
                  progress: total > 0 ? 1 - left / total : 1,
                  height: 8,
                  color: AppColors.xpGreen,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        PrimaryButton(
          'Tambah utang',
          leading: const Icon(Icons.add_rounded),
          onPressed: () => _showDebtSheet(context),
        ),
        const SizedBox(height: 12),
        if (debts.isEmpty)
          Text(
            'Catat kartu kredit, paylater, pinjaman, atau utang pribadi. Lihat jalurnya turun sampai Rp0 — dan raih achievement Debt Free.',
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        for (final debt in debts) ...[
          _DebtCard(debt),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _DebtCard extends StatelessWidget {
  final Debt debt;
  const _DebtCard(this.debt);

  @override
  Widget build(BuildContext context) {
    final detail = [
      if (debt.interest > 0) 'Bunga ${debt.interest.toStringAsFixed(1)}%/th',
      if (debt.monthlyPayment > 0)
        'Cicilan ${formatIdrCompact(debt.monthlyPayment)}',
      if (debt.dueDay != null) 'Jatuh tempo tgl ${debt.dueDay}',
    ].join(' · ');
    var steps = <double>[];
    for (final v in [...debt.history.map((e) => e.$2), 0.0]) {
      if (!steps.contains(v)) steps.add(v);
    }
    if (steps.length > 5) steps = steps.sublist(steps.length - 5);
    final m = debt.monthsLeft;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      debt.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      detail.isEmpty ? 'Tanpa detail cicilan' : detail,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Hapus',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.textMuted,
                ),
                onPressed: () async {
                  if (await ConfirmDeleteDialog.show(context, debt.name))
                    JourneyStore.deleteDebt(debt.id);
                },
              ),
            ],
          ),
          const SizedBox(height: 6),
          // Payoff path: Rp8M → Rp5.4M → Rp3M → Rp0
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                Text(
                  formatIdrCompact(steps[i]),
                  style: TextStyle(
                    fontSize: 12,
                    color: steps[i] == debt.remaining
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
                    fontWeight: steps[i] == debt.remaining
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
                if (i < steps.length - 1)
                  Text(
                    '  →  ',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          AppProgressBar(
            progress: debt.progress,
            height: 8,
            color: AppColors.xpGreen,
          ),
          const SizedBox(height: 6),
          Text(
            m == 0
                ? 'Lunas 🕊️'
                : m == null
                ? (debt.monthlyPayment > 0
                      ? 'Cicilan belum menutup bunga — pertimbangkan menaikkan pembayaran'
                      : 'Isi cicilan per bulan untuk estimasi lunas')
                : 'Estimasi lunas ±$m bulan lagi',
            style: TextStyle(
              color: m == null && debt.monthlyPayment > 0
                  ? AppColors.warning
                  : AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          if (!debt.paidOff) ...[
            const SizedBox(height: 10),
            TonalButton(
              'Catat pembayaran',
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _PayDebtDialog(debt),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> _showDebtSheet(BuildContext context) =>
    showJourneyFormSheet<void>(context, 'Utang baru', (_) => const _DebtForm());

class _DebtForm extends StatefulWidget {
  const _DebtForm();
  @override
  State<_DebtForm> createState() => _DebtFormState();
}

class _DebtFormState extends State<_DebtForm> {
  String _name = '', _total = '', _remaining = '', _monthly = '';
  final _interest = TextEditingController();
  final _due = TextEditingController();

  @override
  void dispose() {
    _interest.dispose();
    _due.dispose();
    super.dispose();
  }

  void _save() {
    final t = double.tryParse(_total) ?? 0.0;
    final r = double.tryParse(_remaining) ?? t;
    if (_name.trim().isEmpty || t <= 0) {
      Snack.show('Isi nama dan total utang', isError: true);
      return;
    }
    JourneyStore.newDebt(
      _name.trim(),
      t,
      r.clamp(0.0, t),
      (double.tryParse(_interest.text.replaceAll(',', '.')) ?? 0.0).clamp(
        0.0,
        200.0,
      ),
      double.tryParse(_monthly) ?? 0.0,
      int.tryParse(_due.text)?.clamp(1, 31),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppTextField(
        label: 'Nama',
        hint: 'Kartu kredit, PayLater, KTA…',
        maxLength: 40,
        onChanged: (v) => _name = v,
      ),
      const SizedBox(height: 10),
      MoneyInput(
        value: _total,
        label: 'Total utang',
        onChanged: (v) => _total = v,
        action: TextInputAction.next,
      ),
      const SizedBox(height: 10),
      MoneyInput(
        value: _remaining,
        label: 'Sisa utang (kosongkan = total)',
        onChanged: (v) => _remaining = v,
        action: TextInputAction.next,
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: AppTextField(
              controller: _interest,
              label: 'Bunga %/th',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [_decimalFormatter],
              maxLength: 5,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppTextField(
              controller: _due,
              label: 'Tgl jatuh tempo',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 2,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      MoneyInput(
        value: _monthly,
        label: 'Cicilan per bulan',
        onChanged: (v) => _monthly = v,
      ),
      const SizedBox(height: 16),
      PrimaryButton('Simpan utang', onPressed: _save),
    ],
  );
}

/// Paying a debt lowers the debt; the money also has to leave cash, or net worth would rise from nothing.
/// The expense is recorded by default and can be unticked when the user already logged the installment.
class _PayDebtDialog extends StatefulWidget {
  final Debt debt;
  const _PayDebtDialog(this.debt);
  @override
  State<_PayDebtDialog> createState() => _PayDebtDialogState();
}

class _PayDebtDialogState extends State<_PayDebtDialog> {
  String _amount = '';
  bool _record = true;
  bool _busy = false;

  Debt get debt => widget.debt;
  double get _value => double.tryParse(_amount) ?? 0.0;
  double get _pay => math.min(_value, debt.remaining);

  Future<void> _confirm() async {
    if (_pay <= 0 || _busy) return;
    setState(() => _busy = true);
    final pay = _pay;
    JourneyStore.payDebt(debt, pay);
    final user = AuthStore.current.userId;
    var recorded = !_record || user == null;
    if (!recorded) {
      try {
        await TransactionComposer.record(
          TransactionComposer.compose(
            userId: user,
            type: 'expense',
            amount: pay.roundToDouble(),
            date: Dates.today(),
            category: 'Cicilan',
            note: 'Bayar ${debt.name}',
          ),
          0,
        );
        recorded = true;
      } catch (_) {}
    }
    if (!recorded) {
      Snack.show(
        'Pembayaran tercatat, tapi pengeluarannya belum tersimpan. Catat manual di Transaksi.',
        isError: true,
      );
    } else if (debt.remaining - pay <= 0) {
      Snack.show('🕊️ ${debt.name} lunas!');
    } else {
      Snack.show('Pembayaran ${formatIdrCompact(pay)} tercatat');
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: AppColors.card,
    title: Text(
      'Bayar ${debt.name}',
      style: TextStyle(color: AppColors.textPrimary),
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sisa ${money(debt.remaining)}',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          MoneyInput(
            value: _amount,
            label: 'Jumlah bayar',
            onChanged: (v) => setState(() => _amount = v),
          ),
          if (_value > debt.remaining)
            Text(
              'Dibayar sesuai sisa utang: ${money(debt.remaining)}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          const SizedBox(height: 10),
          ChoiceCard(
            'Catat juga sebagai pengeluaran',
            selected: _record,
            onTap: () => setState(() => _record = !_record),
            multi: true,
            emoji: '🧾',
            description:
                'Kategori Cicilan, supaya saldo Kas ikut berkurang. Hapus centang kalau sudah kamu catat sendiri.',
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.pop(context),
        child: Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
      ),
      TextButton(
        onPressed: _pay > 0 && !_busy ? _confirm : null,
        child: Text(
          'Bayar',
          style: TextStyle(
            color: _pay > 0 ? AppColors.primary : AppColors.textMuted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

// ── Investments ──────────────────────────────────────────────────────────────

String _trimNum(double v) {
  if (v % 1.0 == 0.0) return v.toInt().toString();
  var s = v.toStringAsFixed(4);
  s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  return s;
}

class InvestTab extends StatelessWidget {
  final JourneyData d;
  const InvestTab(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    final holdings = d.state.holdings;
    final value = holdings.fold(0.0, (a, h) => a + h.value);
    final cost = holdings.fold(0.0, (a, h) => a + h.cost);
    final profit = value - cost;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pelacakan saja — bukan broker dan bukan rekomendasi investasi.',
          style: TextStyle(color: AppColors.textMuted, fontSize: 11),
        ),
        const SizedBox(height: 10),
        if (holdings.isNotEmpty) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CardTitle('Nilai portofolio'),
                const SizedBox(height: 4),
                Text(
                  money(value),
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${profit >= 0 ? '+' : '−'}${money(profit.abs())} (${cost > 0 ? (profit / cost * 100).toStringAsFixed(1) : '0'}%)',
                  style: TextStyle(
                    color: profit >= 0 ? AppColors.xpGreen : AppColors.danger,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                _AllocationDonut(holdings),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        PrimaryButton(
          'Tambah aset',
          leading: const Icon(Icons.add_rounded),
          onPressed: () => _showHoldingSheet(context, null),
        ),
        const SizedBox(height: 12),
        for (final h in holdings) ...[
          AppCard(
            onTap: () => _showHoldingSheet(context, h),
            child: Row(
              children: [
                Text(h.type.emoji, style: const TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        h.name,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${_trimNum(h.quantity)} × avg ${money(h.avgPrice)}',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      money(h.value),
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      '${h.profit >= 0 ? '+' : ''}${h.profitPct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: h.profit >= 0
                            ? AppColors.xpGreen
                            : AppColors.danger,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _AllocationDonut extends StatelessWidget {
  final List<Holding> holdings;
  const _AllocationDonut(this.holdings);

  @override
  Widget build(BuildContext context) {
    final map = <AssetType, double>{};
    for (final h in holdings) {
      map[h.type] = (map[h.type] ?? 0) + h.value;
    }
    final byType = map.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = byType.fold(0.0, (a, e) => a + e.value);
    if (total <= 0) return const SizedBox.shrink();
    return Row(
      children: [
        SizedBox(
          width: 84,
          height: 84,
          child: CustomPaint(
            painter: _DonutPainter([
              for (final e in byType) e.value / total,
            ], AppColors.fill),
          ),
        ),
        const SizedBox(width: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < byType.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: _allocationColors[i % _allocationColors.length],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${byType[i].key.label} ${(byType[i].value / total * 100).toInt()}%',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<double> fractions;
  final Color track;
  _DonutPainter(this.fractions, this.track);

  @override
  void paint(Canvas canvas, Size size) {
    const w = 14.0;
    final rect = Rect.fromLTWH(w / 2, w / 2, size.width - w, size.height - w);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w;
    canvas.drawArc(rect, 0, math.pi * 2, false, p..color = track);
    var start = -math.pi / 2;
    for (var i = 0; i < fractions.length; i++) {
      final sweep = fractions[i] * math.pi * 2;
      final gap = 1.5 * math.pi / 180;
      canvas.drawArc(
        rect,
        start,
        math.max(0.0, sweep - gap),
        false,
        p..color = _allocationColors[i % _allocationColors.length],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.fractions != fractions || old.track != track;
}

Future<void> _showHoldingSheet(BuildContext context, Holding? existing) =>
    showJourneyFormSheet<void>(
      context,
      existing == null ? 'Aset baru' : 'Ubah ${existing.name}',
      (_) => _HoldingForm(existing),
    );

class _HoldingForm extends StatefulWidget {
  final Holding? existing;
  const _HoldingForm(this.existing);
  @override
  State<_HoldingForm> createState() => _HoldingFormState();
}

class _HoldingFormState extends State<_HoldingForm> {
  late String _name = widget.existing?.name ?? '';
  late AssetType _type = widget.existing?.type ?? AssetType.stock;
  late final _qty = TextEditingController(
    text: widget.existing == null ? '' : _trimNum(widget.existing!.quantity),
  );
  late String _avg = widget.existing?.avgPrice.toInt().toString() ?? '';
  late String _current = widget.existing?.currentPrice.toInt().toString() ?? '';

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  void _save() {
    final q = double.tryParse(_qty.text.replaceAll(',', '.')) ?? 0.0;
    final a = double.tryParse(_avg) ?? 0.0;
    final c = double.tryParse(_current) ?? a;
    if (_name.trim().isEmpty || q <= 0 || a <= 0) {
      Snack.show('Isi nama, jumlah, dan harga rata-rata', isError: true);
      return;
    }
    JourneyStore.upsertHolding(
      Holding(
        id: widget.existing?.id ?? newId(),
        name: _name.trim(),
        type: _type,
        quantity: q,
        avgPrice: a,
        currentPrice: c,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ChipRow<AssetType>(
          options: AssetType.values,
          selected: _type,
          label: (t) => '${t.emoji} ${t.label}',
          onSelect: (t) => setState(() => _type = t),
        ),
      ),
      const SizedBox(height: 10),
      AppTextField(
        initialValue: _name,
        label: 'Nama aset',
        hint: 'BBCA, BTC, Emas Antam…',
        maxLength: 30,
        onChanged: (v) => _name = v,
      ),
      const SizedBox(height: 10),
      AppTextField(
        controller: _qty,
        label: 'Jumlah (lembar / unit / gram)',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [_decimalFormatter],
        maxLength: 14,
      ),
      const SizedBox(height: 10),
      MoneyInput(
        value: _avg,
        label: 'Harga rata-rata per unit',
        onChanged: (v) => _avg = v,
        action: TextInputAction.next,
      ),
      const SizedBox(height: 10),
      MoneyInput(
        value: _current,
        label: 'Harga sekarang per unit',
        onChanged: (v) => _current = v,
      ),
      const SizedBox(height: 16),
      PrimaryButton('Simpan', onPressed: _save),
      if (widget.existing != null)
        Center(
          child: TextButton(
            onPressed: () async {
              final e = widget.existing!;
              if (await ConfirmDeleteDialog.show(context, e.name)) {
                JourneyStore.deleteHolding(e.id);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: Text(
              'Hapus aset',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ),
    ],
  );
}
