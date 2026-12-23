import 'dart:convert';

import 'package:share_plus/share_plus.dart';

import '../util/format.dart';
import '../util/json.dart';
import 'supa.dart';

class BackupService {
  BackupService._();

  static const _encoder = JsonEncoder.withIndent('  ');

  static Future<List<Json>> _fetchAll(String userId) async {
    final rows = await Supa.client
        .from('transactions')
        .select()
        .eq('user_id', userId)
        .order('date', ascending: false);
    return jsonObjects(rows);
  }

  /// Splits legacy "Category — Note" values.
  static (String?, String?) _splitCategory(String? rawCat, String? rawNote) {
    if ((rawNote == null || rawNote.trim().isEmpty) &&
        rawCat != null &&
        rawCat.contains(' — ')) {
      final parts = rawCat.split(' — ');
      return (parts[0].trim(), parts.sublist(1).join(' — ').trim());
    }
    return (rawCat, rawNote);
  }

  // ── Export ──────────────────────────────────────────────────────────────

  static Future<void> exportTransactionsCsv(String userId) async {
    try {
      final rows = <List<String>>[
        ['id', 'type', 'category', 'note', 'amount', 'income_type', 'date'],
      ];
      for (final row in await _fetchAll(userId)) {
        final (cat, note) = _splitCategory(
          row.str('category'),
          row.str('note'),
        );
        rows.add([
          row.str('id') ?? '',
          row.str('type') ?? 'expense',
          cat ?? '',
          note ?? '',
          row.str('amount') ?? '0',
          row.str('income_type') ?? '',
          row.str('date') ?? '',
        ]);
      }
      final stamp = Dates.format(DateTime.now(), 'yyyyMMdd_HHmmss');
      await _shareFile(
        'transactions_backup_$stamp.csv',
        toCsv(rows),
        'text/csv',
        'kavushion - Transactions Backup (CSV)',
      );
    } catch (e) {
      throw StateError('Gagal mengekspor transaksi ke CSV: $e');
    }
  }

  static Future<void> exportTransactionsJson(String userId) async {
    try {
      var income = 0.0, expense = 0.0, saving = 0.0, investment = 0.0;
      final items = <Map<String, dynamic>>[];
      for (final row in await _fetchAll(userId)) {
        final type = row.str('type') ?? 'expense';
        final amount = row.dbl('amount') ?? 0.0;
        final (cat, note) = _splitCategory(
          row.str('category'),
          row.str('note'),
        );
        switch (type) {
          case 'income':
            income += amount;
          case 'expense':
            expense += amount;
          case 'saving':
            saving += amount;
          case 'investment':
            investment += amount;
        }
        items.add({
          'id': row['id'],
          'type': type,
          'category': cat ?? '',
          'note': note ?? '',
          'amount': amount.round(),
          'income_type': row['income_type'],
          'date': row['date'],
        });
      }
      final backup = {
        'version': '2.0',
        'app': 'LifeRank',
        'exported_at': DateTime.now().toIso8601String(),
        'summary': {
          'total_transactions': items.length,
          'total_income': income,
          'total_expense': expense,
          'total_saving': saving,
          'total_investment': investment,
        },
        'transactions': items,
      };
      final stamp = Dates.format(DateTime.now(), 'yyyyMMdd_HHmmss');
      await _shareFile(
        'transactions_backup_$stamp.json',
        _encoder.convert(backup),
        'application/json',
        'kavushion - Transactions Backup (JSON)',
      );
    } catch (e) {
      throw StateError('Gagal mengekspor transaksi ke JSON: $e');
    }
  }

  static Future<void> _shareFile(
    String fileName,
    String content,
    String mimeType,
    String subject,
  ) async {
    final file = XFile.fromData(
      utf8.encode(content),
      name: fileName,
      mimeType: mimeType,
    );
    await Share.shareXFiles([file], text: subject, subject: subject);
  }

  // ── CSV (RFC 4180) ──────────────────────────────────────────────────────

  static String toCsv(List<List<String>> rows) => rows
      .map(
        (row) => row
            .map((field) {
              final needsQuote =
                  field.contains(',') ||
                  field.contains('"') ||
                  field.contains('\n') ||
                  field.contains('\r');
              return needsQuote ? '"${field.replaceAll('"', '""')}"' : field;
            })
            .join(','),
      )
      .join('\r\n');
}
