import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

import '../../core/model/models.dart';
import '../../core/util/format.dart';
import 'amounts_and_dates.dart';
import 'classifier.dart';
import 'tables.dart';

/// Version-3 (MD5, name based) UUID from raw bytes, the same as java.util.UUID.nameUUIDFromBytes.
String nameUuidFromBytes(List<int> bytes) {
  final d = md5.convert(bytes).bytes.toList();
  d[6] = (d[6] & 0x0f) | 0x30;
  d[8] = (d[8] & 0x3f) | 0x80;
  String hex(int from, int to) => d
      .sublist(from, to)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

const String dupInFile = 'file';

/// Universal transaction schema produced by every importer source.
class ImportedTx {
  /// Deterministic: the same row of the same file always gets the same id (idempotent re-import).
  final String id;
  final int line;
  final String raw;
  final DateTime? date;
  final ClockTime? time;
  final String description;
  final String? merchant;
  final double? amount;

  /// -1 out, +1 in, 0 unknown — kept so a transfer can be stored on the right side.
  final int direction;
  final TxKind kind;
  final String category;
  final String? account;
  final String currency;
  final String? reference;
  final String sourceFile;
  final String batchId;
  final double confidence;
  final bool needsReview;
  final List<String> reasons;

  /// Existing transaction id this looks like, "file" for a repeat inside this file, or null.
  final String? duplicateOf;
  final bool include;

  const ImportedTx({
    required this.id,
    required this.line,
    required this.raw,
    required this.date,
    required this.time,
    required this.description,
    required this.merchant,
    required this.amount,
    required this.direction,
    required this.kind,
    required this.category,
    required this.account,
    required this.currency,
    required this.reference,
    required this.sourceFile,
    required this.batchId,
    required this.confidence,
    required this.needsReview,
    required this.reasons,
    this.duplicateOf,
    this.include = true,
  });

  bool get isDuplicate => duplicateOf != null && duplicateOf != dupInFile;

  /// Ready to save without asking: complete, unambiguous, not a duplicate.
  bool get importable =>
      date != null && amount != null && amount! > 0 && kind != TxKind.unknown;

  ImportedTx copyWith({
    Object? date = _keep,
    String? description,
    Object? amount = _keep,
    int? direction,
    TxKind? kind,
    String? category,
    bool? needsReview,
    List<String>? reasons,
    Object? duplicateOf = _keep,
    bool? include,
  }) => ImportedTx(
    id: id,
    line: line,
    raw: raw,
    date: identical(date, _keep) ? this.date : date as DateTime?,
    time: time,
    description: description ?? this.description,
    merchant: merchant,
    amount: identical(amount, _keep) ? this.amount : amount as double?,
    direction: direction ?? this.direction,
    kind: kind ?? this.kind,
    category: category ?? this.category,
    account: account,
    currency: currency,
    reference: reference,
    sourceFile: sourceFile,
    batchId: batchId,
    confidence: confidence,
    needsReview: needsReview ?? this.needsReview,
    reasons: reasons ?? this.reasons,
    duplicateOf: identical(duplicateOf, _keep)
        ? this.duplicateOf
        : duplicateOf as String?,
    include: include ?? this.include,
  );
}

const Object _keep = Object();

class ImportIssue {
  final int line;
  final String raw;
  final String reason;
  const ImportIssue(this.line, this.raw, this.reason);
}

enum ImportQuestion { dateOrder, direction }

class ImportOptions {
  final DateOrder? dateOrder;
  final String? decimalSeparator;

  /// Applied to rows with no in/out information once the user answers: -1 all out, +1 all in.
  final int defaultDirection;
  final List<String> ownAccounts;
  final Map<String, String> memory;
  final int maxRows;
  const ImportOptions({
    this.dateOrder,
    this.decimalSeparator,
    this.defaultDirection = 0,
    this.ownAccounts = const [],
    this.memory = const {},
    this.maxRows = 5000,
  });

  ImportOptions copyWith({
    DateOrder? dateOrder,
    String? decimalSeparator,
    int? defaultDirection,
    List<String>? ownAccounts,
    Map<String, String>? memory,
  }) => ImportOptions(
    dateOrder: dateOrder ?? this.dateOrder,
    decimalSeparator: decimalSeparator ?? this.decimalSeparator,
    defaultDirection: defaultDirection ?? this.defaultDirection,
    ownAccounts: ownAccounts ?? this.ownAccounts,
    memory: memory ?? this.memory,
    maxRows: maxRows,
  );
}

class ParseOutput {
  final String format;
  final List<ImportedTx> items;
  final List<ImportIssue> issues;
  final Set<ImportQuestion> questions;
  final DateOrder dateOrder;
  final String? decimalSeparator;
  const ParseOutput(
    this.format,
    this.items,
    this.issues,
    this.questions,
    this.dateOrder,
    this.decimalSeparator,
  );
}

class DayTotal {
  final DateTime date;
  final double expense;
  final int count;
  const DayTotal(this.date, this.expense, this.count);
}

final RegExp _summaryLine = RegExp(
  r'\b(saldo awal|saldo akhir|opening balance|closing balance|beginning balance|ending balance|total (debit|debet|kredit|credit|mutasi)|mutasi (debet|kredit)|grand total|subtotal)\b',
  caseSensitive: false,
);

class _Draft {
  final int line;
  final String raw;
  final ParsedDate? date;
  final String description;
  final ParsedAmount? amount;
  final String? explicitType;
  final String? account;
  final String? reference;
  final String? category;
  final bool dateUnreadable;
  const _Draft(
    this.line,
    this.raw,
    this.date,
    this.description,
    this.amount,
    this.explicitType,
    this.account,
    this.reference,
    this.category,
    this.dateUnreadable,
  );

  _Draft copyWith({String? raw, String? description, ParsedAmount? amount}) =>
      _Draft(
        line,
        raw ?? this.raw,
        date,
        description ?? this.description,
        amount ?? this.amount,
        explicitType,
        account,
        reference,
        category,
        dateUnreadable,
      );
}

class ImportEngine {
  ImportEngine._();

  // ── Entry points ────────────────────────────────────────────────────────

  /// Delimited text (CSV/TSV/semicolon/pipe) is read as a table, anything else line by line.
  static ParseOutput parseText(
    String text,
    String sourceFile,
    String userId,
    String batchId, [
    ImportOptions o = const ImportOptions(),
  ]) {
    final delimiter = detectDelimiter(text);
    if (delimiter != null) {
      final rows = splitDelimited(text, delimiter);
      final layout = detectLayout(rows);
      if (layout.roles.containsKey(ColumnRole.date) &&
          [
            ColumnRole.amount,
            ColumnRole.debit,
            ColumnRole.credit,
          ].any(layout.roles.containsKey)) {
        final format = switch (delimiter) {
          '\t' => 'TSV',
          ';' => 'CSV (;)',
          '|' => 'Teks (|)',
          _ => 'CSV',
        };
        return parseTable(rows, sourceFile, userId, batchId, o, format);
      }
    }
    return parseLines(text, sourceFile, userId, batchId, o);
  }

  static ParseOutput parseTable(
    List<List<String>> rows,
    String sourceFile,
    String userId,
    String batchId,
    ImportOptions o,
    String format,
  ) {
    final layout = detectLayout(rows);
    final r = layout.roles;
    final start = (layout.headerRow ?? -1) + 1;
    final data = rows.skip(start).take(o.maxRows).toList();
    String cell(List<String> row, ColumnRole role) {
      final i = r[role];
      if (i == null || i >= row.length) return '';
      return row[i].trim();
    }

    final dateCells = data.map((row) => cell(row, ColumnRole.date)).toList();
    final (order, ambiguous) = o.dateOrder != null
        ? (o.dateOrder!, false)
        : DateParser.detectOrder([
            for (final c in dateCells) ...DateParser.numericTokens(c).take(1),
          ]);
    final amountCells = [
      for (final row in data)
        for (final role in [
          ColumnRole.amount,
          ColumnRole.debit,
          ColumnRole.credit,
        ])
          cell(row, role),
    ].where((c) => c.trim().isNotEmpty).toList();
    final decimal =
        o.decimalSeparator ?? AmountParser.detectDecimalSeparator(amountCells);
    final year = DateParser.findYear(dateCells.join(' '));

    final drafts = <_Draft>[];
    final issues = <ImportIssue>[];
    for (var i = 0; i < data.length; i++) {
      final row = data[i];
      final lineNo = start + i + 1;
      final raw = row.join(' | ');
      if (row.every((c) => c.trim().isEmpty)) continue;
      if (_summaryLine.hasMatch(raw)) continue;
      try {
        final dateRaw = cell(row, ColumnRole.date);
        var parsedDate = DateParser.parse(
          '$dateRaw ${cell(row, ColumnRole.time)}',
          order: order,
          fallbackYear: year,
        );
        if (parsedDate == null) {
          final serial = double.tryParse(dateRaw);
          final d = serial == null ? null : DateParser.fromExcelSerial(serial);
          if (d != null) parsedDate = ParsedDate(d, null, false);
        }
        var debit = AmountParser.parse(cell(row, ColumnRole.debit), decimal);
        if (debit != null && debit.value == 0) debit = null;
        var credit = AmountParser.parse(cell(row, ColumnRole.credit), decimal);
        if (credit != null && credit.value == 0) credit = null;
        final typeCell = cell(row, ColumnRole.type);
        final amountCell = cell(row, ColumnRole.amount);
        ParsedAmount? amount;
        if (debit != null && credit == null) {
          amount = debit.copyWith(direction: -1);
        } else if (credit != null && debit == null) {
          amount = credit.copyWith(direction: 1);
        } else if (debit != null && credit != null) {
          amount = null;
        } else {
          amount = AmountParser.parse(
            '$amountCell ${_typeMarker(typeCell)}',
            decimal,
          );
        }
        var desc = cell(row, ColumnRole.description);
        if (desc.trim().isEmpty) {
          final used = r.values.toSet();
          desc = [
            for (var k = 0; k < row.length; k++)
              if (!used.contains(k) && row[k].runes.any(_isLetter)) row[k],
          ].join(' ');
        }
        if (amount == null && dateRaw.isEmpty && desc.trim().isEmpty) continue;
        if (amount == null) {
          issues.add(
            ImportIssue(
              lineNo,
              raw,
              (debit != null && credit != null)
                  ? 'Debit dan kredit terisi bersamaan'
                  : 'Nominal tidak ditemukan',
            ),
          );
          continue;
        }
        drafts.add(
          _Draft(
            lineNo,
            raw,
            parsedDate,
            desc,
            amount,
            typeCell.isEmpty ? null : typeCell,
            cell(row, ColumnRole.account).isEmpty
                ? null
                : cell(row, ColumnRole.account),
            cell(row, ColumnRole.reference).isEmpty
                ? null
                : cell(row, ColumnRole.reference),
            cell(row, ColumnRole.category).isEmpty
                ? null
                : cell(row, ColumnRole.category),
            dateRaw.isNotEmpty && parsedDate == null,
          ),
        );
      } catch (e) {
        issues.add(ImportIssue(lineNo, raw, 'Baris rusak: $e'));
      }
    }
    return _finish(
      format,
      drafts,
      issues,
      order,
      ambiguous,
      decimal,
      sourceFile,
      userId,
      batchId,
      o,
    );
  }

  static bool _isLetter(int r) {
    final c = String.fromCharCode(r);
    return c.toLowerCase() != c.toUpperCase();
  }

  /// Unstructured text (mobile-banking copy/paste, OCR of statements/screenshots):
  /// one transaction per dated line, continuation lines are merged into the description.
  static ParseOutput parseLines(
    String text,
    String sourceFile,
    String userId,
    String batchId,
    ImportOptions o, {
    String format = 'Teks',
  }) {
    final lines = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .take(o.maxRows * 2)
        .toList();
    final firstDates = <(int, int)>[];
    for (final l in lines) {
      final t = DateParser.numericTokens(
        l.length > 14 ? l.substring(0, 14) : l,
      );
      if (t.isNotEmpty) firstDates.add(t.first);
    }
    final (order, ambiguous) = o.dateOrder != null
        ? (o.dateOrder!, false)
        : DateParser.detectOrder(firstDates);
    final tokens = [
      for (final l in lines)
        ...AmountParser.token.allMatches(l).map((m) => m.group(0)!),
    ];
    final decimal =
        o.decimalSeparator ?? AmountParser.detectDecimalSeparator(tokens);
    final year = DateParser.findYear(text);
    final hasBalanceColumn = RegExp(
      r'\b(saldo|balance)\b',
      caseSensitive: false,
    ).hasMatch(text);

    final drafts = <_Draft>[];
    final issues = <ImportIssue>[];
    _Draft? pending;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final lineNo = i + 1;
      if (_summaryLine.hasMatch(line)) continue;
      final dateMatch = _findDate(line, order, year);
      final rest = dateMatch == null
          ? line
          : _stripClock(
              line.replaceRange(dateMatch.$1.$1, dateMatch.$1.$2, ''),
            );
      final amount = _findAmount(rest, decimal, hasBalanceColumn);
      final desc = _cleanDescription(
        amount == null
            ? rest
            : rest.replaceRange(amount.$2.$1, amount.$2.$2, ''),
      );
      if (dateMatch != null) {
        final p = pending;
        if (p != null) {
          if (p.amount != null) {
            drafts.add(p);
          } else {
            issues.add(ImportIssue(p.line, p.raw, 'Nominal tidak ditemukan'));
          }
        }
        pending = _Draft(
          lineNo,
          line,
          dateMatch.$2,
          desc,
          amount?.$1,
          null,
          null,
          _extractReference(line),
          null,
          false,
        );
      } else if (amount != null && pending != null && pending.amount == null) {
        pending = pending.copyWith(
          amount: amount.$1,
          description: [
            pending.description,
            desc,
          ].where((e) => e.trim().isNotEmpty).join(' '),
          raw: '${pending.raw} / $line',
        );
      } else if (amount != null) {
        final p = pending;
        if (p != null && p.amount != null) drafts.add(p);
        // Amount without any date: keep it, but never invent a date.
        pending = _Draft(
          lineNo,
          line,
          null,
          desc,
          amount.$1,
          null,
          null,
          _extractReference(line),
          null,
          false,
        );
      } else if (pending != null &&
          desc.trim().isNotEmpty &&
          desc.length < 80) {
        final merged = '${pending.description} $desc'.trim();
        pending = pending.copyWith(
          description: merged.length > 200 ? merged.substring(0, 200) : merged,
        );
      }
    }
    final p = pending;
    if (p != null) {
      if (p.amount != null) {
        drafts.add(p);
      } else {
        issues.add(ImportIssue(p.line, p.raw, 'Nominal tidak ditemukan'));
      }
    }
    return _finish(
      format,
      drafts,
      issues,
      order,
      ambiguous,
      decimal,
      sourceFile,
      userId,
      batchId,
      o,
    );
  }

  // ── Shared normalisation ────────────────────────────────────────────────

  static ParseOutput _finish(
    String format,
    List<_Draft> drafts,
    List<ImportIssue> issues,
    DateOrder order,
    bool ambiguous,
    String? decimal,
    String sourceFile,
    String userId,
    String batchId,
    ImportOptions o,
  ) {
    final anyDirection = drafts.any(
      (d) => (d.amount?.direction ?? 0) != 0 || d.explicitType != null,
    );
    final occurrences = <String, int>{};
    final items = <ImportedTx>[];
    for (final d in drafts) {
      final dirRaw = d.amount?.direction ?? 0;
      final direction = dirRaw != 0 ? dirRaw : o.defaultDirection;
      final c = classify(
        d.description,
        direction,
        ownAccounts: o.ownAccounts,
        memory: o.memory,
        explicitType: d.explicitType,
      );
      final reasons = [...c.reasons];
      var confidence = c.confidence + 0.1;
      if (d.date != null && !d.date!.yearAssumed) confidence += 0.25;
      if (d.date == null)
        reasons.add(
          d.dateUnreadable
              ? 'Tanggal tidak terbaca'
              : 'Tanggal tidak ditemukan',
        );
      if (d.date?.yearAssumed == true)
        reasons.add('Tahun tidak tertulis, diasumsikan ${d.date!.date.year}');
      if (ambiguous && o.dateOrder == null)
        reasons.add('Format tanggal DD/MM atau MM/DD belum pasti');
      final value = d.amount == null ? null : d.amount!.value.abs();
      if (value != null &&
          ((value * 100) - (value * 100).roundToDouble()).abs() > 1e-6)
        reasons.add('Nominal punya lebih dari 2 desimal, dibulatkan ke sen');
      final category = (d.category != null && c.kind == TxKind.expense)
          ? d.category!
          : c.category;
      final needsReview =
          d.date == null ||
          value == null ||
          c.kind == TxKind.unknown ||
          confidence < 0.6 ||
          (d.date?.yearAssumed ?? false) ||
          (ambiguous && o.dateOrder == null) ||
          (c.kind == TxKind.expense &&
              category == ImportCategory.other.appName) ||
          reasons.any((e) => e.startsWith('Transfer'));
      final fp = fingerprint(
        d.date?.date,
        value,
        d.description,
        d.account,
        d.reference,
      );
      final occ = (occurrences[fp] = (occurrences[fp] ?? 0) + 1) - 1;
      final desc = d.description.trim().isEmpty
          ? '(tanpa keterangan)'
          : d.description;
      items.add(
        ImportedTx(
          id: nameUuidFromBytes(utf8.encode('$userId|$fp|$occ')),
          line: d.line,
          raw: d.raw.length > 300 ? d.raw.substring(0, 300) : d.raw,
          date: d.date?.date,
          time: d.date?.time,
          description: desc.length > 200 ? desc.substring(0, 200) : desc,
          merchant: extractMerchant(d.description),
          amount: value,
          direction: direction,
          kind: c.kind,
          category: category,
          account: d.account,
          currency: 'IDR',
          reference: d.reference,
          sourceFile: sourceFile,
          batchId: batchId,
          confidence: confidence.clamp(0.0, 1.0),
          needsReview: needsReview,
          reasons: reasons,
          duplicateOf: occ > 0 ? dupInFile : null,
          include: !needsReview,
        ),
      );
    }
    final questions = <ImportQuestion>{
      if (ambiguous && o.dateOrder == null && items.isNotEmpty)
        ImportQuestion.dateOrder,
      if (!anyDirection && o.defaultDirection == 0 && items.isNotEmpty)
        ImportQuestion.direction,
    };
    return ParseOutput(format, items, issues, questions, order, decimal);
  }

  static String _typeMarker(String cell) => switch (cell.trim().toUpperCase()) {
    'D' ||
    'DB' ||
    'DR' ||
    'DEBIT' ||
    'DEBET' ||
    'KELUAR' ||
    'PENGELUARAN' ||
    'OUT' ||
    'EXPENSE' => 'DB',
    'K' ||
    'CR' ||
    'KR' ||
    'CREDIT' ||
    'KREDIT' ||
    'MASUK' ||
    'PEMASUKAN' ||
    'IN' ||
    'INCOME' => 'CR',
    _ => '',
  };

  static final List<RegExp> _datePatterns = [
    RegExp(
      r'\d{4}-\d{2}-\d{2}(?:[T ]\d{2}:\d{2}(?::\d{2})?(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)?',
    ),
    RegExp(r'(?<!\d)\d{1,2}[/.\-]\d{1,2}(?:[/.\-]\d{2,4})?(?!\d)'),
    RegExp(
      r'(?<![A-Za-z\d])\d{1,2}[\s\-]+(jan|feb|peb|mar|apr|mei|may|jun|jul|agu|agt|ags|aug|sep|okt|oct|nov|des|dec)[a-z]*\.?(?:[\s\-]+\d{2,4})?(?![A-Za-z])',
      caseSensitive: false,
    ),
  ];

  /// ((start, end), parsed) for a date near the start of the line (where statements put it).
  static ((int, int), ParsedDate)? _findDate(
    String line,
    DateOrder order,
    int? year,
  ) {
    RegExpMatch? best;
    for (final p in _datePatterns) {
      final m = p.firstMatch(line);
      if (m != null && m.start <= 20 && (best == null || m.start < best.start))
        best = m;
    }
    if (best == null) return null;
    final parsed = DateParser.parse(
      best.group(0),
      order: order,
      fallbackYear: year,
    );
    if (parsed == null) return null;
    return ((best.start, best.end), parsed);
  }

  static String _stripClock(String s) => s.replaceFirst(
    RegExp(r'(?<!\d)([01]?\d|2[0-3])[:.][0-5]\d(?::[0-5]\d)?(?!\d)'),
    ' ',
  );

  /// Prefers an amount next to DB/CR; with a balance column the last number is the balance.
  static (ParsedAmount, (int, int))? _findAmount(
    String s,
    String? decimal,
    bool hasBalance,
  ) {
    final tp = AmountParser.token.pattern;
    final marked = RegExp(
      '(?<![A-Za-z])(DB|DR|CR|KR|D|K)\\s*($tp)|($tp)\\s*(DB|DR|CR|KR|D|K)(?![A-Za-z])',
      caseSensitive: false,
    ).firstMatch(s);
    if (marked != null) {
      final pa = AmountParser.parse(marked.group(0), decimal);
      if (pa != null) return (pa, (marked.start, marked.end));
    }
    final tokens = AmountParser.token.allMatches(s).where((m) {
      final v = AmountParser.parse(m.group(0), decimal)?.value;
      return v != null && v >= 100;
    }).toList();
    if (tokens.isEmpty) return null;
    final pick = (tokens.length >= 2 && hasBalance)
        ? tokens[tokens.length - 2]
        : tokens.last;
    final pa = AmountParser.parse(pick.group(0), decimal);
    return pa == null ? null : (pa, (pick.start, pick.end));
  }

  static String _cleanDescription(String s) {
    var t = s
        .replaceAll(
          RegExp(
            r'(?<![A-Za-z])(DB|DR|CR|KR)(?![A-Za-z])',
            caseSensitive: false,
          ),
          ' ',
        )
        .replaceAll(RegExp(r'\s{2,}'), ' ');
    const trim = ' -|,;:';
    var a = 0, b = t.length;
    while (a < b && trim.contains(t[a])) {
      a++;
    }
    while (b > a && trim.contains(t[b - 1])) {
      b--;
    }
    return t.substring(a, b);
  }

  static String? _extractReference(String s) => RegExp(
    r'(?:ref|no\.? ?ref|reff?)[:.\s#]*([A-Z0-9\-]{6,})',
    caseSensitive: false,
  ).firstMatch(s)?.group(1);

  static String fingerprint(
    DateTime? date,
    double? amount,
    String description,
    String? account,
    String? reference,
  ) =>
      '${date == null ? '?' : Dates.iso(date)}|${amount == null ? '?' : amount.round()}|${normalizeDescription(description)}|${(account ?? '').toLowerCase()}|${reference ?? ''}';

  // ── Duplicates ──────────────────────────────────────────────────────────

  static Set<String> _words(String s) =>
      normalizeDescription(s).split(' ').where((w) => w.length > 2).toSet();

  /// Flags rows already imported (same deterministic id) or that look like an existing transaction
  /// (same day, same amount, similar description). Flagged rows are skipped by default but never
  /// deleted — two real purchases can share an amount and a day.
  static List<ImportedTx> markDuplicates(
    List<ImportedTx> items,
    List<TransactionModel> existing,
  ) {
    final ids = existing.map((e) => e.id).toSet();
    final byDay = <DateTime, List<TransactionModel>>{};
    for (final e in existing) {
      byDay.putIfAbsent(e.date, () => []).add(e);
    }
    return items.map((tx) {
      String? match;
      if (ids.contains(tx.id)) {
        match = tx.id;
      } else if (tx.date != null && tx.amount != null) {
        for (final e in byDay[tx.date] ?? const <TransactionModel>[]) {
          if (e.amount.round() == tx.amount!.round()) {
            final a = _words(tx.description);
            final b = _words(
              [e.note, e.category].whereType<String>().join(' '),
            );
            final ok =
                a.isEmpty ||
                b.isEmpty ||
                a.intersection(b).length / a.union(b).length >= 0.34;
            if (ok) {
              match = e.id;
              break;
            }
          }
        }
      }
      return match != null
          ? tx.copyWith(duplicateOf: match, include: false)
          : tx;
    }).toList();
  }

  // ── Saving & reporting ──────────────────────────────────────────────────

  /// Only complete, unambiguous, included rows; amounts kept to 2 decimals (the store rounds if the DB is still BIGINT).
  static List<TransactionModel> toTransactions(
    List<ImportedTx> items,
    String userId,
    String Function(String, String?) encodeNote,
    String? walletId,
  ) {
    final out = <TransactionModel>[];
    for (final t in items) {
      if (!(t.include && t.importable)) continue;
      final amount = (t.amount! * 100).round() / 100;
      final String type;
      final String category;
      switch (t.kind) {
        case TxKind.expense:
          type = 'expense';
          category = t.category;
        case TxKind.income:
          type = 'income';
          category = t.category;
        case TxKind.refund:
          type = 'income';
          category = 'Refund';
        case TxKind.transfer:
          type = t.direction > 0 ? 'income' : 'expense';
          category = 'Transfer';
        case TxKind.unknown:
          continue;
      }
      if (amount <= 0) continue;
      out.add(
        TransactionModel(
          id: t.id,
          userId: userId,
          type: type,
          amount: amount,
          category: category,
          date: t.date!,
          incomeType: type == 'income'
              ? (category == 'Gaji' ? 'fixed' : 'side')
              : null,
          note: encodeNote(
            [
              t.description,
              if (t.reference != null) 'ref ${t.reference}',
            ].join(' · '),
            walletId,
          ),
        ),
      );
    }
    return out;
  }

  /// Daily spending from individual transactions: expenses add, refunds subtract, income and
  /// transfers are ignored. Grouped by the transaction's own date (never the import date).
  static List<DayTotal> dailyExpenses(List<TransactionModel> txs) {
    final groups = <DateTime, List<TransactionModel>>{};
    for (final t in txs) {
      final cat = (t.category ?? '').toLowerCase();
      if (cat == 'transfer') continue;
      if (t.type == 'expense' || (t.type == 'income' && cat == 'refund'))
        groups.putIfAbsent(t.date, () => []).add(t);
    }
    final out = [
      for (final e in groups.entries)
        DayTotal(
          e.key,
          math.max(
            0.0,
            e.value.fold(
              0.0,
              (a, t) => a + (t.type == 'expense' ? t.amount : -t.amount),
            ),
          ),
          e.value.where((t) => t.type == 'expense').length,
        ),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return out;
  }

  /// Rows the parser could not complete become inbox items so the user can finish them by hand.
  static List<ImportedTx> issuesToInbox(
    List<ImportIssue> issues,
    String sourceFile,
    String userId,
    String batchId,
  ) => [
    for (final i in issues)
      ImportedTx(
        id: nameUuidFromBytes(
          utf8.encode('$userId|issue|$sourceFile|${i.line}|${i.raw}'),
        ),
        line: i.line,
        raw: i.raw.length > 300 ? i.raw.substring(0, 300) : i.raw,
        date: null,
        time: null,
        description: i.raw.length > 120 ? i.raw.substring(0, 120) : i.raw,
        merchant: null,
        amount: null,
        direction: 0,
        kind: TxKind.unknown,
        category: ImportCategory.other.appName,
        account: null,
        currency: 'IDR',
        reference: null,
        sourceFile: sourceFile,
        batchId: batchId,
        confidence: 0.0,
        needsReview: true,
        reasons: [i.reason],
        include: false,
      ),
  ];
}
