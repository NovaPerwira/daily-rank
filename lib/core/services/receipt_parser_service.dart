import 'dart:convert';
import 'dart:typed_data';

import '../model/models.dart';
import '../util/format.dart';
import '../util/json.dart';
import 'ai_services.dart';

/// Result of parsing one receipt.
class ReceiptParseResult {
  final String? merchant;
  final List<ReceiptItem> items;
  final double? grandTotal;
  final DateTime? transactionDate;
  final String? detectedText;
  final double confidence;
  final List<double> totalCandidates;

  const ReceiptParseResult({
    this.merchant,
    required this.items,
    this.grandTotal,
    this.transactionDate,
    this.detectedText,
    this.confidence = 0.5,
    this.totalCandidates = const [],
  });

  bool get hasItems => items.isNotEmpty;
  bool get hasAmount => grandTotal != null && grandTotal! > 0;
  bool get needsConfirmation => confidence < 0.75;

  /// Default category based on the merchant.
  String get suggestedCategory {
    final lower = merchant?.toLowerCase();
    if (lower == null) return 'Belanja';
    if ([
      'food',
      'kfc',
      'mcd',
      'pizza',
      'burger',
      'jco',
      'starbucks',
      'chatime',
      'hokben',
      'solaria',
    ].any(lower.contains))
      return 'Makanan';
    if (['gofood', 'grabfood', 'shopee'].any(lower.contains)) return 'Makanan';
    if ([
      'apotek',
      'kimia',
      'century',
      'guardian',
      'watson',
    ].any(lower.contains))
      return 'Kesehatan';
    if (['gojek', 'grab', 'transjakarta', 'krl'].any(lower.contains))
      return 'Transport';
    return 'Belanja';
  }
}

/// Indonesian receipt parser: AI image extraction plus a regex fallback for OCR
/// text (Indomaret/Alfamart, fast-food, generic POS, GoFood/GrabFood receipts).
class ReceiptParserService {
  ReceiptParserService._();

  static Future<ReceiptParseResult> parseWithAI(Uint8List imageBytes) async {
    final mimeType = detectImageMimeType(imageBytes);
    if (mimeType == null)
      throw ArgumentError(
        'Unsupported receipt image. Use a clear JPG, PNG, or WebP image.',
      );
    const prompt = '''
You are an expert receipt data extractor for Indonesian receipts.
Analyze the provided receipt image and extract the data into a JSON object with this exact structure:
{
  "merchant": "Name of the store (string or null)",
  "transactionDate": "YYYY-MM-DD (string or null)",
  "detectedText": "All readable receipt text (string)",
  "confidence": 0.0,
  "totalCandidates": [100000],
  "items": [
    {
      "name": "Item name / Tax / Service / Fee (string)",
      "qty": 1,
      "unitPrice": 10000,
      "total": 10000
    }
  ],
  "grandTotal": 100000
}
Rules:
- Only output valid JSON.
- confidence must be a number from 0 to 1 for the overall extraction.
- totalCandidates must contain plausible final totals when the image is ambiguous.
- Convert prices into numbers (remove Rp, dots, commas).
- EXTRACT ALL purchased items AND ALL additional charges/fees:
  * Regular purchased items / food / drinks / groceries
  * Pajak / Tax / PPN / PB1 / PB01 / Pajak Resto (extract as item, e.g. "Pajak (PB1/PPN)")
  * Biaya Layanan / Service Charge / Service Fee / Ongkir / Biaya Bungkus (extract as item, e.g. "Biaya Layanan (Service)")
  * Pembulatan / Rounding (if present)
  * Diskon / Potongan Harga (if discount applies, can be positive deduction amount)
- Do NOT include payment tender lines like "Tunai", "Cash", "Kembalian", "Change", "Debit", "QRIS", "Kembali", or overall summary lines like "Total Bayar" in the items array (put the overall final sum in grandTotal).
- Ensure qty is always an integer >= 1.
''';
    final raw = await AiClient.complete(
      prompt,
      image: imageBytes,
      mimeType: mimeType,
      reasoning: true,
    );
    if (raw.isEmpty) throw StateError('Gagal mendapatkan response dari AI');
    final text = AiClient.cleanJson(raw);
    try {
      final json = Map<String, dynamic>.from(jsonDecode(text) as Map);
      final items = jsonObjects(json['items'])
          .map(
            (item) => ReceiptItem(
              name: item.str('name') ?? 'Unknown',
              qty: asDoubleOrNull(item['qty'])?.toInt() ?? 1,
              unitPrice: asDoubleOrNull(item['unitPrice']) ?? 0.0,
              total: asDoubleOrNull(item['total']) ?? 0.0,
            ),
          )
          .toList();
      final cands = <double>[];
      for (final c in (json['totalCandidates'] as List? ?? const [])) {
        final v = asDoubleOrNull(c);
        if (v != null && v > 0 && !cands.contains(v)) cands.add(v);
      }
      final dateRaw = json.str('transactionDate')?.trim();
      return ReceiptParseResult(
        merchant: json.str('merchant'),
        items: filterItems(items),
        grandTotal: asDoubleOrNull(json['grandTotal']),
        transactionDate: (dateRaw == null || dateRaw.isEmpty)
            ? null
            : Dates.parseDate(dateRaw),
        detectedText: json.str('detectedText'),
        confidence: (asDoubleOrNull(json['confidence']) ?? 0.5).clamp(0.0, 1.0),
        totalCandidates: cands,
      );
    } catch (e) {
      throw StateError('Format JSON tidak sesuai: $e\nResponse: $text');
    }
  }

  static String? detectImageMimeType(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xff &&
        bytes[1] == 0xd8 &&
        bytes[2] == 0xff)
      return 'image/jpeg';
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4e &&
        bytes[3] == 0x47)
      return 'image/png';
    if (bytes.length >= 12 &&
        String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
        String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
      return 'image/webp';
    }
    return null;
  }

  /// Parses raw OCR text into items, merchant, total and date.
  static ReceiptParseResult parse(String rawText) {
    final lines = rawText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final merchant = _detectMerchant(rawText);
    final items = _extractItems(lines);
    final total = _extractTotal(lines);
    return ReceiptParseResult(
      merchant: merchant,
      items: items,
      grandTotal: total,
      transactionDate: _detectDate(lines),
      detectedText: rawText,
      confidence: total == null ? 0.35 : (merchant == null ? 0.6 : 0.8),
      totalCandidates: total == null ? const [] : [total],
    );
  }

  static DateTime? _detectDate(List<String> lines) {
    final ymd = RegExp(r'\b(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})\b');
    final dmy = RegExp(r'\b(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})\b');
    for (final line in lines) {
      final patterns = [ymd, dmy];
      for (var index = 0; index < patterns.length; index++) {
        final m = patterns[index].firstMatch(line);
        if (m == null) continue;
        var year = int.parse(m.group(index == 0 ? 1 : 3)!);
        final month = int.parse(m.group(2)!);
        final day = int.parse(m.group(index == 0 ? 3 : 1)!);
        if (year < 100) year += 2000;
        if (month < 1 ||
            month > 12 ||
            day < 1 ||
            day > Dates.daysInMonth(year, month))
          continue;
        return DateTime(year, month, day);
      }
    }
    return null;
  }

  static const _merchantKeywords = <String, String>{
    'indomaret': 'Indomaret',
    'alfamart': 'Alfamart',
    'alfamidi': 'Alfamidi',
    'lawson': 'Lawson',
    'circle k': 'Circle K',
    'hypermart': 'Hypermart',
    'carrefour': 'Carrefour',
    'transmart': 'Transmart',
    'lottemart': 'LotteMart',
    'superindo': 'Super Indo',
    'giant': 'Giant',
    'hero': 'Hero Supermarket',
    'mcdonald': "McDonald's",
    'kfc': 'KFC',
    'burger king': 'Burger King',
    'pizza hut': 'Pizza Hut',
    'domino': "Domino's Pizza",
    'jco': 'J.Co',
    'starbucks': 'Starbucks',
    'chatime': 'Chatime',
    'hokben': 'Hoka-Hoka Bento',
    'hokkaido': 'Hokkaido',
    'solaria': 'Solaria',
    'gojek': 'GoFood',
    'gofood': 'GoFood',
    'grab': 'GrabFood',
    'grabfood': 'GrabFood',
    'shopee': 'ShopeeFood',
    'apotek': 'Apotek',
    'kimia farma': 'Kimia Farma',
    'century': 'Century',
    'guardian': 'Guardian',
    'watson': 'Watson',
  };

  static String? _detectMerchant(String text) {
    final lower = text.toLowerCase();
    for (final e in _merchantKeywords.entries) {
      if (lower.contains(e.key)) return e.value;
    }
    return null;
  }

  static double? _extractTotal(List<String> lines) {
    final patterns = [
      RegExp(
        r'(?:grand\s*total|total\s*bayar|jumlah\s*bayar|total\s*tagihan|total\s*pembayaran)[:\s]*(?:rp\.?\s*)?([0-9][0-9.,]+)',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:^|\s)total[:\s]+(?:rp\.?\s*)?([0-9][0-9.,]+)',
        caseSensitive: false,
      ),
      RegExp(
        r'(?:jumlah|amount|tagihan|bayar)[:\s]+(?:rp\.?\s*)?([0-9][0-9.,]+)',
        caseSensitive: false,
      ),
      RegExp(r'rp\.?\s*([0-9][0-9.,]{3,})', caseSensitive: false),
    ];
    double? best;
    for (var index = 0; index < patterns.length; index++) {
      for (final line in lines) {
        final m = patterns[index].firstMatch(line);
        if (m == null) continue;
        final v = _parseAmount(m.group(1)!);
        if (v != null && v > 0 && (best == null || v > best)) best = v;
      }
      if (best != null && index < 3) break;
    }
    return best;
  }

  static List<ReceiptItem> _extractItems(List<String> lines) {
    final items = <ReceiptItem>[];
    final skip = RegExp(
      r'(?:struk|receipt|terima\s*kasih|thank\s*you|nota|invoice|kasir|cashier|'
      r'npwp|no\.?\s*trans|tanggal|date|jam|time|address|alamat|telepon|phone|'
      r'website|email|instagram|follow|powered|aplikasi|app|version|versi|'
      r'member|point|poin|diskon\s*member|'
      r'grand\s*total|total\s*bayar|jumlah\s*bayar|total\s*tagihan|'
      r'kembalian|change|kembali|tunai|cash|debit|kredit|credit|qris|'
      r'payment|lunas|paid)',
      caseSensitive: false,
    );
    final qtyUnitTotal = RegExp(
      r'^(.+?)\s+(\d+)\s*[xX×]\s*(?:rp\.?\s*)?([0-9][0-9.,]+)\s+(?:rp\.?\s*)?([0-9][0-9.,]+)\s*$',
    );
    final feeLine = RegExp(
      r'^(?:biaya\s*)?(pajak.*?|ppn.*?|pb\s*1.*?|pb01.*?|tax.*?|service(?:\s*charge)?.*?|layanan.*?|ongkir.*?|pembulatan.*?|diskon.*?|potongan.*?)(?:[:\s]+)(?:rp\.?\s*)?([0-9][0-9.,]+)\s*$',
      caseSensitive: false,
    );
    final nameTotal = RegExp(
      r'^(.+?)\s{2,}(?:rp\.?\s*)?([0-9][0-9.,]{2,})\s*$',
    );
    final dottedTotal = RegExp(
      r'^(.+?)\s*\.{3,}\s*(?:rp\.?\s*)?([0-9][0-9.,]{2,})\s*$',
    );
    final nextQty = RegExp(
      r'^(\d+)\s*[xX×]\s*(?:rp\.?\s*)?([0-9][0-9.,]+)(?:\s+(?:rp\.?\s*)?([0-9][0-9.,]+))?',
      caseSensitive: false,
    );
    final onlyNumbers = RegExp(r'^[\d\s.,\-=*#@]+$');

    ReceiptItem? singleLineItem(String line) {
      var m = feeLine.firstMatch(line);
      if (m != null) {
        final name = _cleanName(m.group(1)!);
        final total = _parseAmount(m.group(2)!) ?? 0.0;
        if (name.isNotEmpty && total > 0)
          return ReceiptItem(
            name: name,
            qty: 1,
            unitPrice: total,
            total: total,
          );
      }
      m = qtyUnitTotal.firstMatch(line);
      if (m != null) {
        final name = _cleanName(m.group(1)!);
        final total = _parseAmount(m.group(4)!) ?? 0.0;
        if (name.isNotEmpty && total > 0) {
          return ReceiptItem(
            name: name,
            qty: int.tryParse(m.group(2)!) ?? 1,
            unitPrice: _parseAmount(m.group(3)!) ?? 0.0,
            total: total,
          );
        }
      }
      m = dottedTotal.firstMatch(line);
      if (m != null) {
        final name = _cleanName(m.group(1)!);
        final total = _parseAmount(m.group(2)!) ?? 0.0;
        if (name.isNotEmpty && total > 0)
          return ReceiptItem(
            name: name,
            qty: 1,
            unitPrice: total,
            total: total,
          );
      }
      m = nameTotal.firstMatch(line);
      if (m != null) {
        final name = _cleanName(m.group(1)!);
        final total = _parseAmount(m.group(2)!) ?? 0.0;
        // Small numbers are usually receipt numbers or dates.
        if (name.isNotEmpty && total >= 100)
          return ReceiptItem(
            name: name,
            qty: 1,
            unitPrice: total,
            total: total,
          );
      }
      return null;
    }

    var i = 0;
    while (i < lines.length) {
      final line = lines[i];
      if (skip.hasMatch(line) ||
          line.length < 4 ||
          onlyNumbers.hasMatch(line)) {
        i++;
        continue;
      }
      final item = singleLineItem(line);
      if (item != null) {
        items.add(item);
        i++;
        continue;
      }
      // Name on one line, "N x Rp.XXX" on the next.
      final next = i + 1 < lines.length
          ? nextQty.firstMatch(lines[i + 1].trim())
          : null;
      if (next != null) {
        final name = _cleanName(line);
        final qty = int.tryParse(next.group(1)!) ?? 1;
        final unit = _parseAmount(next.group(2)!) ?? 0.0;
        final total = next.group(3) != null
            ? (_parseAmount(next.group(3)!) ?? unit * qty)
            : unit * qty;
        if (name.isNotEmpty && unit > 0) {
          items.add(
            ReceiptItem(name: name, qty: qty, unitPrice: unit, total: total),
          );
          i += 2;
          continue;
        }
      }
      i++;
    }
    return filterItems(items);
  }

  static String _cleanName(String raw) => raw
      .replaceAll(RegExp(r'[*@#\-=|]+'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();

  /// "10.500", "10,500", "10.500,00", "10500" → double.
  static double? _parseAmount(String raw) {
    if (raw.isEmpty) return null;
    var cleaned = raw.trim();
    cleaned = cleaned.contains(',')
        ? cleaned.replaceAll('.', '').replaceAll(',', '.')
        : cleaned.replaceAll('.', '');
    cleaned = cleaned.replaceAll(RegExp(r'[^0-9.]'), '');
    return double.tryParse(cleaned);
  }

  /// Drops zero-priced lines, payment tender lines and duplicates.
  static List<ReceiptItem> filterItems(List<ReceiptItem> items) {
    final seen = <String>{};
    final tender = RegExp(
      r'^(?:total|grand\s*total|total\s*bayar|jumlah\s*bayar|subtotal|sub\s*total|kembalian|change|kembali|tunai|cash|debit|kredit|credit|qris|bayar)$',
    );
    return items.where((item) {
      if (item.effectiveTotal <= 0 || item.name.length < 2) return false;
      if (tender.hasMatch(item.name.toLowerCase().trim())) return false;
      return seen.add('${item.name.toLowerCase()}|${item.effectiveTotal}');
    }).toList();
  }
}
