import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'amounts_and_dates.dart';

// ── Text decoding ──────────────────────────────────────────────────────────

String _utf16(Uint8List b, int start, {required bool little}) {
  final units = <int>[];
  for (var i = start; i + 1 < b.length; i += 2) {
    units.add(little ? (b[i] | (b[i + 1] << 8)) : ((b[i] << 8) | b[i + 1]));
  }
  return String.fromCharCodes(units);
}

/// UTF-8/UTF-16 (BOM aware), falling back to Windows-1252 (Latin-1) for legacy bank exports.
String decodeText(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF)
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE)
    return _utf16(bytes, 2, little: true);
  if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF)
    return _utf16(bytes, 2, little: false);
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return latin1.decode(bytes);
  }
}

// ── Delimited text ─────────────────────────────────────────────────────────

/// Picks the delimiter whose per-line count is most consistent over the first lines.
String? detectDelimiter(String text) {
  final lines = text
      .split('\n')
      .where((l) => l.trim().isNotEmpty)
      .take(30)
      .toList();
  if (lines.length < 2) return null;
  (String, int, int)? best;
  for (final d in ['\t', ';', ',', '|']) {
    final counts = lines.map((l) => d.allMatches(l).length).toList();
    final freq = <int, int>{};
    for (final c in counts) {
      freq[c] = (freq[c] ?? 0) + 1;
    }
    var commonKey = 0, commonVal = 0;
    freq.forEach((k, v) {
      if (v > commonVal) {
        commonVal = v;
        commonKey = k;
      }
    });
    if (commonKey >= 1 && commonVal >= lines.length * 0.6) {
      if (best == null ||
          commonVal > best.$3 ||
          (commonVal == best.$3 && commonKey > best.$2))
        best = (d, commonKey, commonVal);
    }
  }
  return best?.$1;
}

/// RFC 4180-style splitter for any delimiter (quoted fields, doubled quotes, CRLF).
List<List<String>> splitDelimited(String text, String delimiter) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;
  final t = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  var i = 0;
  while (i < t.length) {
    final c = t[i];
    if (inQuotes) {
      if (c == '"') {
        if (i + 1 < t.length && t[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      if (field.toString().trim().isEmpty) {
        inQuotes = true;
      } else {
        field.write(c);
      }
    } else if (c == delimiter) {
      row.add(field.toString().trim());
      field.clear();
    } else if (c == '\n') {
      row.add(field.toString().trim());
      field.clear();
      rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
    i++;
  }
  if (field.isNotEmpty || row.isNotEmpty) {
    row.add(field.toString().trim());
    rows.add(row);
  }
  return rows.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
}

// ── XLSX (zip of XML) ──────────────────────────────────────────────────────

String _unescapeXml(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');

int _columnIndex(String letters) =>
    letters.codeUnits.fold(0, (acc, ch) => acc * 26 + (ch - 65 + 1)) - 1;

/// Every worksheet of an .xlsx as rows of cell text (shared strings and inline strings resolved).
List<List<String>> readXlsx(Uint8List bytes, {int maxRows = 5000}) {
  final entries = <String, String>{};
  final archive = ZipDecoder().decodeBytes(bytes);
  for (final f in archive) {
    if (!f.isFile) continue;
    if (f.name == 'xl/sharedStrings.xml' ||
        (f.name.startsWith('xl/worksheets/sheet') && f.name.endsWith('.xml'))) {
      entries[f.name] = utf8.decode(
        f.content as List<int>,
        allowMalformed: true,
      );
    }
  }
  if (!entries.keys.any((k) => k.startsWith('xl/worksheets/')))
    throw ArgumentError('Bukan file Excel .xlsx yang valid');
  final shared = <String>[];
  final sst = entries['xl/sharedStrings.xml'];
  if (sst != null) {
    for (final si in RegExp(r'<si>(.*?)</si>', dotAll: true).allMatches(sst)) {
      shared.add(
        RegExp(
          r'<t[^>]*>(.*?)</t>',
          dotAll: true,
        ).allMatches(si.group(1)!).map((m) => _unescapeXml(m.group(1)!)).join(),
      );
    }
  }
  final out = <List<String>>[];
  final names =
      entries.keys.where((k) => k.startsWith('xl/worksheets/')).toList()
        ..sort((a, b) {
          int n(String s) =>
              int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
          return n(a).compareTo(n(b));
        });
  for (final name in names) {
    for (final row in RegExp(
      r'<row[^>]*>(.*?)</row>',
      dotAll: true,
    ).allMatches(entries[name]!)) {
      if (out.length >= maxRows) break;
      final cells = <int, String>{};
      for (final c in RegExp(
        r'<c\s([^>]*?)(?:/>|>(.*?)</c>)',
        dotAll: true,
      ).allMatches(row.group(1)!)) {
        final attrs = c.group(1)!;
        final body = c.group(2) ?? '';
        final ref = RegExp(r'r="([A-Z]+)\d+"').firstMatch(attrs)?.group(1);
        if (ref == null) continue;
        final type = RegExp(r't="(\w+)"').firstMatch(attrs)?.group(1);
        final v = RegExp(
          r'<v>(.*?)</v>',
          dotAll: true,
        ).firstMatch(body)?.group(1);
        String? text;
        if (type == 's') {
          final idx = int.tryParse(v ?? '');
          text = (idx != null && idx >= 0 && idx < shared.length)
              ? shared[idx]
              : null;
        } else if (type == 'inlineStr') {
          text = RegExp(
            r'<t[^>]*>(.*?)</t>',
            dotAll: true,
          ).allMatches(body).map((m) => _unescapeXml(m.group(1)!)).join();
        } else {
          text = v == null ? null : _unescapeXml(v);
        }
        cells[_columnIndex(ref)] = (text ?? '').trim();
      }
      if (cells.isNotEmpty) {
        final last = cells.keys.reduce((a, b) => a > b ? a : b);
        out.add([for (var i = 0; i <= last; i++) cells[i] ?? '']);
      }
    }
  }
  return out.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
}

// ── Column roles ───────────────────────────────────────────────────────────

enum ColumnRole {
  date,
  time,
  description,
  debit,
  credit,
  amount,
  balance,
  type,
  category,
  reference,
  account,
}

const Map<ColumnRole, List<String>> _headerWords = {
  ColumnRole.date: [
    'tanggal',
    'tgl',
    'date',
    'posting',
    'trx date',
    'transaction date',
    'waktu transaksi',
    'tanggal transaksi',
    'created_at',
  ],
  ColumnRole.time: ['jam', 'time', 'waktu'],
  ColumnRole.description: [
    'keterangan',
    'deskripsi',
    'description',
    'uraian',
    'remark',
    'detail',
    'rincian',
    'transaksi',
    'note',
    'catatan',
    'merchant',
    'nama',
    'berita',
  ],
  ColumnRole.debit: [
    'debit',
    'debet',
    'db',
    'keluar',
    'withdrawal',
    'pengeluaran',
    'uang keluar',
    'money out',
  ],
  ColumnRole.credit: [
    'kredit',
    'credit',
    'cr',
    'masuk',
    'deposit',
    'pemasukan',
    'uang masuk',
    'money in',
  ],
  ColumnRole.amount: [
    'nominal',
    'jumlah',
    'amount',
    'mutasi',
    'total',
    'nilai',
  ],
  ColumnRole.balance: ['saldo', 'balance', 'sisa'],
  ColumnRole.type: ['tipe', 'jenis', 'type', 'db/cr', 'd/k', 'dk'],
  ColumnRole.category: ['kategori', 'category'],
  ColumnRole.reference: [
    'ref',
    'referensi',
    'reference',
    'no. ref',
    'no ref',
    'id transaksi',
    'transaction id',
  ],
  ColumnRole.account: ['rekening', 'account', 'akun', 'dompet', 'wallet'],
};

const List<ColumnRole> _roleOrder = [
  ColumnRole.balance,
  ColumnRole.debit,
  ColumnRole.credit,
  ColumnRole.reference,
  ColumnRole.date,
  ColumnRole.time, //
  ColumnRole.type,
  ColumnRole.category,
  ColumnRole.account,
  ColumnRole.amount,
  ColumnRole.description,
];

ColumnRole? _roleOfHeader(String cell) {
  final h = cell.trim().toLowerCase();
  if (h.isEmpty || h.length > 40) return null;
  // Exact or whole-word matches only, most specific roles first.
  for (final role in _roleOrder) {
    for (final w in _headerWords[role]!) {
      if (h == w ||
          RegExp('(?<![a-z])${RegExp.escape(w)}(?![a-z])').hasMatch(h))
        return role;
    }
  }
  return null;
}

class TableLayout {
  final int? headerRow;
  final Map<ColumnRole, int> roles;
  final bool inferred;
  const TableLayout(this.headerRow, this.roles, this.inferred);
}

/// Finds the header row (if any) and assigns roles to columns: by header words first, then by content
/// (≥60% dates → date, longest text → description, numeric columns → amount/debit/credit/balance).
TableLayout detectLayout(List<List<String>> rows) {
  var headerIdx = -1;
  final head = rows.take(15).toList();
  for (var i = 0; i < head.length; i++) {
    final r = head[i];
    if (r.where((c) => _roleOfHeader(c) != null).length >= 2 &&
        !r.any((c) => AmountParser.parse(c) != null && c.length > 3)) {
      headerIdx = i;
      break;
    }
  }
  final roles = <ColumnRole, int>{};
  if (headerIdx >= 0) {
    final h = rows[headerIdx];
    for (var i = 0; i < h.length; i++) {
      final r = _roleOfHeader(h[i]);
      if (r != null && !roles.containsKey(r)) roles[r] = i;
    }
  }
  final data = rows.skip(headerIdx >= 0 ? headerIdx + 1 : 0).take(200).toList();
  final width = data.fold(0, (a, r) => r.length > a ? r.length : a);
  List<String> col(int i) => [
    for (final r in data)
      if (i < r.length && r[i].trim().isNotEmpty) r[i],
  ];
  var inferred = false;
  if (!roles.containsKey(ColumnRole.date)) {
    for (var i = 0; i < width; i++) {
      final c = col(i);
      if (c.isEmpty) continue;
      final n = c.where((v) {
        if (DateParser.parse(v) != null) return true;
        final d = double.tryParse(v);
        return d != null && DateParser.fromExcelSerial(d) != null;
      }).length;
      if (n >= c.length * 0.6) {
        roles[ColumnRole.date] = i;
        inferred = true;
        break;
      }
    }
  }
  final used = roles.values.toSet();
  final numericCols = <int>[
    for (var i = 0; i < width; i++)
      if (!used.contains(i) &&
          col(i).isNotEmpty &&
          col(i).where((v) => AmountParser.parse(v) != null).length >=
              col(i).length * 0.6)
        i,
  ];
  if (![
        ColumnRole.amount,
        ColumnRole.debit,
        ColumnRole.credit,
      ].any(roles.containsKey) &&
      numericCols.isNotEmpty) {
    inferred = true;
    if (numericCols.length >= 3) {
      roles[ColumnRole.debit] = numericCols[0];
      roles[ColumnRole.credit] = numericCols[1];
      roles[ColumnRole.balance] = numericCols.last;
    } else if (numericCols.length == 2 &&
        _looksLikeBalance(col(numericCols[1]), col(numericCols[0]))) {
      roles[ColumnRole.amount] = numericCols[0];
      roles[ColumnRole.balance] = numericCols[1];
    } else if (numericCols.length == 2) {
      roles[ColumnRole.debit] = numericCols[0];
      roles[ColumnRole.credit] = numericCols[1];
    } else {
      roles[ColumnRole.amount] = numericCols[0];
    }
  }
  if (!roles.containsKey(ColumnRole.description)) {
    final taken = roles.values.toSet();
    int? bestCol;
    var bestLen = -1;
    for (var i = 0; i < width; i++) {
      if (taken.contains(i)) continue;
      final len = col(i).fold(0, (a, s) => a + s.length);
      if (len > bestLen) {
        bestLen = len;
        bestCol = i;
      }
    }
    if (bestCol != null) {
      roles[ColumnRole.description] = bestCol;
      inferred = true;
    }
  }
  return TableLayout(headerIdx >= 0 ? headerIdx : null, roles, inferred);
}

/// A balance column is larger than the amounts beside it and mostly non-zero on every row.
bool _looksLikeBalance(List<String> candidate, List<String> other) {
  final a = candidate
      .map((s) => AmountParser.parse(s)?.value)
      .whereType<double>()
      .toList();
  final b = other
      .map((s) => AmountParser.parse(s)?.value)
      .whereType<double>()
      .toList();
  if (a.isEmpty || b.isEmpty) return false;
  final avgA = a.reduce((x, y) => x + y) / a.length;
  final avgB = b.reduce((x, y) => x + y) / b.length;
  return avgA > avgB * 3;
}
