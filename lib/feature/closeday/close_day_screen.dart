import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../../core/util/format.dart';
import '../cashflow/cashflow_logic.dart' show WalletStore;
import '../importer/classifier.dart';
import '../importer/import_engine.dart';
import '../importer/import_screen.dart' show showImportEditSheet;
import '../importer/inbox.dart';
import 'close_day_controller.dart';
import 'close_day_logic.dart';
import 'week_strip.dart';

/// Tutup Hari: look at what is waiting, confirm it, and close the day. Nothing is recorded until
/// the user presses Betul, and a day closes only through an explicit action.
class CloseDayScreen extends StatefulWidget {
  /// Tests inject a controller built on fakes; the app uses the live one.
  final CloseDayController? controller;
  const CloseDayScreen({super.key, this.controller});

  @override
  State<CloseDayScreen> createState() => _CloseDayScreenState();
}

class _CloseDayScreenState extends State<CloseDayScreen> {
  late final CloseDayController _c =
      widget.controller ?? CloseDayController.live();

  @override
  void initState() {
    super.initState();
    // Loading notifies the Inbox store; doing that while the tree is still being built throws.
    Future.microtask(_c.load);
  }

  @override
  void dispose() {
    if (widget.controller == null) _c.dispose();
    super.dispose();
  }

  void _showError() {
    final e = _c.error;
    if (e != null) Snack.show(e, isError: true);
  }

  Future<void> _confirm(ImportedTx t) async {
    await _c.confirm(t);
    _showError();
  }

  Future<void> _confirmAll() async {
    await _c.confirmAll();
    _showError();
  }

  Future<void> _edit(ImportedTx t) async {
    WalletStore.instance.load();
    final w = WalletStore.instance.state;
    final cats = {
      ...w.expenseCategories.map((c) => c.name),
      ...w.incomeCategories.map((c) => c.name),
    }.toList();
    final updated = await showImportEditSheet(context, t, cats);
    if (updated == null) return;
    await InboxStore.instance.update(updated.copyWith(include: false));
    await _c.load();
  }

  Future<void> _close(CloseKind kind) async {
    final r = await _c.close(kind);
    if (r != null && mounted) AppNav.replace(Routes.dayClosed, extra: r);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) => Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(onBack: () => AppNav.popOr(Routes.dashboard)),
            Expanded(
              child: !_c.loaded
                  ? Center(
                      child: CircularProgressIndicator(
                        color: AppColors.primary,
                      ),
                    )
                  : _c.alreadyClosed
                  ? _ClosedToday(week: _c.week)
                  : _list(),
            ),
          ],
        ),
      ),
      bottomNavigationBar: (_c.loaded && !_c.alreadyClosed) ? _footer() : null,
    ),
  );

  Widget _list() {
    final total = _c.committed + _c.items.length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                Dates.id(_c.day, 'EEEE, d MMMM'),
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (total > 0)
              Text(
                '${_c.committed} dari $total selesai',
                key: const ValueKey('close-progress-text'),
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        AppProgressBar(progress: _c.progress, color: AppColors.xpGreen),
        const SizedBox(height: 14),
        if (_c.recordedToday > 0)
          AppCard(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                IconBadge(
                  Icons.receipt_long_outlined,
                  color: AppColors.primary,
                  size: 40,
                  radius: 12,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_c.recordedToday} transaksi sudah kamu catat hari ini',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Kalau semuanya sudah lengkap, tutup harinya.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (_c.items.isEmpty && !_c.hasRecords)
          AppCard(
            child: Column(
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  color: AppColors.xpGreen,
                  size: 36,
                ),
                const SizedBox(height: 6),
                Text(
                  'Tidak ada yang menunggu',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Item dari impor yang belum pasti akan muncul di sini. Kalau memang tidak ada transaksi hari ini, tutup harinya.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                AppTextButton(
                  'Catat transaksi',
                  onPressed: () => AppNav.push(Routes.addTransaction),
                ),
              ],
            ),
          ),
        for (final t in _c.done)
          _ItemCard(
            key: ValueKey('close-done-${t.id}'),
            tx: t,
            done: true,
            busy: false,
            onConfirm: () {},
            onEdit: () {},
          ),
        for (final t in _c.items)
          _ItemCard(
            key: ValueKey('close-item-${t.id}'),
            tx: t,
            done: false,
            busy: _c.busy,
            onConfirm: () => _confirm(t),
            onEdit: () => _edit(t),
          ),
        if (_c.items.isNotEmpty || _c.hasRecords) ...[
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Item hanya dicatat setelah kamu menekan Betul. Yang belum pasti tetap menunggu di Inbox.',
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _footer() {
    final confirmAll = _c.canConfirmAll;
    final finish = _c.canFinish;
    final empty = _c.canCloseEmpty;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (confirmAll)
              PrimaryButton(
                'Betul semua (${_c.readyCount} tersisa)',
                loading: _c.busy,
                radius: 14,
                leading: const Icon(
                  Icons.check_rounded,
                  size: 20,
                  color: Colors.white,
                ),
                onPressed: _confirmAll,
              ),
            if (finish && confirmAll) ...[
              const SizedBox(height: 8),
              _OutlineButton(
                'Tidak ada transaksi lain',
                onTap: () => _close(CloseKind.confirmed),
              ),
            ],
            if (finish && !confirmAll)
              PrimaryButton(
                'Selesai, tutup hari',
                loading: _c.busy,
                radius: 14,
                onPressed: () => _close(CloseKind.confirmed),
              ),
            if (empty)
              PrimaryButton(
                'Tidak ada transaksi hari ini',
                loading: _c.busy,
                radius: 14,
                onPressed: () => _close(CloseKind.empty),
              ),
            if (_c.items.isEmpty && !_c.alreadyClosed)
              Center(
                child: AppTextButton(
                  'Cek saldo 10 detik',
                  onPressed: () => AppNav.open(Routes.balanceCheck),
                ),
              ),
            if (!confirmAll && !finish && !empty)
              Text(
                'Tekan Betul pada minimal satu item, atau lengkapi dulu yang belum pasti.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
          ],
        ),
      ),
    );
  }
}

/// Page header as in the design: a round back button and the title centred.
class _Header extends StatelessWidget {
  final VoidCallback onBack;
  const _Header({required this.onBack});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: SizedBox(
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              label: 'Kembali',
              excludeSemantics: true,
              child: Pressable(
                onTap: onBack,
                scale: 0.94,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.card,
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Icon(
                    CupertinoIcons.chevron_left,
                    color: AppColors.textPrimary,
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
          Text(
            'Tutup Hari',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 17,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Secondary action: a quiet outlined button, as in the design.
class _OutlineButton extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const _OutlineButton(this.text, {required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: text,
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        height: 50,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}

/// One row of the day. Waiting: Ubah and Betul. Done (confirmed in this session): the same card with a green check.
class _ItemCard extends StatelessWidget {
  final ImportedTx tx;
  final bool done;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onEdit;
  const _ItemCard({
    super.key,
    required this.tx,
    required this.done,
    required this.busy,
    required this.onConfirm,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final income = tx.kind == TxKind.income;
    final transfer = tx.kind == TxKind.transfer;
    final color = transfer
        ? AppColors.primary
        : (income ? AppColors.xpGreen : AppColors.danger);
    final amount = tx.amount == null
        ? 'Rp ?'
        : '${transfer ? '' : (income ? '+' : '-')}Rp ${idrGroup(tx.amount!)}';
    final title = (tx.merchant != null && tx.merchant!.trim().isNotEmpty)
        ? tx.merchant!
        : (tx.description.isEmpty ? 'Tanpa keterangan' : tx.description);
    final ready = tx.importable;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconBadge(
                transfer
                    ? Icons.swap_horiz_rounded
                    : (income
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded),
                color: color,
                size: 40,
                radius: 12,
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
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${tx.category} · ${tx.account ?? 'Rekening belum dipilih'}',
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
              Text(
                amount,
                style: TextStyle(
                  color: tx.amount == null
                      ? AppColors.textMuted
                      : AppColors.textPrimary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Pill(
                tx.sourceFile.isEmpty ? 'Manual' : 'Impor',
                color: AppColors.textSecondary,
                fontSize: 10,
                borderAlpha: null,
                bgAlpha: 0.1,
              ),
              if (!ready && !done) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    waitingReason(tx),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.warning,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              if (done)
                Container(
                  key: const ValueKey('item-check'),
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.xpGreen,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                )
              else ...[
                InkWell(
                  onTap: onEdit,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Text(
                      ready ? 'Ubah' : 'Lengkapi',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (ready) ...[
                  const SizedBox(width: 4),
                  SizedBox(
                    height: 34,
                    child: FilledButton(
                      key: ValueKey('betul-${tx.id}'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.onPrimary,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: busy ? null : onConfirm,
                      child: const Text(
                        'Betul',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _ClosedToday extends StatelessWidget {
  final WeekProgress week;
  const _ClosedToday({required this.week});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, color: AppColors.xpGreen, size: 64),
          const SizedBox(height: 12),
          Text(
            'Hari ini sudah tertutup',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Sampai besok. Total hari tertutupmu tidak pernah berkurang.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 20),
          WeekStrip(week: week),
          const SizedBox(height: 24),
          PrimaryButton(
            'Kembali ke Hari ini',
            onPressed: () => AppNav.popOr(Routes.dashboard),
          ),
        ],
      ),
    ),
  );
}
