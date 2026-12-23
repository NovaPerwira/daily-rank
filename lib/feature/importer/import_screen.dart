import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/nav/nav.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/choices.dart';
import '../../core/ui/components.dart';
import '../../core/ui/image_pick.dart';
import '../../core/ui/pickers.dart';
import '../../core/util/format.dart';
import '../auth/auth_store.dart';
import '../cashflow/cashflow_logic.dart';
import 'amounts_and_dates.dart';
import 'classifier.dart';
import 'import_engine.dart';
import 'import_sources.dart';
import 'import_store.dart';
import 'inbox.dart';

enum _Stage { pick, processing, review, done }

enum _Filter {
  all('Semua'),
  ready('Siap'),
  review('Perlu review'),
  duplicate('Duplikat');

  final String label;
  const _Filter(this.label);
}

const String editedReason = 'Diedit olehmu';

/// Source kept so the file can be re-parsed after the user answers a question (date order, direction).
class _Source {
  final String name;
  final Extracted extracted;
  final Uint8List? bytes;
  const _Source(this.name, this.extracted, this.bytes);
}

bool _matches(_Filter f, ImportedTx t) => switch (f) {
  _Filter.all => true,
  _Filter.ready => t.importable && !t.needsReview && !t.isDuplicate,
  _Filter.review => t.needsReview,
  _Filter.duplicate => t.duplicateOf != null,
};

/// Universal Transaction Importer: Upload → Detect → Parse → Review → Confirm → Daily expense updated.
class ImportScreen extends StatefulWidget {
  const ImportScreen({super.key});
  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  _Stage _stage = _Stage.pick;
  String _progress = '';
  _Source? _source;
  ImportOptions _options = const ImportOptions(maxRows: ImportLimits.maxRows);
  ParseOutput? _output;
  List<ImportedTx> _items = const [];
  List<TransactionModel> _existing = const [];
  String _batchId = newId();
  String? _walletId;
  List<TransactionModel> _saved = const [];
  String? _error;
  bool _askAi = false;
  int _sentToInbox = 0;

  String? get _user => AuthStore.current.userId;

  @override
  void initState() {
    super.initState();
    WalletStore.instance.load();
  }

  void _reparse(_Source src, ImportOptions o) {
    final uid = _user;
    if (uid == null) return;
    final e = src.extracted;
    final receipt = e.kind == SourceKind.image && e.text != null
        ? ImportSources.receiptAsText(e.text!)
        : null;
    ParseOutput out;
    if (e.rows != null) {
      out = ImportEngine.parseTable(
        e.rows!,
        src.name,
        uid,
        _batchId,
        o,
        e.kind.label,
      );
    } else if (receipt != null) {
      out = ImportEngine.parseLines(
        receipt,
        src.name,
        uid,
        _batchId,
        o,
        format: 'Struk (OCR)',
      );
    } else {
      out = ImportEngine.parseText(e.text ?? '', src.name, uid, _batchId, o);
    }
    setState(() {
      _output = out;
      _items = ImportEngine.markDuplicates(out.items, _existing);
      _stage = _Stage.review;
      _askAi = out.items.isEmpty && (e.ocr || e.kind == SourceKind.paste);
    });
  }

  Future<void> _start(
    String name,
    Future<(Extracted, Uint8List?)> Function() load,
  ) async {
    setState(() {
      _error = null;
      _stage = _Stage.processing;
      _progress = 'Mendeteksi format…';
      _batchId = newId();
    });
    try {
      final user = _user;
      if (_existing.isEmpty && user != null)
        _existing = await UserStatsService.getTransactions(user);
      final (extracted, bytes) = await load();
      if (!mounted) return;
      setState(() => _progress = 'Mengenali transaksi…');
      final o = ImportOptions(
        dateOrder: _options.dateOrder,
        decimalSeparator: _options.decimalSeparator,
        defaultDirection: _options.defaultDirection,
        ownAccounts: [
          ...WalletStore.instance.state.pockets.map((p) => p.name),
          'rekening sendiri',
        ],
        memory: await ImportStore.memory(),
        maxRows: _options.maxRows,
      );
      _options = o;
      final src = _Source(name, extracted, bytes);
      _source = src;
      _reparse(src, o);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ArgumentError
              ? '${e.message}'
              : (e is StateError ? e.message : '$e');
          _stage = _Stage.pick;
        });
      }
    }
  }

  Future<void> _pickFile() async {
    final r = await FilePicker.platform.pickFiles(withData: true);
    final f = r?.files.firstOrNull;
    final bytes = f?.bytes;
    if (f == null || bytes == null) return;
    await _start(f.name, () async {
      ImportSources.checkSize(bytes);
      final ex = await ImportSources.extract(
        bytes,
        f.name,
        (s) => mounted ? setState(() => _progress = s) : null,
      );
      return (
        ex,
        ImportSources.detect(bytes, f.name) == SourceKind.image ? bytes : null,
      );
    });
  }

  Future<void> _pickImage(bool camera) async {
    final bytes = await (camera
        ? AppImagePicker.camera(maxWidth: 2400, quality: 92)
        : AppImagePicker.gallery(maxWidth: 2400, quality: 92));
    if (bytes == null) return;
    await _start(
      'foto',
      () async => (
        await ImportSources.extract(
          bytes,
          'foto.jpg',
          (s) => mounted ? setState(() => _progress = s) : null,
        ),
        bytes,
      ),
    );
  }

  Future<void> _paste() async {
    final c = TextEditingController();
    final text = await showFormSheet<String>(
      context,
      'Tempel riwayat transaksi',
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Salin dari mobile banking, e-wallet, email, atau chat lalu tempel di sini.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
            const SizedBox(height: 10),
            AppTextField(
              controller: c,
              hint: '08/10/26 12:31 QRIS WARUNG BALI DB 35.000',
              singleLine: false,
              minLines: 6,
              maxLines: 12,
              maxLength: 50000,
              onChanged: (_) => set(() {}),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              'Proses',
              enabled: c.text.trim().isNotEmpty,
              onPressed: () => Navigator.pop(ctx, c.text),
            ),
          ],
        ),
      ),
    );
    c.dispose();
    if (text == null || text.trim().isEmpty) return;
    await _start(
      'teks tempelan',
      () async => (Extracted(SourceKind.paste, text: text), null),
    );
  }

  Future<void> _confirm() async {
    final uid = _user;
    if (uid == null) return;
    final existingIds = _existing.map((e) => e.id).toSet();
    // Never re-send a row that already exists: undo must only ever remove rows this import created.
    final txs = ImportEngine.toTransactions(
      _items,
      uid,
      WalletStore.encodeNote,
      _walletId,
    ).where((t) => !existingIds.contains(t.id)).toList();
    final savedIds = txs.map((t) => t.id).toSet();
    // Everything else waits in the Inbox — uncertain, unticked, look-alike duplicates and failed rows.
    final waiting = [
      ..._items.where(
        (t) => !savedIds.contains(t.id) && !existingIds.contains(t.id),
      ),
      ...ImportEngine.issuesToInbox(
        _output?.issues ?? const [],
        _source?.name ?? 'import',
        uid,
        _batchId,
      ),
    ];
    if (txs.isEmpty && waiting.isEmpty) {
      Snack.show('Semua transaksi di file ini sudah tercatat');
      return;
    }
    setState(() {
      _stage = _Stage.processing;
      _progress = 'Menyimpan ${txs.length} transaksi…';
    });
    try {
      SaveResult? result;
      if (txs.isNotEmpty) {
        result = await ImportStore.save(
          _batchId,
          _source?.name ?? 'import',
          txs,
          ImportMeta(
            _output?.format ?? '',
            _items.length + (_output?.issues.length ?? 0),
            waiting.length,
            _output?.issues ?? const [],
            {
              for (final t in _items.where((t) => savedIds.contains(t.id)))
                t.id: t.raw,
            },
          ),
        );
      }
      await InboxStore.instance.put(waiting);
      await InboxStore.instance.remove(savedIds);
      for (final t in _items.where((t) => t.include)) {
        if (t.reasons.contains(editedReason) && t.kind == TxKind.expense)
          await ImportStore.rememberCategory(t.description, t.category);
      }
      if (result?.rounded == true)
        Snack.show(
          'Nominal desimal dibulatkan ke rupiah (server belum mendukung desimal — jalankan migrasi import).',
        );
      if (!mounted) return;
      setState(() {
        _sentToInbox = waiting.length;
        _saved = txs;
        _existing = [..._existing, ...txs];
        _stage = _Stage.done;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error =
              'Gagal menyimpan: $e. Coba lagi — transaksi yang sudah tersimpan tidak akan tergandakan.';
          _stage = _Stage.review;
        });
      }
    }
  }

  Future<void> _useAi() async {
    final src = _source;
    final uid = _user;
    if (src == null || uid == null) return;
    setState(() {
      _stage = _Stage.processing;
      _progress = 'Membaca dengan AI…';
    });
    try {
      final text = await ImportSources.aiExtract(src.extracted.text, src.bytes);
      final out = ImportEngine.parseText(
        text,
        src.name,
        uid,
        _batchId,
        _options,
      );
      // AI output is never trusted blindly: every row needs a look before import.
      final reviewed = [
        for (final t in out.items)
          t.copyWith(
            needsReview: true,
            include: false,
            reasons: [...t.reasons, 'Dibaca oleh AI — periksa sebelum impor'],
          ),
      ];
      _output = ParseOutput(
        '${out.format} via AI',
        out.items,
        out.issues,
        out.questions,
        out.dateOrder,
        out.decimalSeparator,
      );
      _items = ImportEngine.markDuplicates(reviewed, _existing);
      _askAi = false;
    } catch (e) {
      _error = 'AI gagal membaca: $e';
    }
    if (mounted) setState(() => _stage = _Stage.review);
  }

  Future<void> _undo(ImportBatch b) async {
    try {
      final n = await ImportStore.undo(b);
      _existing = _existing.where((e) => !b.ids.contains(e.id)).toList();
      Snack.show('Import "${b.file}" dibatalkan ($n transaksi dihapus)');
    } catch (e) {
      Snack.show(
        'Gagal membatalkan import. ${friendlyError(e)}.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _items
        .where(
          (t) =>
              t.include && t.importable && !_existing.any((e) => e.id == t.id),
        )
        .length;
    return ListenableBuilder(
      listenable: WalletStore.instance,
      builder: (context, _) {
        final w = WalletStore.instance.state;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppTopBar(
            'Impor Transaksi',
            onBack: () => _stage == _Stage.review
                ? setState(() => _stage = _Stage.pick)
                : AppNav.popOr(Routes.cashflow),
          ),
          bottomNavigationBar: _stage == _Stage.review
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: PrimaryButton(
                      count > 0
                          ? 'Impor $count · sisanya ke Inbox'
                          : 'Simpan semua ke Inbox',
                      onPressed: _confirm,
                    ),
                  ),
                )
              : null,
          body: switch (_stage) {
            _Stage.pick => _PickStage(
              error: _error,
              onFile: _pickFile,
              onGallery: () => _pickImage(false),
              onCamera: () => _pickImage(true),
              onPaste: _paste,
              onUndo: _undo,
            ),
            _Stage.processing => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: AppColors.primary),
                  const SizedBox(height: 16),
                  Text(
                    _progress,
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            _Stage.review => _ReviewStage(
              output: _output!,
              items: _items,
              existingIds: _existing.map((e) => e.id).toSet(),
              error: _error,
              wallets: [
                for (final p in w.pockets) (p.id, '${p.emoji} ${p.name}'),
              ],
              walletId: _walletId,
              onWallet: (id) => setState(() => _walletId = id),
              categories: {
                ...w.expenseCategories.map((c) => c.name),
                ...w.incomeCategories.map((c) => c.name),
              }.toList(),
              askAi: _askAi,
              onItems: (v) => setState(() => _items = v),
              onAnswerDateOrder: (o) {
                final s = _source;
                if (s == null) return;
                _options = ImportOptions(
                  dateOrder: o,
                  decimalSeparator: _options.decimalSeparator,
                  defaultDirection: _options.defaultDirection,
                  ownAccounts: _options.ownAccounts,
                  memory: _options.memory,
                  maxRows: _options.maxRows,
                );
                _reparse(s, _options);
              },
              onAnswerDirection: (d) {
                final s = _source;
                if (s == null) return;
                _options = ImportOptions(
                  dateOrder: _options.dateOrder,
                  decimalSeparator: _options.decimalSeparator,
                  defaultDirection: d,
                  ownAccounts: _options.ownAccounts,
                  memory: _options.memory,
                  maxRows: _options.maxRows,
                );
                _reparse(s, _options);
              },
              onUseAi: _useAi,
            ),
            _Stage.done => _DoneStage(
              saved: _saved,
              file: _source?.name ?? '',
              sentToInbox: _sentToInbox,
              onInbox: () => AppNav.push(Routes.inbox),
              onHome: () => AppNav.go(Routes.dashboard),
              onAgain: () => setState(() {
                _stage = _Stage.pick;
                _items = const [];
              }),
            ),
          },
        );
      },
    );
  }
}

class _PickStage extends StatefulWidget {
  final String? error;
  final VoidCallback onFile, onGallery, onCamera, onPaste;
  final Future<void> Function(ImportBatch) onUndo;
  const _PickStage({
    required this.error,
    required this.onFile,
    required this.onGallery,
    required this.onCamera,
    required this.onPaste,
    required this.onUndo,
  });
  @override
  State<_PickStage> createState() => _PickStageState();
}

class _PickStageState extends State<_PickStage> {
  List<ImportBatch> _history = const [];

  @override
  void initState() {
    super.initState();
    ImportStore.history().then((h) {
      if (mounted) setState(() => _history = h.reversed.toList());
    });
  }

  Future<void> _askUndo(ImportBatch b) async {
    final ok = await confirmDialog(
      context,
      title: 'Batalkan import?',
      message:
          '${b.count} transaksi dari "${b.file}" akan dihapus. Transaksi lain tidak terpengaruh.',
      confirmLabel: 'Hapus ${b.count} transaksi',
      cancelLabel: 'Tidak',
      destructive: true,
    );
    if (!ok) return;
    setState(() => _history = _history.where((e) => e != b).toList());
    await widget.onUndo(b);
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      Text(
        'Impor riwayat transaksi dari mana saja',
        style: TextStyle(
          color: AppColors.textPrimary,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      Text(
        'Transaksi masuk ke tanggal aslinya. Kamu selalu mengecek dulu sebelum disimpan.',
        style: TextStyle(color: AppColors.textMuted, fontSize: 12),
      ),
      const SizedBox(height: 12),
      if (widget.error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            '⚠️ ${widget.error}',
            style: TextStyle(color: AppColors.danger, fontSize: 13),
          ),
        ),
      _SourceCard(
        Icons.upload_file_rounded,
        'File',
        'CSV, TSV, TXT, Excel (.xlsx/.xls), JSON, PDF rekening koran',
        widget.onFile,
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: _SourceCard(
              Icons.photo_camera_outlined,
              'Foto',
              'Struk / mutasi',
              widget.onCamera,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _SourceCard(
              Icons.photo_library_outlined,
              'Galeri',
              'Screenshot',
              widget.onGallery,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      _SourceCard(
        Icons.content_paste_rounded,
        'Tempel teks',
        'Dari m-banking, e-wallet, email',
        widget.onPaste,
      ),
      const SizedBox(height: 12),
      Text(
        '🔒 Dibaca di perangkatmu (parser + OCR lokal). Data hanya dikirim ke AI kalau kamu menyetujuinya. Maks ${ImportLimits.maxBytes ~/ 1024 ~/ 1024} MB · ${ImportLimits.maxPdfPages} halaman PDF.',
        style: TextStyle(
          color: AppColors.textMuted,
          fontSize: 11,
          height: 1.35,
        ),
      ),
      if (_history.isNotEmpty) ...[
        const SizedBox(height: 12),
        Text(
          'Riwayat import',
          style: TextStyle(
            color: AppColors.textSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        for (final b in _history)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          b.file,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${b.at.replaceFirst('T', ' ')} · ${b.count} transaksi · ${formatIdrCompact(b.expense)} pengeluaran',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _askUndo(b),
                    child: Text(
                      'Batalkan',
                      style: TextStyle(color: AppColors.danger),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ],
  );
}

class _SourceCard extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  const _SourceCard(this.icon, this.title, this.subtitle, this.onTap);
  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    child: Row(
      children: [
        IconBadge(icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReviewStage extends StatefulWidget {
  final ParseOutput output;
  final List<ImportedTx> items;
  final Set<String> existingIds;
  final String? error;
  final List<(String, String)> wallets;
  final String? walletId;
  final ValueChanged<String?> onWallet;
  final List<String> categories;
  final bool askAi;
  final ValueChanged<List<ImportedTx>> onItems;
  final ValueChanged<DateOrder> onAnswerDateOrder;
  final ValueChanged<int> onAnswerDirection;
  final VoidCallback onUseAi;
  const _ReviewStage({
    required this.output,
    required this.items,
    required this.existingIds,
    required this.error,
    required this.wallets,
    required this.walletId,
    required this.onWallet,
    required this.categories,
    required this.askAi,
    required this.onItems,
    required this.onAnswerDateOrder,
    required this.onAnswerDirection,
    required this.onUseAi,
  });
  @override
  State<_ReviewStage> createState() => _ReviewStageState();
}

class _ReviewStageState extends State<_ReviewStage> {
  _Filter _filter = _Filter.all;
  String? _categoryFilter;
  bool _aiConsent = false;

  bool _same(ImportedTx a, ImportedTx b) => a.id == b.id && a.line == b.line;

  Future<void> _bulkCategory(List<ImportedTx> shown) async {
    final c = await showFormSheet<String>(
      context,
      'Ubah kategori ${shown.length} transaksi',
      builder: (ctx) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in widget.categories)
            SizedBox(
              width: 110,
              child: TonalButton(c, onPressed: () => Navigator.pop(ctx, c)),
            ),
        ],
      ),
    );
    if (c == null) return;
    widget.onItems([
      for (final t in widget.items)
        if (shown.any((s) => _same(s, t)) && t.kind == TxKind.expense)
          t.copyWith(
            category: c,
            reasons: [
              ...t.reasons.where((r) => r != 'Kategori belum jelas'),
              editedReason,
            ],
            needsReview: t.date == null || t.amount == null,
          )
        else
          t,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final output = widget.output;
    final shown = items
        .where(
          (t) =>
              _matches(_filter, t) &&
              (_categoryFilter == null || t.category == _categoryFilter),
        )
        .toList();
    final cats = items.map((t) => t.category).toSet().toList();
    final hasTransferQ = items.any(
      (t) => t.reasons.any((r) => r.startsWith('Transfer')),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Summary(output, items),
        if (widget.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              '⚠️ ${widget.error}',
              style: TextStyle(color: AppColors.danger, fontSize: 13),
            ),
          ),
        if (output.questions.contains(ImportQuestion.dateOrder))
          _QuestionCard(
            'Tanggal di file ini memakai format apa?',
            'Contoh dari file: ${(items.where((t) => t.date != null).firstOrNull?.raw ?? '').characters.take(40)}',
            [
              TonalButton(
                'DD/MM/YYYY',
                onPressed: () => widget.onAnswerDateOrder(DateOrder.dmy),
              ),
              TonalButton(
                'MM/DD/YYYY',
                onPressed: () => widget.onAnswerDateOrder(DateOrder.mdy),
              ),
            ],
          ),
        if (output.questions.contains(ImportQuestion.direction))
          _QuestionCard(
            'Nominal di file ini uang keluar atau masuk?',
            'File tidak menandai debit/kredit.',
            [
              TonalButton(
                'Semua keluar',
                onPressed: () => widget.onAnswerDirection(-1),
              ),
              TonalButton(
                'Semua masuk',
                onPressed: () => widget.onAnswerDirection(1),
              ),
            ],
          ),
        if (hasTransferQ)
          _QuestionCard(
            'Ada transfer yang tujuannya belum jelas',
            'Kalau tujuannya rekening/e-wallet milikmu, tandai sebagai Transfer supaya tidak dihitung pengeluaran.',
            [
              TonalButton(
                'Semua transfer = antar rekeningku',
                onPressed: () {
                  widget.onItems([
                    for (final t in items)
                      if (t.reasons.any((r) => r.startsWith('Transfer')))
                        t.copyWith(
                          kind: TxKind.transfer,
                          category: 'Transfer',
                          needsReview: false,
                          include: t.importable && !t.isDuplicate,
                          reasons: t.reasons
                              .where((r) => !r.startsWith('Transfer'))
                              .toList(),
                        )
                      else
                        t,
                  ]);
                },
              ),
            ],
          ),
        if (widget.askAi)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: AppCard(
              border: AppColors.warning.al(0.4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Parser lokal belum menemukan transaksi',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    'Kamu bisa mencoba membaca dengan AI. Isi file/gambar ini akan dikirim ke penyedia AI (Google Gemini/OpenRouter) hanya untuk diekstrak.',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 12,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InkWell(
                    onTap: () => setState(() => _aiConsent = !_aiConsent),
                    child: Row(
                      children: [
                        Icon(
                          _aiConsent
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Saya setuju data ini dikirim ke AI',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  PrimaryButton(
                    'Baca dengan AI',
                    height: 44,
                    enabled: _aiConsent,
                    onPressed: widget.onUseAi,
                  ),
                ],
              ),
            ),
          ),
        if (widget.wallets.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Masukkan ke akun',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ChipRow<String?>(
              options: [null, ...widget.wallets.map((w) => w.$1)],
              selected: widget.walletId,
              label: (id) =>
                  widget.wallets.where((w) => w.$1 == id).firstOrNull?.$2 ??
                  'Tanpa akun',
              onSelect: widget.onWallet,
            ),
          ),
        ],
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ChipRow<_Filter>(
            options: _Filter.values,
            selected: _filter,
            label: (f) =>
                '${f.label} (${items.where((t) => _matches(f, t)).length})',
            onSelect: (f) => setState(() => _filter = f),
          ),
        ),
        if (cats.length > 1) ...[
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ChipRow<String?>(
              options: [null, ...cats],
              selected: _categoryFilter,
              label: (c) => c ?? 'Semua kategori',
              onSelect: (c) => setState(() => _categoryFilter = c),
            ),
          ),
        ],
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              TonalButton(
                'Pilih semua (${shown.where((t) => t.importable).length})',
                expand: false,
                onPressed: () => widget.onItems([
                  for (final t in items)
                    if (shown.any((s) => _same(s, t)) && t.importable)
                      t.copyWith(include: true)
                    else
                      t,
                ]),
              ),
              const SizedBox(width: 8),
              TonalButton(
                'Kosongkan',
                expand: false,
                onPressed: () => widget.onItems([
                  for (final t in items)
                    if (shown.any((s) => _same(s, t)))
                      t.copyWith(include: false)
                    else
                      t,
                ]),
              ),
              const SizedBox(width: 8),
              TonalButton(
                'Lewati duplikat',
                expand: false,
                onPressed: () => widget.onItems([
                  for (final t in items)
                    if (t.isDuplicate) t.copyWith(include: false) else t,
                ]),
              ),
              const SizedBox(width: 8),
              TonalButton(
                'Ubah kategori…',
                expand: false,
                onPressed: () => _bulkCategory(shown),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (final t in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ImportRow(
              t,
              alreadySaved: widget.existingIds.contains(t.id),
              onToggle: () => widget.onItems([
                for (final x in items)
                  if (_same(x, t))
                    x.copyWith(include: !x.include && x.importable)
                  else
                    x,
              ]),
              onEdit: () async {
                final updated = await showImportEditSheet(
                  context,
                  t,
                  widget.categories,
                );
                if (updated != null)
                  widget.onItems([
                    for (final x in items)
                      if (_same(x, t)) updated else x,
                  ]);
              },
            ),
          ),
        if (output.issues.isNotEmpty) ...[
          Text(
            'Gagal diproses (${output.issues.length})',
            style: TextStyle(
              color: AppColors.danger,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          for (final i in output.issues.take(50))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Baris ${i.line}: ${i.reason} — ${i.raw.characters.take(80)}',
                style: TextStyle(color: AppColors.textMuted, fontSize: 11),
              ),
            ),
        ],
        const SizedBox(height: 40),
      ],
    );
  }
}

class _Summary extends StatelessWidget {
  final ParseOutput o;
  final List<ImportedTx> items;
  const _Summary(this.o, this.items);

  double _sum(TxKind k) => items
      .where((t) => t.kind == k && t.amount != null)
      .fold(0.0, (a, t) => a + t.amount!);

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${o.format} · ${items.length} transaksi ditemukan',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            _Stat(
              'Pengeluaran',
              formatIdrCompact(_sum(TxKind.expense) - _sum(TxKind.refund)),
              AppColors.danger,
            ),
            _Stat(
              'Pemasukan',
              formatIdrCompact(_sum(TxKind.income)),
              AppColors.xpGreen,
            ),
            _Stat(
              'Transfer',
              '${items.where((t) => t.kind == TxKind.transfer).length}',
              AppColors.textPrimary,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            _Stat(
              'Perlu review',
              '${items.where((t) => t.needsReview).length}',
              AppColors.warning,
            ),
            _Stat(
              'Potensi duplikat',
              '${items.where((t) => t.isDuplicate).length}',
              AppColors.textPrimary,
            ),
            _Stat('Gagal', '${o.issues.length}', AppColors.textPrimary),
          ],
        ),
      ],
    ),
  );
}

class _Stat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Stat(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
        Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
      ],
    ),
  );
}

class _QuestionCard extends StatelessWidget {
  final String title, subtitle;
  final List<Widget> buttons;
  const _QuestionCard(this.title, this.subtitle, this.buttons);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: AppCard(
      border: AppColors.primary.al(0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '❓ $title',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            subtitle,
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: buttons),
        ],
      ),
    ),
  );
}

class ImportRow extends StatelessWidget {
  final ImportedTx t;
  final bool alreadySaved;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  const ImportRow(
    this.t, {
    super.key,
    required this.alreadySaved,
    required this.onToggle,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final color = switch (t.kind) {
      TxKind.income || TxKind.refund => AppColors.xpGreen,
      TxKind.expense => AppColors.textPrimary,
      _ => AppColors.textMuted,
    };
    final flags = <String>[
      if (alreadySaved)
        'Sudah pernah diimpor'
      else if (t.isDuplicate)
        'Mirip transaksi yang sudah ada',
      if (t.duplicateOf == dupInFile) 'Sama dengan baris lain di file',
      ...t.reasons.where((r) => r != editedReason),
    ];
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onEdit,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: t.needsReview
                ? AppColors.warning.al(0.5)
                : AppColors.cardBorder,
          ),
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: t.importable && !alreadySaved ? onToggle : null,
              child: Icon(
                t.include
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                color: t.include ? AppColors.primary : AppColors.textMuted,
                size: 24,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    [
                      t.date != null
                          ? Dates.id(t.date!, 'd MMM yyyy')
                          : '⚠️ tanpa tanggal',
                      t.kind.label,
                      t.category,
                      '${(t.confidence * 100).toInt()}%',
                    ].join(' · '),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                  ),
                  if (flags.isNotEmpty)
                    Text(
                      flags.join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.warning, fontSize: 11),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Text(
              t.amount != null
                  ? '${t.kind == TxKind.expense ? '-' : ''}${idrGroup(t.amount!)}'
                  : '?',
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<ImportedTx?> showImportEditSheet(
  BuildContext context,
  ImportedTx t,
  List<String> categories,
) => showFormSheet<ImportedTx>(
  context,
  'Periksa transaksi',
  builder: (ctx) => _ImportEditForm(t, categories),
);

class _ImportEditForm extends StatefulWidget {
  final ImportedTx t;
  final List<String> categories;
  const _ImportEditForm(this.t, this.categories);
  @override
  State<_ImportEditForm> createState() => _ImportEditFormState();
}

class _ImportEditFormState extends State<_ImportEditForm> {
  late DateTime? _date = widget.t.date;
  late String _desc = widget.t.description;
  late String _amount = widget.t.amount == null
      ? ''
      : widget.t.amount!.round().toString();
  late TxKind _kind = widget.t.kind;
  late String _category = widget.t.category;

  void _save() {
    final t = widget.t;
    final value = double.tryParse(_amount);
    final cat = switch (_kind) {
      TxKind.transfer => 'Transfer',
      TxKind.refund => 'Refund',
      _ => _category,
    };
    Navigator.pop(
      context,
      t.copyWith(
        date: _date,
        description: _desc.trim().isEmpty ? t.description : _desc,
        amount: value,
        kind: _kind,
        category: cat,
        direction: switch (_kind) {
          TxKind.income || TxKind.refund => 1,
          TxKind.expense => -1,
          _ => t.direction,
        },
        // The user has looked at it: no longer needs review, include when complete.
        needsReview: _date == null || value == null || value <= 0,
        reasons: (cat != t.category || _kind != t.kind)
            ? [editedReason]
            : <String>[],
        include: _date != null && value != null && value > 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cats = widget.categories.contains(_category)
        ? widget.categories
        : [_category, ...widget.categories];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Rows from notifications keep no original text.
        if (widget.t.raw.isNotEmpty) ...[
          Text(
            'Baris asli: ${widget.t.raw.characters.take(160)}',
            style: TextStyle(color: AppColors.textMuted, fontSize: 11),
          ),
          const SizedBox(height: 10),
        ],
        TonalButton(
          _date != null
              ? '📅 ${Dates.id(_date!, 'd MMMM yyyy')}'
              : '📅 Pilih tanggal transaksi',
          onPressed: () async {
            final d = await pickAppDate(context, _date ?? Dates.today());
            if (d != null) setState(() => _date = d);
          },
        ),
        const SizedBox(height: 10),
        AppTextField(
          initialValue: _desc,
          label: 'Keterangan',
          maxLength: 200,
          onChanged: (v) => _desc = v,
        ),
        const SizedBox(height: 10),
        MoneyInput(
          value: _amount,
          label: 'Nominal',
          onChanged: (v) => _amount = v,
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ChipRow<TxKind>(
            options: TxKind.values.where((k) => k != TxKind.unknown).toList(),
            selected: _kind,
            label: (k) => k.label,
            onSelect: (k) => setState(() => _kind = k),
          ),
        ),
        if (_kind == TxKind.expense || _kind == TxKind.income) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ChipRow<String>(
              options: cats,
              selected: _category,
              label: (c) => c,
              onSelect: (c) => setState(() => _category = c),
            ),
          ),
        ],
        const SizedBox(height: 16),
        PrimaryButton('Simpan & sertakan', onPressed: _save),
      ],
    );
  }
}

class _DoneStage extends StatelessWidget {
  final List<TransactionModel> saved;
  final String file;
  final int sentToInbox;
  final VoidCallback onInbox, onHome, onAgain;
  const _DoneStage({
    required this.saved,
    required this.file,
    required this.sentToInbox,
    required this.onInbox,
    required this.onHome,
    required this.onAgain,
  });

  @override
  Widget build(BuildContext context) {
    final days = ImportEngine.dailyExpenses(saved);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        AppCard(
          border: AppColors.xpGreen.al(0.4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '✅ ${saved.length} transaksi diimpor',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Dari "$file". Dashboard & laporan sudah memakai data ini.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        if (sentToInbox > 0) ...[
          const SizedBox(height: 10),
          AppCard(
            onTap: onInbox,
            border: AppColors.warning.al(0.4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '📥 $sentToInbox transaksi menunggu di Inbox',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Belum yakin atau belum dipilih — tidak ada yang hilang. Lanjutkan kapan saja.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
        if (days.isNotEmpty) ...[
          const SizedBox(height: 10),
          AppCard(
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Tanggal',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        'Pengeluaran',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    Text(
                      'Transaksi',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                for (final d in days.take(31))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            Dates.id(d.date, 'd MMMM'),
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Rp${idrGroup(d.expense)}',
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '${d.count}',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        PrimaryButton('Lihat di Home', onPressed: onHome),
        const SizedBox(height: 8),
        TonalButton('Impor file lain', onPressed: onAgain),
      ],
    );
  }
}
