import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/model/models.dart';
import '../../../core/nav/nav.dart';
import '../../../core/services/local_stores.dart';
import '../../../core/services/receipt_parser_service.dart';
import '../../../core/services/user_stats_service.dart';
import '../../../core/ui/choices.dart';
import '../../../core/ui/components.dart';
import '../../../core/ui/image_pick.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/util/format.dart';
import '../../auth/auth_store.dart';
import '../../journey/ai_feedback.dart';
import '../../journey/daily_loop.dart';
import '../../journey/insights.dart';
import '../../journey/journey.dart';
import '../../journey/journey_data.dart';
import '../cashflow_logic.dart';
import '../quick_log.dart';
import 'receipt_items_sheet.dart';

const _expenseCategories = [
  'Makanan',
  'Transport',
  'Belanja',
  'Kesehatan',
  'Hiburan',
  'Tagihan',
  'Cicilan',
  'Dana Darurat',
  'Investasi',
  'Bisnis',
];
const _incomeCategories = [
  'Gaji',
  'Freelance',
  'Bonus',
  'Investasi',
  'Lainnya',
];

const _txTypes = [
  ('expense', 'Pengeluaran'),
  ('income', 'Pemasukan'),
  ('transfer', 'Transfer'),
  ('refund', 'Refund'),
  ('saving', 'Tabungan'),
  ('investment', 'Investasi'),
];

/// One line under the type picker so the six types never have to be guessed.
String _typeHint(String type) => switch (type) {
  'expense' => 'Uang keluar untuk belanja, makan, tagihan, dll.',
  'income' => 'Uang masuk: gaji, bonus, hasil usaha.',
  'transfer' =>
    'Pindah uang antar dompetmu sendiri. Bukan pemasukan atau pengeluaran.',
  'refund' =>
    'Uang kembali dari belanja yang dibatalkan. Mengurangi total pengeluaran.',
  'saving' =>
    'Uang yang kamu sisihkan. Pilih tujuannya di bawah supaya progres tujuan ikut naik.',
  'investment' =>
    'Uang yang kamu belikan aset. Catat asetnya di Tujuan › Investasi.',
  _ => '',
};

String _typeLabel(String type) => switch (type) {
  'income' => 'Pemasukan',
  'saving' => 'Tabungan',
  'investment' => 'Investasi',
  _ => 'Pengeluaran',
};

String _relativeDateLabel(DateTime date) {
  final today = Dates.today();
  if (Dates.sameDay(date, today)) return 'Hari ini';
  if (Dates.sameDay(date, Dates.addDays(today, -1))) return 'Kemarin';
  return Dates.id(date, 'dd MMM yyyy');
}

/// The canonical composer: quick sentence entry, AI receipt scan, and manual options.
class AddTransactionScreen extends StatefulWidget {
  final bool startWithReceiptScan;
  final String initialType;
  const AddTransactionScreen({
    super.key,
    this.startWithReceiptScan = false,
    this.initialType = 'expense',
  });

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _quick = TextEditingController();
  final _category = TextEditingController();
  final _notes = TextEditingController();
  String _amount = '';
  late String _type = widget.initialType;
  DateTime _date = Dates.today();
  bool _saving = false;
  bool _scanning = false;
  QuickTransactionSuggestion? _suggestion;
  double? _lastSuggestedAmount;
  String? _amountError;
  bool _advanced = false;
  String? _walletId;
  String? _toWalletId;
  bool _recurring = false;
  List<TransactionModel> _history = JourneyCache.txs;
  List<int> _favorites = QuickLog.favoriteAmounts();
  // Set once the outgoing half of a transfer is saved, so "Coba lagi" only retries the incoming half.
  bool _transferOutSaved = false;
  String? _savingGoalId;
  bool _savingGoalPicked = false;
  String? _savedFeedback;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
    JourneyStore.ensureLoaded();
    if (_history.isEmpty) {
      final uid = AuthStore.current.userId;
      if (uid != null) {
        UserStatsService.getTransactions(uid).then((h) {
          if (mounted) setState(() => _history = h);
        });
      }
    }
    if (widget.startWithReceiptScan)
      WidgetsBinding.instance.addPostFrameCallback((_) => _showSourceSheet());
  }

  @override
  void dispose() {
    _quick.dispose();
    _category.dispose();
    _notes.dispose();
    super.dispose();
  }

  List<Goal> get _openGoals =>
      JourneyStore.current.goals.where((g) => !g.done).toList();
  String? get _targetGoalId => _savingGoalPicked
      ? _savingGoalId
      : (_openGoals.isEmpty ? null : _openGoals.first.id);

  void _applyQuickSuggestion() {
    final input = _quick.text.trim();
    if (input.isEmpty) {
      _suggestion = null;
      if (_lastSuggestedAmount != null &&
          _amount == _lastSuggestedAmount!.round().toString())
        _amount = '';
      _lastSuggestedAmount = null;
      return;
    }
    final parsed = QuickTransactionParser.parse(input);
    // Auto-categorise from the user's own history when the parser only knows a generic category.
    final learned = CategoryLearner.suggest(input);
    final cat =
        (learned != null &&
            const {
              'Pengeluaran',
              'Pemasukan',
              'Lainnya',
              '',
            }.contains(parsed.category))
        ? learned
        : parsed.category;
    _suggestion = QuickTransactionSuggestion(
      parsed.type,
      cat,
      parsed.amount,
      parsed.date,
      parsed.description,
    );
    _type = parsed.type;
    _category.text = cat;
    _date = parsed.date;
    _notes.text = parsed.description;
    if (parsed.amount != null) {
      _amount = parsed.amount!.round().toString();
      _lastSuggestedAmount = parsed.amount;
    } else if (_lastSuggestedAmount != null &&
        _amount == _lastSuggestedAmount!.round().toString()) {
      _amount = '';
      _lastSuggestedAmount = null;
    }
  }

  Future<void> _scan(Uint8List bytes) async {
    setState(() => _scanning = true);
    try {
      final result = await ReceiptParserService.parseWithAI(bytes);
      if (!mounted) return;
      setState(() {
        _type = 'expense';
        _scanning = false;
      });
      if (result.hasItems || result.hasAmount) {
        HapticFeedback.heavyImpact();
        await showReceiptItemsSheet(
          context,
          parseResult: result,
          transactionDate: _date,
          onRetake: _showSourceSheet,
          onSave: _saveItemsFromReceipt,
        );
      } else {
        // Keep the quick form as the graceful fallback when OCR is incomplete.
        setState(() {
          if (result.grandTotal != null && _amount.isEmpty)
            _amount = result.grandTotal!.round().toString();
          if (_category.text.isEmpty && result.merchant != null)
            _category.text = result.suggestedCategory;
        });
        if (!result.hasAmount)
          Snack.show(
            'Total belanja tidak terbaca. Isi nominal manual atau scan ulang.',
            actionLabel: 'Scan ulang',
            onAction: _showSourceSheet,
          );
      }
    } catch (_) {
      if (mounted) setState(() => _scanning = false);
      Snack.show(
        'Struk tidak bisa dibaca. Isi transaksi manual atau scan ulang.',
        actionLabel: 'Coba lagi',
        isError: true,
        onAction: _showSourceSheet,
      );
    }
  }

  void _finishSaved() {
    Snack.show(_savedFeedback ?? 'Transaksi tersimpan');
    AppNav.popOr(Routes.dashboard);
  }

  Future<void> _saveItemsFromReceipt(
    List<ReceiptItem> items,
    String category,
    DateTime d,
    String merchant,
    double amount,
  ) async {
    final user = AuthStore.current.userId;
    if (user == null) return;
    setState(() => _saving = true);
    try {
      final group = ReceiptGroupData(
        merchant.trim().isEmpty ? 'Struk Belanja' : merchant.trim(),
        items,
      );
      final tx = TransactionComposer.compose(
        userId: user,
        type: 'expense',
        amount: amount,
        date: d,
        category: category,
        note: group.toEncodedNote(),
      );
      await TransactionComposer.record(
        tx,
        AuthStore.current.stats?.financialXp ?? 0,
      );
      HapticFeedback.selectionClick();
      _finishSaved();
    } catch (_) {
      Snack.show(
        'Struk belum tersimpan. Periksa koneksi lalu coba lagi.',
        actionLabel: 'Coba lagi',
        isError: true,
        onAction: () =>
            _saveItemsFromReceipt(items, category, d, merchant, amount),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveTransaction() async {
    final value = double.tryParse(_amount);
    setState(() {
      _amountError = _amount.isEmpty
          ? 'Harap isi nominal'
          : ((value == null || value <= 0) ? 'Nominal harus > 0' : null);
    });
    if (_amountError != null) return;
    final wallets = WalletStore.instance.state;
    if (_type == 'transfer' &&
        (_walletId == null ||
            _toWalletId == null ||
            _walletId == _toWalletId)) {
      Snack.show('Pilih akun asal dan tujuan yang berbeda', isError: true);
      return;
    }
    final user = AuthStore.current.userId;
    if (user == null) return;
    setState(() => _saving = true);
    try {
      final note = _notes.text.trim().isEmpty ? null : _notes.text.trim();
      if (_type == 'transfer') {
        // A transfer is two linked rows that cancel out: out of one account, into another.
        final from = wallets.pockets.firstWhere((p) => p.id == _walletId);
        final to = wallets.pockets.firstWhere((p) => p.id == _toWalletId);
        if (!_transferOutSaved) {
          await TransactionComposer.record(
            TransactionComposer.compose(
              userId: user,
              type: 'expense',
              amount: value!,
              date: _date,
              category: transferCategory,
              note: WalletStore.encodeNote(note ?? 'Ke ${to.name}', from.id),
            ),
            0,
          );
          _transferOutSaved = true;
        }
        await TransactionComposer.record(
          TransactionComposer.compose(
            userId: user,
            type: 'income',
            amount: value!,
            date: _date,
            category: transferCategory,
            note: WalletStore.encodeNote(note ?? 'Dari ${from.name}', to.id),
          ),
          0,
        );
        _transferOutSaved = false;
      } else {
        final realType = _type == 'refund' ? 'income' : _type;
        final category = _type == 'refund'
            ? refundCategory
            : _category.text.trim();
        final encoded = WalletStore.encodeNote(note, _walletId);
        final tx = TransactionComposer.compose(
          userId: user,
          type: realType,
          amount: value!,
          date: _date,
          category: category,
          note: encoded.isEmpty ? null : encoded,
        );
        await TransactionComposer.record(
          tx,
          AuthStore.current.stats?.financialXp ?? 0,
        );
        // The transaction is saved: extras must not fail the save, or "Coba lagi" would record it twice.
        try {
          // Instant feedback: budget pace, unusual size, or a nudge to save part of an income.
          _savedFeedback = transactionFeedback(
            JourneyData(JourneyCache.txs, JourneyStore.current, 0, false),
            realType,
            tx.category ?? category,
            value,
          );
          if (_type == 'saving') {
            Goal? g;
            for (final x in _openGoals) {
              if (x.id == _targetGoalId) g = x;
            }
            if (g != null) {
              await JourneyStore.contribute(g, value, note);
              _savedFeedback = 'Tersimpan dan masuk ke ${g.emoji} ${g.name} 🎯';
            }
          }
          if (_type == 'income') {
            final moved = await JourneyStore.applyAutoSave(value);
            if (moved > 0)
              Snack.show(
                'Auto-save: ${formatIdrCompact(moved)} masuk ke goal 🎯',
              );
          }
          if (_recurring && (_type == 'income' || _type == 'expense')) {
            JourneyStore.addRecurring(
              RecurringRule(
                id: newId(),
                type: realType,
                amount: value,
                category: tx.category ?? category,
                note: note,
                walletId: _walletId,
                dayOfMonth: _date.day,
                start: _date,
                lastRun: _date,
              ),
            );
          }
        } catch (_) {}
      }
      // Cosmetic surprise (no XP): the first record of the day always gets one, later ones sometimes.
      try {
        final j = JourneyData(JourneyCache.txs, JourneyStore.current, 0, false);
        final surprise = DailyLoop.logSurprise(
          j.streakInfo.atRisk,
          j.streakInfo.days,
        );
        if (surprise != null)
          _savedFeedback = [
            if (_savedFeedback != null) _savedFeedback!,
            surprise,
          ].join('\n');
      } catch (_) {}
      HapticFeedback.heavyImpact();
      _finishSaved();
    } catch (_) {
      Snack.show(
        'Transaksi belum tersimpan. Periksa koneksi lalu coba lagi.',
        actionLabel: 'Coba lagi',
        isError: true,
        onAction: _saveTransaction,
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _hasDraft =>
      _quick.text.trim().isNotEmpty ||
      _amount.isNotEmpty ||
      _notes.text.trim().isNotEmpty;

  Future<void> _requestExit() async {
    if (_hasDraft && !_saving) {
      final discard = await confirmDialog(
        context,
        title: 'Buang catatan ini?',
        message: 'Transaksi yang sedang kamu isi belum disimpan.',
        confirmLabel: 'Buang',
        cancelLabel: 'Lanjut mengisi',
        destructive: true,
      );
      if (discard) AppNav.popOr(Routes.dashboard);
    } else {
      AppNav.popOr(Routes.dashboard);
    }
  }

  void _showSourceSheet() {
    showAppSheet<void>(
      context,
      backgroundColor: AppColors.surface,
      isScrollControlled: false,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SheetHandle(),
              const SizedBox(height: 20),
              Text(
                'Scan Nota dari',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Foto atau upload gambar struk / nota belanja',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  if (AppImagePicker.cameraSupported) ...[
                    Expanded(
                      child: _ScanSourceButton(
                        Icons.camera_alt_rounded,
                        'Kamera',
                        AppColors.primary,
                        () async {
                          Navigator.pop(ctx);
                          final b = await AppImagePicker.camera();
                          if (b != null) unawaited(_scan(b));
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: _ScanSourceButton(
                      Icons.photo_library_rounded,
                      'Galeri',
                      AppColors.financial,
                      () async {
                        Navigator.pop(ctx);
                        final b = await AppImagePicker.gallery();
                        if (b != null) unawaited(_scan(b));
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editFavorites() async {
    final c = TextEditingController(text: _favorites.join(', '));
    await showFormSheet<void>(
      context,
      'Nominal favorit',
      builder: (ctx) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pisahkan dengan koma, maksimal 8. Contoh: 15000, 35000, 50000',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            AppTextField(controller: c),
            const SizedBox(height: 12),
            PrimaryButton(
              'Simpan',
              onPressed: () {
                final values = c.text
                    .split(RegExp(r'[,; ]'))
                    .map(
                      (e) => int.tryParse(e.replaceAll(RegExp(r'[^0-9]'), '')),
                    )
                    .whereType<int>()
                    .toList();
                QuickLog.setFavoriteAmounts(values);
                setState(() => _favorites = QuickLog.favoriteAmounts());
                Navigator.pop(ctx);
              },
            ),
            TextButton(
              onPressed: () {
                QuickLog.setFavoriteAmounts(QuickLog.defaultAmounts);
                setState(() => _favorites = QuickLog.defaultAmounts);
                Navigator.pop(ctx);
              },
              child: Text(
                'Kembalikan default',
                style: TextStyle(color: AppColors.textMuted),
              ),
            ),
          ],
        );
      },
    );
    c.dispose();
  }

  Widget _label(String t, {Color? color}) => Text(
    t,
    style: TextStyle(
      color: color ?? AppColors.textSecondary,
      fontWeight: FontWeight.w600,
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([WalletStore.instance, JourneyStore.instance]),
    builder: (context, _) {
      final wallets = WalletStore.instance.state;
      final openGoals = _openGoals;
      final targetGoalId = _targetGoalId;
      final cats =
          (_type == 'income'
                  ? wallets.incomeCategories
                  : wallets.expenseCategories)
              .map((c) => ('${c.emoji} ${c.name}', c.name))
              .toList();
      final categories = cats.isNotEmpty
          ? cats
          : (_type == 'income' ? _incomeCategories : _expenseCategories)
                .map((c) => (c, c))
                .toList();
      final missingAmount =
          _suggestion?.amount == null && _quick.text.trim().isNotEmpty;
      final logSuggestions = QuickLog.suggestions(_history, _quick.text);
      final frequent = QuickLog.frequentCategories(
        _history,
        _type == 'refund' ? 'income' : _type,
      );
      return PopScope(
        canPop: !(_hasDraft && !_saving),
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _requestExit();
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppTopBar(
            'Catat Transaksi',
            onBack: _requestExit,
            actions: [
              TextButton.icon(
                onPressed: _scanning ? null : _showSourceSheet,
                icon: Icon(
                  Icons.document_scanner_outlined,
                  color: AppColors.primary,
                  size: 18,
                ),
                label: Text(
                  _scanning ? 'Membaca…' : 'Scan struk',
                  style: TextStyle(color: AppColors.primary),
                ),
              ),
            ],
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
              child: PrimaryButton(
                'Simpan transaksi',
                onPressed: _saveTransaction,
                loading: _saving,
                height: 54,
                leading: const Icon(Icons.add_rounded),
              ),
            ),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _label('Ceritakan transaksimu'),
                const SizedBox(height: 8),
                AppTextField(
                  controller: _quick,
                  hint: 'Contoh: aku makan nasi goreng 25rb tadi siang',
                  supportingText:
                      'Tipe, kategori, tanggal, dan nominal diisi otomatis.',
                  leadingIcon: const Icon(Icons.auto_awesome_outlined),
                  singleLine: false,
                  minLines: 2,
                  maxLines: 3,
                  radius: 16,
                  autoFocus: !widget.startWithReceiptScan,
                  onChanged: (_) => setState(_applyQuickSuggestion),
                  textStyle: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 16,
                    height: 1.4,
                  ),
                ),
                if (logSuggestions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Dari riwayatmu',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                  for (final ls in logSuggestions)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() {
                          _notes.text = ls.description;
                          _category.text = ls.category;
                          _type = ls.type;
                          _amount = ls.amount.toInt().toString();
                          _amountError = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.cardBorder),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ls.description,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: AppColors.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      '${ls.category} · ${ls.uses}× dipakai',
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                rupiah(ls.amount),
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
                if (_suggestion != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.al(0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.primary.al(0.2)),
                    ),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _SuggestionChip(
                          Icons.swap_vert_rounded,
                          _typeLabel(_suggestion!.type),
                        ),
                        _SuggestionChip(
                          Icons.label_outline_rounded,
                          _suggestion!.category,
                        ),
                        _SuggestionChip(
                          Icons.calendar_today_outlined,
                          _relativeDateLabel(_suggestion!.date),
                        ),
                        if (_suggestion!.amount != null)
                          _SuggestionChip(
                            Icons.payments_outlined,
                            rupiah(_suggestion!.amount!),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                _label(
                  missingAmount
                      ? 'Nominal belum disebutkan — isi nominal saja'
                      : 'Nominal',
                  color: missingAmount ? AppColors.warning : null,
                ),
                const SizedBox(height: 8),
                MoneyInput(
                  value: _amount,
                  onChanged: (v) => setState(() {
                    _amount = v;
                    _amountError = null;
                  }),
                  label: '',
                  isError: _amountError != null,
                  supportingText: _amountError,
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final v in _favorites)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(50),
                            onTap: () => setState(() {
                              _amount = v.toString();
                              _amountError = null;
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.fill,
                                borderRadius: BorderRadius.circular(50),
                                border: Border.all(color: AppColors.cardBorder),
                              ),
                              child: Text(
                                formatIdrCompact(v.toDouble()),
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      InkWell(
                        borderRadius: BorderRadius.circular(50),
                        onTap: _editFavorites,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          child: Text(
                            '✎ Atur',
                            style: TextStyle(
                              color: AppColors.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // The date is always visible: people log yesterday's spending often.
                const SizedBox(height: 16),
                _label('Tanggal'),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(50),
                    onTap: () async {
                      final d = await pickAppDate(context, _date);
                      if (d != null) setState(() => _date = d);
                    },
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: AppColors.fill,
                        borderRadius: BorderRadius.circular(50),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            color: AppColors.primary,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _relativeDateLabel(_date),
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.expand_more_rounded,
                            color: AppColors.textSecondary,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _label('Jenis'),
                const SizedBox(height: 8),
                ChipRow<String>(
                  options: [for (final t in _txTypes) t.$1],
                  selected: _type,
                  label: (k) => _txTypes.firstWhere((t) => t.$1 == k).$2,
                  onSelect: (v) => setState(() => _type = v),
                ),
                const SizedBox(height: 6),
                Text(
                  _typeHint(_type),
                  style: TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 12,
                    height: 1.3,
                  ),
                ),
                if (_type == 'saving' && openGoals.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _label('Setor ke tujuan mana?'),
                  const SizedBox(height: 8),
                  for (final g in openGoals)
                    ChoiceCard(
                      g.name,
                      selected: targetGoalId == g.id,
                      onTap: () => setState(() {
                        _savingGoalId = g.id;
                        _savingGoalPicked = true;
                      }),
                      emoji: g.emoji,
                      description:
                          '${formatIdrCompact(g.saved)} dari ${formatIdrCompact(g.target)}',
                    ),
                  ChoiceCard(
                    'Tidak ke tujuan mana pun',
                    selected: targetGoalId == null,
                    onTap: () => setState(() {
                      _savingGoalId = null;
                      _savingGoalPicked = true;
                    }),
                    emoji: '⏭️',
                  ),
                ],
                if (frequent.isNotEmpty &&
                    _type != 'transfer' &&
                    _type != 'refund') ...[
                  const SizedBox(height: 14),
                  _label('Kategori yang sering kamu pakai'),
                  const SizedBox(height: 8),
                  ChipRow<String>(
                    options: frequent,
                    selected:
                        frequent
                            .where(
                              (c) =>
                                  c.toLowerCase() ==
                                  _category.text.toLowerCase(),
                            )
                            .firstOrNull ??
                        '',
                    label: (c) => c,
                    onSelect: (c) => setState(() => _category.text = c),
                  ),
                ],
                if (wallets.pockets.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _label(_type == 'transfer' ? 'Dari akun' : 'Akun'),
                  const SizedBox(height: 8),
                  ChipRow<String?>(
                    options: [null, ...wallets.pockets.map((p) => p.id)],
                    selected: _walletId,
                    label: (id) {
                      final p = wallets.pockets
                          .where((x) => x.id == id)
                          .firstOrNull;
                      return p == null ? 'Tanpa akun' : '${p.emoji} ${p.name}';
                    },
                    onSelect: (v) => setState(() => _walletId = v),
                  ),
                  if (_type == 'transfer') ...[
                    const SizedBox(height: 12),
                    _label('Ke akun'),
                    const SizedBox(height: 8),
                    ChipRow<String?>(
                      options: wallets.pockets
                          .map<String?>((p) => p.id)
                          .toList(),
                      selected: _toWalletId,
                      label: (id) {
                        final p = wallets.pockets
                            .where((x) => x.id == id)
                            .firstOrNull;
                        return p == null ? '' : '${p.emoji} ${p.name}';
                      },
                      onSelect: (v) => setState(() => _toWalletId = v),
                    ),
                  ],
                ],
                if (_type == 'income' || _type == 'expense') ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () => setState(() => _recurring = !_recurring),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '🔁 Ulangi tiap bulan',
                                  style: TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  'Dicatat otomatis setiap tanggal ${_date.day} (gaji, sewa, langganan)',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppSwitch(
                            value: _recurring,
                            onChanged: (v) => setState(() => _recurring = v),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                InkWell(
                  onTap: () => setState(() => _advanced = !_advanced),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Kategori & catatan',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        AnimatedRotation(
                          turns: _advanced ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.expand_more_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_advanced) ...[
                  if (_type != 'transfer' && _type != 'refund')
                    AppTextField(
                      controller: _category,
                      label: 'Kategori',
                      onChanged: (_) => setState(() {}),
                    ),
                  if (categories.isNotEmpty &&
                      _type != 'transfer' &&
                      _type != 'refund') ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (label, value) in categories)
                          GestureDetector(
                            onTap: () => setState(() => _category.text = value),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    _category.text.toLowerCase() ==
                                        value.toLowerCase()
                                    ? AppColors.primary.al(0.15)
                                    : AppColors.fill,
                                borderRadius: BorderRadius.circular(50),
                                border: Border.all(
                                  color:
                                      _category.text.toLowerCase() ==
                                          value.toLowerCase()
                                      ? AppColors.primary
                                      : AppColors.cardBorder,
                                ),
                              ),
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _notes,
                    label: 'Catatan (opsional)',
                    singleLine: false,
                    maxLines: 2,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _SuggestionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SuggestionChip(this.icon, this.label);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.cardBorder, width: 1.2),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: AppColors.primary, size: 14),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _ScanSourceButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _ScanSourceButton(this.icon, this.label, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(22),
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 20),
      decoration: BoxDecoration(
        color: color.al(0.1),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.al(0.3)),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}
