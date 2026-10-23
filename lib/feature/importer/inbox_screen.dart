import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../cashflow/cashflow_logic.dart';
import '../journey/journey.dart';
import 'classifier.dart';
import 'import_engine.dart';
import 'import_screen.dart';
import 'import_store.dart';
import 'inbox.dart';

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
      _InboxFilter.incomplete => i.status != InboxStatus.discarded && !i.tx.importable,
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
      _startCount = InboxStore.instance.items.where((i) => i.status == InboxStatus.pending).length;
    });
  }

  List<ImportedTx> _list(List<InboxItem> all) {
    final l = all.where((i) => _inFilter(_filter, i)).map((i) => i.tx).toList()
      ..sort((a, b) => (b.date ?? DateTime(1)).compareTo(a.date ?? DateTime(1)));
    return widget.stepSize == null ? l : l.take(widget.stepSize!).toList();
  }

  List<String> get _categories {
    final w = WalletStore.instance.state;
    return {...w.expenseCategories.map((c) => c.name), ...w.incomeCategories.map((c) => c.name)}.toList();
  }

  Future<void> _importSelected(List<ImportedTx> list) async {
    final uid = AuthStore.current.userId;
    if (uid == null) return;
    final chosen = list.where((t) => _selected.contains(t.id) && t.importable).toList();
    if (chosen.isEmpty) {
      Snack.show('Lengkapi tanggal, nominal & jenis dulu (ketuk baris untuk mengedit)');
      return;
    }
    setState(() => _busy = true);
    try {
      final existingIds = (await UserStatsService.getTransactions(uid)).map((t) => t.id).toSet();
      final txs = ImportEngine.toTransactions([for (final t in chosen) t.copyWith(include: true)], uid, WalletStore.encodeNote, null).where((t) => !existingIds.contains(t.id)).toList();
      if (txs.isNotEmpty) {
        await ImportStore.save(newId(), 'Inbox', txs, ImportMeta('Inbox', chosen.length, 0, const [], {for (final t in chosen) t.id: t.raw}));
      }
      await InboxStore.instance.remove(chosen.map((t) => t.id));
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
      Snack.show('Gagal mengimpor. ${friendlyError(e)}. Data tetap aman di Inbox.', isError: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _bulkCategory(List<ImportedTx> list) async {
    final cats = _categories;
    final c = await showFormSheet<String>(
      context,
      'Kategori untuk ${_selected.length} transaksi',
      builder: (ctx) => Wrap(spacing: 8, runSpacing: 8, children: [for (final c in cats) SizedBox(width: 110, child: TonalButton(c, onPressed: () => Navigator.pop(ctx, c)))]),
    );
    if (c == null) return;
    for (final t in list.where((t) => _selected.contains(t.id) && t.kind == TxKind.expense)) {
      await InboxStore.instance.update(t.copyWith(category: c, reasons: [...t.reasons.where((r) => r != 'Kategori belum jelas'), editedReason]));
      await ImportStore.rememberCategory(t.description, c);
    }
  }

  Future<void> _discard() async {
    final ok = await confirmDialog(context, title: 'Buang ${_selected.length} baris?', message: 'Baris ini tidak akan dicatat. Pilih "Tunda" kalau masih ragu.', confirmLabel: 'Buang', destructive: true);
    if (!ok) return;
    await InboxStore.instance.setStatus(_selected, InboxStatus.discarded);
    if (mounted) setState(() => _selected = {});
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.stepSize;
    return ListenableBuilder(
      listenable: Listenable.merge([InboxStore.instance, WalletStore.instance]),
      builder: (context, _) {
        final all = InboxStore.instance.items;
        final waiting = all.where((i) => i.status == InboxStatus.pending).toList();
        final list = _list(all);
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppTopBar(step != null ? 'Catch-up: review' : 'Inbox Transaksi', onBack: () => AppNav.popOr(Routes.dashboard)),
          bottomNavigationBar: _selected.isEmpty
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          TonalButton('Kategori…', expand: false, onPressed: () => _bulkCategory(list)),
                          const SizedBox(width: 8),
                          TonalButton('Tunda', expand: false, onPressed: () async {
                            await InboxStore.instance.setStatus(_selected, InboxStatus.postponed);
                            if (mounted) {
                              setState(() {
                                _reviewed += _selected.length;
                                _selected = {};
                              });
                            }
                          }),
                          const SizedBox(width: 8),
                          TonalButton('Buang…', expand: false, color: AppColors.danger, onPressed: _discard),
                        ]),
                      ),
                      const SizedBox(height: 8),
                      PrimaryButton('Catat ${list.where((t) => _selected.contains(t.id) && t.importable).length} transaksi', loading: _busy, onPressed: () => _importSelected(list)),
                    ]),
                  ),
                ),
          body: _loading
              ? Center(child: CircularProgressIndicator(color: AppColors.primary))
              : ListView(padding: const EdgeInsets.all(16), children: [
                  if (step != null) _stepCard(step, waiting.length),
                  if (step == null)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: ChipRow<_InboxFilter>(
                        options: _InboxFilter.values,
                        selected: _filter,
                        label: (f) => '${f.label} (${all.where((i) => _inFilter(f, i)).length})',
                        onSelect: (f) => setState(() {
                          _filter = f;
                          _selected = {};
                        }),
                      ),
                    ),
                  const SizedBox(height: 10),
                  if (list.isEmpty)
                    AppCard(
                      child: Column(children: [
                        const Text('✨', style: TextStyle(fontSize: 36)),
                        Text(_filter == _InboxFilter.waiting ? 'Inbox kosong' : 'Tidak ada di sini', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                        Text('Impor mutasi/struk kapan saja — yang belum yakin akan menunggu di sini.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
                        const SizedBox(height: 10),
                        TonalButton('Impor sekarang', onPressed: () => AppNav.push(Routes.importer)),
                      ]),
                    )
                  else
                    Row(children: [
                      Expanded(child: Text('${list.length} transaksi · ketuk untuk melengkapi', style: TextStyle(color: AppColors.textMuted, fontSize: 12))),
                      TextButton(
                        onPressed: () => setState(() => _selected = _selected.length == list.length ? {} : list.map((t) => t.id).toSet()),
                        child: Text(_selected.length == list.length ? 'Batal pilih' : 'Pilih semua', style: TextStyle(color: AppColors.primary)),
                      ),
                    ]),
                  const SizedBox(height: 10),
                  for (final t in list)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        ImportRow(
                          t.copyWith(include: _selected.contains(t.id)),
                          alreadySaved: false,
                          onToggle: () => setState(() => _selected = _selected.contains(t.id) ? ({..._selected}..remove(t.id)) : {..._selected, t.id}),
                          onEdit: () async {
                            final updated = await showImportEditSheet(context, t, _categories);
                            if (updated == null) return;
                            await InboxStore.instance.update(updated.copyWith(include: false));
                            if (updated.importable && mounted) setState(() => _selected = {..._selected, updated.id});
                          },
                        ),
                        Padding(padding: const EdgeInsets.only(left: 12, top: 2), child: Text('⏳ ${waitingReason(t)} · ${t.sourceFile}', style: TextStyle(color: AppColors.textMuted, fontSize: 11))),
                      ]),
                    ),
                  const SizedBox(height: 100),
                ]),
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
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Langkah kecil: $step transaksi sekali jalan', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
          Text('Tidak perlu selesai sekarang. Yang belum yakin bisa ditunda — tidak ada yang hilang.', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          const SizedBox(height: 8),
          AppProgressBar(progress: total == 0 ? 1 : done / total, height: 8),
          Text('$done dari $total ditinjau', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
        ]),
      ),
    );
  }
}
