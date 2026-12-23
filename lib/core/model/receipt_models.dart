import 'dart:convert';

import '../util/json.dart';

/// One line extracted from a scanned receipt.
class ReceiptItem {
  final String name;
  final int qty;
  final double unitPrice;
  final double total;

  const ReceiptItem({
    required this.name,
    this.qty = 1,
    required this.unitPrice,
    required this.total,
  });

  /// Amount stored for this line.
  double get effectiveTotal => total > 0 ? total : unitPrice * qty;

  /// True for taxes, service charges, delivery fees, discounts, etc.
  bool get isChargeOrTax {
    final lower = name.toLowerCase();
    const keys = [
      'pajak',
      'ppn',
      'pb1',
      'pb01',
      'tax',
      'service',
      'layanan',
      'pembulatan',
      'ongkir',
      'delivery',
      'kemasan',
      'diskon',
      'potongan',
    ];
    return keys.any(lower.contains);
  }

  String? get chargeTag {
    final lower = name.toLowerCase();
    if (lower.contains('pajak') ||
        lower.contains('ppn') ||
        lower.contains('pb1') ||
        lower.contains('tax'))
      return 'Pajak';
    if (lower.contains('service') || lower.contains('layanan'))
      return 'Service';
    if (lower.contains('ongkir') || lower.contains('delivery')) return 'Ongkir';
    if (lower.contains('pembulatan')) return 'Pembulatan';
    if (lower.contains('diskon') || lower.contains('potongan')) return 'Diskon';
    return null;
  }

  ReceiptItem copyWith({
    String? name,
    int? qty,
    double? unitPrice,
    double? total,
  }) => ReceiptItem(
    name: name ?? this.name,
    qty: qty ?? this.qty,
    unitPrice: unitPrice ?? this.unitPrice,
    total: total ?? this.total,
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'qty': qty,
    'unitPrice': unitPrice,
    'total': effectiveTotal,
  };

  factory ReceiptItem.fromJson(Json j) => ReceiptItem(
    name: j.str('name') ?? 'Item',
    qty: j.int_('qty') ?? 1,
    unitPrice: j.dbl('unitPrice') ?? 0.0,
    total: j.dbl('total') ?? 0.0,
  );
}

/// Store name plus purchased lines, stored as JSON in a transaction's note.
class ReceiptGroupData {
  final String merchant;
  final List<ReceiptItem> items;
  const ReceiptGroupData(this.merchant, this.items);

  double get totalAmount => items.fold(0.0, (a, b) => a + b.effectiveTotal);
  int get productCount => items.where((i) => !i.isChargeOrTax).length;

  String toEncodedNote() => jsonEncode({
    'type': 'receipt_group',
    'merchant': merchant,
    'items': items.map((e) => e.toJson()).toList(),
  });

  /// Parses a note into receipt data, or null for an ordinary note.
  static ReceiptGroupData? tryParse(String? note) {
    if (note == null || note.trim().isEmpty) return null;
    final trimmed = note.trim();
    if (!trimmed.startsWith('{') || !trimmed.endsWith('}')) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;
      final j = Map<String, dynamic>.from(decoded);
      if (j.str('type') == 'receipt_group' || j.containsKey('items')) {
        final merchant = j.str('merchant') ?? 'Struk Belanja';
        final items = jsonObjects(
          j['items'],
        ).map(ReceiptItem.fromJson).toList();
        return ReceiptGroupData(merchant, items);
      }
    } catch (_) {}
    return null;
  }
}
