import 'dart:convert';
import 'dart:io' show File;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../../core/services/ai_services.dart';
import '../../core/services/receipt_parser_service.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import 'amounts_and_dates.dart';
import 'tables.dart';
import 'xls_reader.dart';

/// Limits for uploaded files (memory and processing time on a phone).
class ImportLimits {
  ImportLimits._();
  static const int maxBytes = 10 * 1024 * 1024;
  static const int maxPdfPages = 30;
  static const int maxRows = 5000;
}

enum SourceKind {
  csv('CSV/TSV/Teks'),
  xlsx('Excel (.xlsx)'),
  xls('Excel lama (.xls)'),
  pdf('PDF'),
  image('Gambar'),
  json('JSON'),
  paste('Teks tempelan'),
  unknown('Tidak dikenal');

  final String label;
  const SourceKind(this.label);
}

/// What a source turned into before parsing: text (for line/table parsing) or rows (spreadsheets).
class Extracted {
  final SourceKind kind;
  final String? text;
  final List<List<String>>? rows;
  final int pages;
  final bool ocr;
  const Extracted(
    this.kind, {
    this.text,
    this.rows,
    this.pages = 0,
    this.ocr = false,
  });
}

/// File reading, type detection, OCR (ML Kit, on-device, mobile only) and the opt-in AI fallback.
class ImportSources {
  ImportSources._();

  /// On-device OCR is only available through ML Kit on Android and iOS.
  static bool get ocrSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static void checkSize(Uint8List bytes) {
    if (bytes.length > ImportLimits.maxBytes)
      throw ArgumentError(
        'File terlalu besar (maks ${ImportLimits.maxBytes ~/ 1024 ~/ 1024} MB)',
      );
  }

  /// Magic bytes first, then the extension: names and MIME types from file pickers are often wrong.
  static SourceKind detect(Uint8List bytes, String name) {
    int at(int i) => i < bytes.length ? bytes[i] : -1;
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    if (bytes.length >= 4 &&
        at(0) == 0x25 &&
        at(1) == 0x50 &&
        at(2) == 0x44 &&
        at(3) == 0x46)
      return SourceKind.pdf;
    if (bytes.length >= 4 && at(0) == 0x50 && at(1) == 0x4B) {
      return (ext == 'xlsx' ||
              latin1
                  .decode(bytes.sublist(0, math.min(bytes.length, 4096)))
                  .contains('xl/'))
          ? SourceKind.xlsx
          : SourceKind.unknown;
    }
    if (bytes.length >= 8 &&
        at(0) == 0xD0 &&
        at(1) == 0xCF &&
        at(2) == 0x11 &&
        at(3) == 0xE0)
      return SourceKind.xls;
    if (ReceiptParserService.detectImageMimeType(bytes) != null)
      return SourceKind.image;
    if (ext == 'json') return SourceKind.json;
    // Unknown extension: treat as text only if it decodes to mostly printable characters.
    final text = decodeText(
      Uint8List.sublistView(bytes, 0, math.min(bytes.length, 8192)),
    );
    if (text.isEmpty) return SourceKind.unknown;
    final ok = text.runes.where((r) {
      final c = String.fromCharCode(r);
      return c.toLowerCase() != c.toUpperCase() ||
          RegExp(r'[0-9\s]').hasMatch(c) ||
          '.,;:/-()|\t"\'+_Rp'.contains(c);
    }).length;
    return ok >= text.runes.length * 0.85 ? SourceKind.csv : SourceKind.unknown;
  }

  static Future<Extracted> extract(
    Uint8List bytes,
    String name,
    void Function(String) onProgress,
  ) async {
    final kind = detect(bytes, name);
    switch (kind) {
      case SourceKind.xlsx:
        return Extracted(
          kind,
          rows: readXlsx(bytes, maxRows: ImportLimits.maxRows),
        );
      case SourceKind.xls:
        return Extracted(
          kind,
          rows: XlsReader.read(bytes, maxRows: ImportLimits.maxRows),
        );
      case SourceKind.pdf:
        final t = await _pdfTextLayer(bytes, onProgress);
        if (t != null) return t;
        throw ArgumentError(
          'PDF ini berupa hasil scan (tanpa teks). Ambil screenshot atau foto halamannya, lalu impor sebagai gambar.',
        );
      case SourceKind.image:
        if (!ocrSupported)
          throw StateError(
            'Membaca teks dari gambar (OCR) hanya tersedia di aplikasi Android/iOS. Impor CSV/Excel atau tempel teksnya.',
          );
        onProgress('Membaca teks dari gambar (OCR di perangkat)…');
        return Extracted(kind, text: await ocr(bytes), pages: 1, ocr: true);
      case SourceKind.json:
        return Extracted(kind, rows: _jsonRows(decodeText(bytes)));
      case SourceKind.csv:
        return Extracted(kind, text: decodeText(bytes));
      default:
        throw ArgumentError(
          'Format file tidak dikenali. Coba CSV, Excel (.xlsx), PDF, foto/screenshot, atau tempel teksnya.',
        );
    }
  }

  static List<List<String>> _jsonRows(String text) {
    final root = jsonDecode(text);
    List? arr;
    if (root is List) {
      arr = root;
    } else if (root is Map) {
      final v = root['transactions'] ?? root['data'];
      if (v is List) arr = v;
    }
    if (arr == null) throw ArgumentError('JSON tidak berisi daftar transaksi');
    final objects = arr
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final keys = <String>[];
    for (final o in objects) {
      for (final k in o.keys) {
        if (!keys.contains(k)) keys.add(k);
      }
    }
    return [
      keys,
      for (final o in objects)
        [
          for (final k in keys)
            (o[k] == null || o[k] is Map || o[k] is List)
                ? ''
                : o[k].toString(),
        ],
    ];
  }

  /// Digital PDF (e-statements): read the embedded text directly — fast and exact. Returns null for
  /// scanned PDFs (little or no text).
  static Future<Extracted?> _pdfTextLayer(
    Uint8List bytes,
    void Function(String) onProgress,
  ) async {
    onProgress('Membaca teks PDF…');
    PdfDocument? doc;
    try {
      doc = PdfDocument(inputBytes: bytes);
      final pages = doc.pages.count;
      final last = math.min(pages, ImportLimits.maxPdfPages) - 1;
      final text = PdfTextExtractor(doc).extractText(
        startPageIndex: 0,
        endPageIndex: last < 0 ? 0 : last,
        layoutText: true,
      );
      final letters = text.runes.where((r) {
        final c = String.fromCharCode(r);
        return c.toLowerCase() != c.toUpperCase() || RegExp(r'\d').hasMatch(c);
      }).length;
      if (letters < 80 * math.min(pages, ImportLimits.maxPdfPages)) return null;
      return Extracted(SourceKind.pdf, text: text, pages: pages, ocr: false);
    } catch (e) {
      final m = e.toString().toLowerCase();
      if (m.contains('password') || m.contains('encrypt')) {
        throw ArgumentError(
          'PDF terkunci password. Buka kunci PDF dulu lalu impor ulang.',
        );
      }
      return null; // damaged text layer
    } finally {
      doc?.dispose();
    }
  }

  /// ML Kit OCR; lines are regrouped into visual rows (same vertical position, left to right) so a
  /// statement's date / description / amount columns end up on one line again.
  static Future<String> ocr(Uint8List imageBytes) async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/ocr_${DateTime.now().microsecondsSinceEpoch}.img',
    );
    await file.writeAsBytes(imageBytes);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(file.path),
      );
      final lines = <_OcrLine>[];
      for (final b in result.blocks) {
        for (final l in b.lines) {
          final box = l.boundingBox;
          lines.add(_OcrLine(l.text, box.center.dy, box.height, box.left));
        }
      }
      lines.sort((a, b) => a.cy.compareTo(b.cy));
      final rows = <List<_OcrLine>>[];
      for (final l in lines) {
        if (rows.isNotEmpty) {
          final row = rows.last;
          final avg = row.fold(0.0, (a, e) => a + e.cy) / row.length;
          if ((avg - l.cy).abs() < l.h * 0.55) {
            row.add(l);
            continue;
          }
        }
        rows.add([l]);
      }
      return rows
          .map(
            (r) => (r..sort((a, b) => a.x.compareTo(b.x)))
                .map((e) => e.text)
                .join('  '),
          )
          .join('\n');
    } finally {
      await recognizer.close();
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// A photo of one receipt (not a statement) becomes a single expense with the receipt total.
  static String? receiptAsText(String text) {
    final r = ReceiptParserService.parse(text);
    final total = r.grandTotal;
    if (total == null) return null;
    final datedLines = text
        .split('\n')
        .where(
          (l) => DateParser.numericTokens(
            l.length > 14 ? l.substring(0, 14) : l,
          ).isNotEmpty,
        )
        .length;
    if (datedLines > 2 || r.merchant == null) return null;
    final date = r.transactionDate == null ? '' : Dates.iso(r.transactionDate!);
    return '$date ${r.merchant} (struk ${r.items.length} item) DB ${total.toInt()}';
  }

  /// Opt-in AI fallback: only called after the user agrees to send this file's content. The answer is
  /// converted to plain lines and goes through the same local validation.
  static Future<String> aiExtract(String? text, Uint8List? image) async {
    final prompt =
        '''
Ekstrak SEMUA transaksi keuangan dari ${image != null ? 'gambar' : 'teks'} ini (mutasi rekening, e-wallet, atau struk).
Balas HANYA JSON array: [{"date":"YYYY-MM-DD atau null jika tidak terlihat","description":"...","amount":angka tanpa simbol,"direction":"out|in|unknown"}]
Jangan menebak tanggal yang tidak tertulis. Jangan mengarang transaksi.
${text == null ? '' : (text.length > 12000 ? text.substring(0, 12000) : text)}
''';
    final raw = await AiClient.complete(
      prompt,
      image: image,
      mimeType: image == null
          ? null
          : ReceiptParserService.detectImageMimeType(image),
    );
    final parsed = jsonDecode(AiClient.cleanJson(raw));
    if (parsed is! List)
      throw StateError('AI tidak mengembalikan daftar transaksi');
    return jsonObjects(parsed)
        .map((o) {
          final dir = switch (o.str('direction')) {
            'out' => 'DB',
            'in' => 'CR',
            _ => '',
          };
          final amountRaw = (o.str('amount') ?? '').replaceAll(
            RegExp(r'[^0-9.]'),
            '',
          );
          final amount = double.tryParse(amountRaw)?.toInt().toString() ?? '';
          final date = o.str('date');
          return '${(date == null || date == 'null') ? '' : date} ${(o.str('description') ?? '').replaceAll('\n', ' ')} $dir $amount';
        })
        .join('\n');
  }
}

class _OcrLine {
  final String text;
  final double cy;
  final double h;
  final double x;
  _OcrLine(this.text, this.cy, this.h, this.x);
}
