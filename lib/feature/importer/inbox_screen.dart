import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/nav/profile_button.dart';
import '../../core/ui/components.dart';
import '../../core/ui/subnav.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../cashflow/cashflow_logic.dart';
import '../journey/journey.dart';
import 'classifier.dart';
import 'import_engine.dart';
import 'import_screen.dart';
import 'import_store.dart';
import 'inbox.dart';
import 'inbox_commit.dart';

enum _InboxFilter {
  waiting('Menunggu'),
  incomplete('Perlu dilengkapi'),
  postponed('Ditunda'),
  duplicate('Mungkin duplikat');

  final String label;
  const _InboxFilter(this.label);
}

bool _inFilter(_InboxFilter f, InboxItem i) => switch (f) {
  _InboxFilter.waiting => i.status == InboxStatus.pending,
  _InboxFilter.incomplete =>
    i.status != InboxStatus.discarded && !i.tx.importable,
  _InboxFilter.postponed => i.status == InboxStatus.postponed,
  _InboxFilter.duplicate => i.tx.duplicateOf != null,
};

/// Transaction Inbox: extracted rows that are not transactions yet. Import, postpone, edit or
/// explicitly discard — in bulk. [stepSize] shows a small batch at a time (Catch-up Mode).
class InboxScreen extends StatefulWidget {
  final int? stepSize;
  const InboxScreen({super.key, this.stepSize});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  bool _loading = true;
  _InboxFilter _filter = _InboxFilter.waiting;
  Set<String> _selected = {};
  bool _busy = false;
  int _reviewed = 0;
  int? _startCount;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    WalletStore.instance.load();
    await InboxStore.instance.load(force: true);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _startCount = InboxStore.instance.items
          .where((i) => i.status == InboxStatus.pending)
          .length;
    });
  }

  List<ImportedTx> _list(List<InboxItem> all) {
    final l = all.where((i) => _inFilter(_filter, i)).map((i) => i.tx).toList()
      ..sort(
        (a, b) => (b.date ?? DateTime(1)).compareTo(a.date ?? DateTime(1)),
      );
    return widget.stepSize == null ? l : l.take(widget.stepSize!).toList();
  }

  List<String> get _categories {
    final w = WalletStore.instance.state;
    return {
      ...w.expenseCategories.map((c) => c.name),
      ...w.incomeCategories.map((c) => c.name),
    }.toList();
  }

  Future<void> _importSelected(List<ImportedTx> list) async {
    final uid = AuthStore.current.userId;
    if (uid == null) return;
    final chosen = list
        .where((t) => _selected.contains(t.id) && t.importable)
        .toList();
    if (chosen.isEmpty) {
      Snack.show(
        'Lengkapi tanggal, nominal & jenis dulu (ketuk baris untuk mengedit)',
      );
      return;
    }
    setState(() => _busy = true);
    try {
      await commitInboxItems(chosen, uid);
      _reviewed += chosen.length;
      // Reviewing records is meaningful work: XP once per day for clearing the inbox in steps.
      final today = Dates.iso(Dates.today());
      if (await JourneyStore.claim('inbox:$today:${_reviewed ~/ 10}', 25)) {
        Snack.show('📥 ${chosen.length} transaksi dicatat · +25 XP Kebiasaan');
      } else {
        Snack.show('📥 ${chosen.length} transaksi dicatat');
      }
      _selected = {};
    } catch (e) {
      Snack.show(
        'Gagal mengimpor. ${friendlyError(e)}. Data tetap aman di Inbox.',
        isError: true,
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _bulkCategory(List<ImportedTx> list) async {
    final cats = _categories;
    final c = await showFormSheet<String>(
      context,
      'Kategori untuk ${_selected.length} transaksi',
      builder: (ctx) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in cats)
            SizedBox(
              width: 110,
              child: TonalButton(c, onPressed: () => Navigator.pop(ctx, c)),
            ),
        ],
      ),
    );
    if (c == null) return;
    for (final t in list.where(
      (t) => _selected.contains(t.id) && t.kind == TxKind.expense,
    )) {
      await InboxStore.instance.update(
        t.copyWith(
          category: c,
          reasons: [
            ...t.reasons.where((r) => r != 'Kategori belum jelas'),
            editedReason,
          ],
        ),
      );
      await ImportStore.rememberCategory(t.description, c);
    }
  }

  /// A row that can be accepted without a second look: complete, not a possible duplicate, nothing to ask.
  bool _sure(ImportedTx t) =>
      t.importable && t.duplicateOf == null && !t.needsReview;

  Future<void> _edit(ImportedTx t) async {
    final updated = await showImportEditSheet(context, t, _categories);
    if (updated == null) return;
    await InboxStore.instance.update(updated.copyWith(include: false));
    if (updated.importable && mounted)
      setState(() => _selected = {..._selected, updated.id});
  }

  Future<void> _discard() async {
    final ok = await confirmDialog(
      context,
      title: 'Buang ${_selected.length} baris?',
      message: 'Baris ini tidak akan dicatat. Pilih "Tunda" kalau masih ragu.',
      confirmLabel: 'Buang',
      destructive: true,
    );
    if (!ok) return;
    await InboxStore.instance.setStatus(_selected, InboxStatus.discarded);
    if (mounted) setState(() => _selected = {});
  }

  Future<void> _discardOne(ImportedTx t) async {
    final ok = await confirmDialog(
      context,
      title: 'Abaikan transaksi ini?',
      message: 'Transaksi ini tidak akan dicatat.',
      confirmLabel: 'Abaikan',
      destructive: true,
    );
    if (!ok) return;
    await InboxStore.instance.setStatus([t.id], InboxStatus.discarded);
    if (mounted) setState(() => _reviewed++);
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.stepSize;
    return ListenableBuilder(
      listenable: Listenable.merge([InboxStore.instance, WalletStore.instance]),
      builder: (context, _) {
        final all = InboxStore.instance.items;
        final waiting = all
            .where((i) => i.status == InboxStatus.pending)
            .toList();
        final list = _list(all);
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: step != null
              ? AppTopBar(
                  'Catch-up: review',
                  onBack: () => AppNav.popOr(Routes.dashboard),
                )
              : null,
          bottomNavigationBar: _selected.isEmpty
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              TonalButton(
                                'Kategori…',
                                expand: false,
                                onPressed: () => _bulkCategory(list),
                              ),
                              const SizedBox(width: 8),
                              TonalButton(
                                'Tunda',
                                expand: false,
                                onPressed: () async {
                                  await InboxStore.instance.setStatus(
                                    _selected,
                                    InboxStatus.postponed,
                                  );
                                  if (mounted) {
                                    setState(() {
                                      _reviewed += _selected.length;
                                      _selected = {};
                                    });
                                  }
                                },
                              ),
                              const SizedBox(width: 8),
                              TonalButton(
                                'Buang…',
                                expand: false,
                                color: AppColors.danger,
                                onPressed: _discard,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        PrimaryButton(
                          'Catat ${list.where((t) => _selected.contains(t.id) && t.importable).length} transaksi',
                          loading: _busy,
                          onPressed: () => _importSelected(list),
                        ),
                      ],
                    ),
                  ),
                ),
          body: _loading
              ? Center(
                  child: CircularProgressIndicator(color: AppColors.primary),
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    step == null ? MediaQuery.of(context).padding.top + 16 : 16,
                    16,
                    16,
                  ),
                  children: [
                    // Part of the Catatan tab, except in Catch-up mode (a focused batch with its own header).
                    if (step == null) ...[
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
                                  '${waiting.length} item dari notifikasi dan impor menunggu kamu',
                                  style: TextStyle(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const ProfileButton(),
                        ],
                      ),
                      const SizedBox(height: 14),
                      CatatanSubnav(
                        current: Routes.inbox,
                        waiting: waiting.length,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Impor, notifikasi, dan saran AI masuk ke sini dulu. Tidak ada yang diterima otomatis.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (step != null) _stepCard(step, waiting.length),
                    if (step == null)
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: ChipRow<_InboxFilter>(
                          options: _InboxFilter.values,
                          selected: _filter,
                          label: (f) =>
                              '${f.label} (${all.where((i) => _inFilter(f, i)).length})',
                          onSelect: (f) => setState(() {
                            _filter = f;
                            _selected = {};
                          }),
                        ),
                      ),
                    const SizedBox(height: 10),
                    if (list.isEmpty)
                      AppCard(
                        child: Column(
                          children: [
                            const Text('✨', style: TextStyle(fontSize: 36)),
                            Text(
                              _filter == _InboxFilter.waiting
                                  ? 'Inbox kosong'
                                  : 'Tidak ada di sini',
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              'Impor mutasi/struk kapan saja — yang belum yakin akan menunggu di sini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 10),
                            TonalButton(
                              'Impor sekarang',
                              onPressed: () => AppNav.push(Routes.importer),
                            ),
                          ],
                        ),
                      )
                    else if (step == null) ...[
                      for (final t in list)
                        _ReviewCard(
                          tx: t,
                          busy: _busy,
                          onAccept: () {
                            _selected = {t.id};
                            _importSelected(list);
                          },
                          onEdit: () => _edit(t),
                          onDiscard: () => _discardOne(t),
                        ),
                      Builder(
                        builder: (context) {
                          final sure = list.where(_sure).toList();
                          return Pressable(
                            onTap: sure.isEmpty || _busy
                                ? null
                                : () {
                                    _selected = sure.map((t) => t.id).toSet();
                                    _importSelected(list);
                                  },
                            scale: 0.98,
                            child: Container(
                              height: 54,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.cardBorder),
                              ),
                              child: Text(
                                'Terima semua yang yakin (${sure.length})',
                                style: TextStyle(
                                  color: sure.isEmpty
                                      ? AppColors.textMuted
                                      : AppColors.textPrimary,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ] else ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${list.length} transaksi · ketuk untuk melengkapi',
                              style: TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(
                              () => _selected = _selected.length == list.length
                                  ? {}
                                  : list.map((t) => t.id).toSet(),
                            ),
                            child: Text(
                              _selected.length == list.length
                                  ? 'Batal pilih'
                                  : 'Pilih semua',
                              style: TextStyle(color: AppColors.primary),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      for (final t in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ImportRow(
                                t.copyWith(include: _selected.contains(t.id)),
                                alreadySaved: false,
                                onToggle: () => setState(
                                  () => _selected = _selected.contains(t.id)
                                      ? ({..._selected}..remove(t.id))
                                      : {..._selected, t.id},
                                ),
                                onEdit: () => _edit(t),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 12,
                                  top: 2,
                                ),
                                child: Text(
                                  '⏳ ${waitingReason(t)} · ${t.sourceFile}',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: 100),
                  ],
                ),
        );
      },
    );
  }

  Widget _stepCard(int step, int waitingNow) {
    final total = _startCount ?? 0;
    final done = (total - waitingNow).clamp(0, total);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Langkah kecil: $step transaksi sekali jalan',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              'Tidak perlu selesai sekarang. Yang belum yakin bisa ditunda — tidak ada yang hilang.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            AppProgressBar(progress: total == 0 ? 1 : done / total, height: 8),
            Text(
              '$done dari $total ditinjau',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// One waiting row as a card: what it is, why it waits, and the choices (Ubah / Terima, or Abaikan).
class _ReviewCard extends StatelessWidget {
  final ImportedTx tx;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onEdit;
  final VoidCallback onDiscard;
  const _ReviewCard({
    required this.tx,
    required this.busy,
    required this.onAccept,
    required this.onEdit,
    required this.onDiscard,
  });

  static const _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  Widget _chip(String t, Color c, {bool strong = true}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: strong ? c.al(0.14) : AppColors.fill,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      t,
      style: TextStyle(
        color: strong ? c : AppColors.textSecondary,
        fontSize: 10,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final reason = waitingReason(tx);
    final isDup = tx.duplicateOf != null;
    final isTransfer = tx.kind == TxKind.transfer;
    final incomplete = !tx.importable;
    final (icon, tone) = isTransfer
        ? (Icons.swap_horiz_rounded, AppColors.primary)
        : incomplete
        ? (Icons.description_outlined, AppColors.primary)
        : tx.kind == TxKind.income
        ? (Icons.south_west_rounded, AppColors.xpGreen)
        : (Icons.receipt_long_outlined, AppColors.primary);
    final reasonColor = isDup
        ? AppColors.gold
        : (incomplete ? AppColors.danger : AppColors.primary);
    final d = tx.date;
    final sub = [
      if (d != null) '${d.day} ${_months[d.month - 1]}',
      if ((tx.account ?? '').isNotEmpty) tx.account!,
    ].join(' · ');
    final amt = tx.amount ?? 0;
    final amount = amt > 0
        ? '${tx.kind == TxKind.income ? '+' : (isTransfer ? '' : '-')}Rp ${idrGroup(amt)}'
        : 'Rp ?';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconBadge(icon, color: tone, size: 40, radius: 12),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (tx.merchant ?? '').isEmpty
                            ? tx.description
                            : tx.merchant!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        sub,
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  amount,
                  style: TextStyle(
                    color: tx.kind == TxKind.income
                        ? AppColors.xpGreen
                        : AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _chip(isDup ? 'Mungkin duplikat' : reason, reasonColor),
                _chip(
                  tx.sourceFile.toLowerCase().contains('notif')
                      ? 'Notifikasi'
                      : 'Impor',
                  AppColors.textSecondary,
                  strong: false,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Pressable(
                    onTap: onEdit,
                    scale: 0.98,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        'Ubah',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Pressable(
                    onTap: busy || incomplete ? null : onAccept,
                    scale: 0.98,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: incomplete
                            ? AppColors.primary.al(0.35)
                            : AppColors.primary,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'Terima',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Center(
              child: AppTextButton(
                'Abaikan',
                onPressed: busy ? null : onDiscard,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
