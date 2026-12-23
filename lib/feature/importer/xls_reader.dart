import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// Minimal reader for legacy Excel 97–2003 `.xls` files: OLE2 Compound File → "Workbook" stream →
/// BIFF8 cell records (shared strings, labels, numbers, RK/MULRK, formula results). Formatting,
/// charts and macros are ignored; only cell values are returned, every sheet in order.
class XlsReader {
  XlsReader._();

  static List<List<String>> read(Uint8List bytes, {int maxRows = 5000}) {
    final wb = _workbookStream(bytes);
    return _parseBiff(wb, maxRows);
  }

  // ── Compound File ──────────────────────────────────────────────────────

  static Uint8List _workbookStream(Uint8List b) {
    final bd = ByteData.sublistView(b);
    if (b.length < 512 ||
        bd.getUint32(0, Endian.little) != 0xE011CFD0 ||
        bd.getUint32(4, Endian.little) != 0xE11AB1A1) {
      throw ArgumentError('Bukan file Excel .xls yang valid');
    }
    final sectorSize = 1 << bd.getInt16(0x1E, Endian.little);
    final miniSize = 1 << bd.getInt16(0x20, Endian.little);
    final firstDir = bd.getInt32(0x30, Endian.little);
    final miniCutoff = bd.getInt32(0x38, Endian.little);
    final firstMiniFat = bd.getInt32(0x3C, Endian.little);
    var difatSector = bd.getInt32(0x44, Endian.little);
    final difatCount = bd.getInt32(0x48, Endian.little);

    int offset(int sector) => (sector + 1) * sectorSize;
    int intAt(int pos) => (pos >= 0 && pos + 4 <= b.length)
        ? bd.getInt32(pos, Endian.little)
        : -1;

    // FAT sector list from the header DIFAT (109 entries) plus DIFAT sectors.
    final fatSectors = <int>[];
    for (var i = 0; i < 109; i++) {
      final v = bd.getInt32(0x4C + i * 4, Endian.little);
      if (v >= 0) fatSectors.add(v);
    }
    for (var n = 0; n < difatCount; n++) {
      if (difatSector < 0) break;
      final base = offset(difatSector);
      for (var i = 0; i < sectorSize ~/ 4 - 1; i++) {
        final v = intAt(base + i * 4);
        if (v >= 0) fatSectors.add(v);
      }
      difatSector = intAt(base + sectorSize - 4);
    }
    final fat = List<int>.filled(fatSectors.length * sectorSize ~/ 4, -1);
    for (var i = 0; i < fatSectors.length; i++) {
      for (var j = 0; j < sectorSize ~/ 4; j++) {
        fat[i * sectorSize ~/ 4 + j] = intAt(offset(fatSectors[i]) + j * 4);
      }
    }

    List<int> chain(int start) {
      final out = <int>[];
      var s = start;
      while (s >= 0 && s < fat.length && out.length < fat.length) {
        out.add(s);
        s = fat[s];
      }
      return out;
    }

    Uint8List readChain(int start, int size) {
      final out = BytesBuilder();
      for (final s in chain(start)) {
        final o = offset(s);
        if (o >= b.length) break;
        out.add(b.sublist(o, math.min(o + sectorSize, b.length)));
      }
      final all = out.toBytes();
      return Uint8List.sublistView(all, 0, math.min(size, all.length));
    }

    final dir = readChain(firstDir, 1 << 40);
    final db = ByteData.sublistView(dir);
    final entries = <_Entry>[];
    for (var i = 0; i < dir.length ~/ 128; i++) {
      final base = i * 128;
      final nameLen = (db.getUint16(base + 0x40, Endian.little)).clamp(0, 64);
      final units = <int>[];
      for (var k = 0; k + 1 < math.max(0, nameLen - 2); k += 2) {
        units.add(dir[base + k] | (dir[base + k + 1] << 8));
      }
      entries.add(
        _Entry(
          String.fromCharCodes(units),
          dir[base + 0x42],
          db.getInt32(base + 0x74, Endian.little),
          db.getUint32(base + 0x78, Endian.little),
        ),
      );
    }
    final wb = entries
        .where((e) => e.type == 2 && (e.name == 'Workbook' || e.name == 'Book'))
        .firstOrNull;
    if (wb == null) throw ArgumentError('File .xls tidak berisi data workbook');
    if (wb.size >= miniCutoff) return readChain(wb.start, wb.size);

    // Small workbook: lives in the mini stream (root entry's chain), indexed by the mini FAT.
    final root = entries.firstWhere((e) => e.type == 5);
    final ministream = readChain(root.start, root.size);
    final miniFatBytes = readChain(firstMiniFat, 1 << 40);
    final mf = ByteData.sublistView(miniFatBytes);
    final miniFat = List<int>.generate(
      miniFatBytes.length ~/ 4,
      (i) => mf.getInt32(i * 4, Endian.little),
    );
    final out = BytesBuilder();
    var s = wb.start;
    var guard = 0;
    while (s >= 0 && s < miniFat.length && guard++ < miniFat.length) {
      final o = s * miniSize;
      if (o >= ministream.length) break;
      out.add(ministream.sublist(o, math.min(o + miniSize, ministream.length)));
      s = miniFat[s];
    }
    final all = out.toBytes();
    return Uint8List.sublistView(all, 0, math.min(wb.size, all.length));
  }

  // ── BIFF8 ──────────────────────────────────────────────────────────────

  static List<_Rec> _records(Uint8List wb) {
    final out = <_Rec>[];
    var p = 0;
    while (p + 4 <= wb.length) {
      final type = wb[p] | (wb[p + 1] << 8);
      final len = wb[p + 2] | (wb[p + 3] << 8);
      if (p + 4 + len > wb.length) break;
      out.add(_Rec(type, Uint8List.sublistView(wb, p + 4, p + 4 + len)));
      p += 4 + len;
    }
    return out;
  }

  static int _u16(Uint8List d, int o) => d[o] | (d[o + 1] << 8);
  static int _i32(Uint8List d, int o) =>
      ByteData.sublistView(d, o, o + 4).getInt32(0, Endian.little);
  static double _f64(Uint8List d, int o) =>
      ByteData.sublistView(d, o, o + 8).getFloat64(0, Endian.little);

  static double _rk(int v) {
    double raw;
    if (v & 2 != 0) {
      raw = (v >> 2).toDouble();
    } else {
      // IEEE double whose high word is the RK value with the two flag bits cleared (no 64-bit ints: web safe).
      final bd = ByteData(8)
        ..setUint32(0, 0, Endian.little)
        ..setUint32(4, v & 0xfffffffc, Endian.little);
      raw = bd.getFloat64(0, Endian.little);
    }
    return v & 1 != 0 ? raw / 100 : raw;
  }

  static String _num(double v) => (v == v.roundToDouble() && v.abs() < 1e15)
      ? v.toInt().toString()
      : v.toString();

  static String _latin1(Uint8List d, int o, int n) =>
      latin1.decode(Uint8List.sublistView(d, o, o + n));

  static String _utf16le(Uint8List d, int o, int n) {
    final units = <int>[];
    for (var i = 0; i + 1 < n; i += 2) {
      units.add(d[o + i] | (d[o + i + 1] << 8));
    }
    return String.fromCharCodes(units);
  }

  /// Shared string table; strings may continue across CONTINUE records (each re-states the 8/16-bit flag).
  static List<String> _sst(List<Uint8List> parts) {
    final out = <String>[];
    var part = 0;
    var pos = 8; // skip cstTotal + cstUnique
    Uint8List cur() => parts[part];
    while (part < parts.length) {
      if (pos >= cur().length) {
        part++;
        pos = 0;
        continue;
      }
      // Need at least 3 bytes for the header; otherwise move on.
      while (part < parts.length && pos + 3 > cur().length) {
        part++;
        pos = 0;
      }
      if (part >= parts.length) break;
      final cch = _u16(cur(), pos);
      var flags = cur()[pos + 2];
      pos += 3;
      final rich = flags & 0x08 != 0;
      final ext = flags & 0x04 != 0;
      var runs = 0;
      if (rich) {
        runs = _u16(cur(), pos);
        pos += 2;
      }
      var extLen = 0;
      if (ext) {
        extLen = _i32(cur(), pos);
        pos += 4;
      }
      final sb = StringBuffer();
      var remaining = cch;
      while (remaining > 0 && part < parts.length) {
        if (pos >= cur().length) {
          part++;
          pos = 0;
          if (part >= parts.length) break;
          flags = cur()[0];
          pos = 1;
        }
        final wide = flags & 0x01 != 0;
        final avail = (cur().length - pos) ~/ (wide ? 2 : 1);
        final take = math.min(remaining, avail);
        sb.write(
          wide ? _utf16le(cur(), pos, take * 2) : _latin1(cur(), pos, take),
        );
        pos += take * (wide ? 2 : 1);
        remaining -= take;
      }
      out.add(sb.toString());
      // Skip formatting runs and extended data (may also spill into the next CONTINUE).
      var skip = runs * 4 + extLen;
      while (skip > 0 && part < parts.length) {
        final step = math.min(skip, cur().length - pos);
        pos += step;
        skip -= step;
        if (skip > 0) {
          part++;
          pos = 0;
        }
      }
    }
    return out;
  }

  static List<List<String>> _parseBiff(Uint8List wb, int maxRows) {
    final recs = _records(wb);
    var strings = <String>[];
    final sstIdx = recs.indexWhere((r) => r.type == 0x00FC);
    if (sstIdx >= 0) {
      final parts = <Uint8List>[recs[sstIdx].data];
      var j = sstIdx + 1;
      while (j < recs.length && recs[j].type == 0x003C) {
        parts.add(recs[j].data);
        j++;
      }
      strings = _sst(parts);
    }

    final sheets = <Map<int, Map<int, String>>>[];
    Map<int, Map<int, String>>? sheet;
    (int, int)? pendingFormula;
    void put(int r, int c, String v) {
      sheet?.putIfAbsent(r, () => {})[c] = v;
    }

    for (final rec in recs) {
      final d = rec.data;
      switch (rec.type) {
        case 0x0809:
          if (d.length >= 4 && _u16(d, 2) == 0x0010) {
            sheet = {};
            sheets.add(sheet);
          } else if (d.length >= 4 && _u16(d, 2) != 0x0005) {
            sheet = null;
          }
        case 0x00FD:
          if (d.length >= 10) {
            final idx = _i32(d, 6);
            put(
              _u16(d, 0),
              _u16(d, 2),
              (idx >= 0 && idx < strings.length) ? strings[idx] : '',
            );
          }
        case 0x0203:
          if (d.length >= 14) put(_u16(d, 0), _u16(d, 2), _num(_f64(d, 6)));
        case 0x027E:
          if (d.length >= 10)
            put(_u16(d, 0), _u16(d, 2), _num(_rk(_i32(d, 6))));
        case 0x00BD:
          if (d.length >= 6) {
            final row = _u16(d, 0);
            final first = _u16(d, 2);
            final n = (d.length - 6) ~/ 6;
            for (var k = 0; k < n; k++) {
              put(row, first + k, _num(_rk(_i32(d, 4 + k * 6 + 2))));
            }
          }
        case 0x0204:
          if (d.length >= 9) {
            final cch = _u16(d, 6);
            final wide = d[8] & 1 != 0;
            final text = wide
                ? _utf16le(d, 9, math.min(cch * 2, d.length - 9))
                : _latin1(d, 9, math.min(cch, d.length - 9));
            put(_u16(d, 0), _u16(d, 2), text);
          }
        case 0x0006:
          if (d.length >= 14) {
            final row = _u16(d, 0);
            final col = _u16(d, 2);
            if (d[12] == 0xff && d[13] == 0xff) {
              if (d[6] == 0)
                pendingFormula = (row, col); // string result follows in STRING
            } else {
              put(row, col, _num(_f64(d, 6)));
            }
          }
        case 0x0207:
          final pf = pendingFormula;
          if (pf != null) {
            if (d.length >= 3) {
              final cch = _u16(d, 0);
              final wide = d[2] & 1 != 0;
              put(
                pf.$1,
                pf.$2,
                wide
                    ? _utf16le(d, 3, math.min(cch * 2, d.length - 3))
                    : _latin1(d, 3, math.min(cch, d.length - 3)),
              );
            }
            pendingFormula = null;
          }
      }
    }
    final rows = <List<String>>[];
    for (final s in sheets) {
      final keys = s.keys.toList()..sort();
      for (final r in keys) {
        if (rows.length >= maxRows) break;
        final cells = s[r]!;
        if (cells.isEmpty) continue;
        final last = cells.keys.reduce(math.max);
        rows.add([for (var i = 0; i <= last; i++) (cells[i] ?? '').trim()]);
      }
    }
    return rows.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
  }
}

class _Entry {
  final String name;
  final int type;
  final int start;
  final int size;
  const _Entry(this.name, this.type, this.start, this.size);
}

class _Rec {
  final int type;
  final Uint8List data;
  const _Rec(this.type, this.data);
}
