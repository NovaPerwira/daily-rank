import '../../core/model/models.dart';
import '../../core/services/prefs.dart';

/// A past transaction offered as a one-tap template while typing.
class LogSuggestion {
  final String description;
  final String category;
  final String type;
  final double amount;
  final int uses;
  const LogSuggestion(
    this.description,
    this.category,
    this.type,
    this.amount,
    this.uses,
  );
}

/// Quick Log helpers: favourite amounts (per account), frequent categories and history suggestions.
class QuickLog {
  QuickLog._();

  static String _key() =>
      'quicklog_favorite_amounts_v1:${AccountScope.user ?? 'guest'}';
  static const defaultAmounts = <int>[10000, 20000, 25000, 50000, 100000];

  static List<int> favoriteAmounts() {
    final list = (Prefs.getStringList(_key()) ?? const [])
        .map(int.tryParse)
        .whereType<int>()
        .where((v) => v > 0)
        .toList();
    return list.isEmpty ? defaultAmounts : list;
  }

  static void setFavoriteAmounts(List<int> values) {
    final distinct = <int>[];
    for (final v in values) {
      if (v > 0 && !distinct.contains(v)) distinct.add(v);
    }
    Prefs.setStringList(
      _key(),
      distinct.take(8).map((e) => e.toString()).toList(),
    );
  }

  /// Categories ranked by how often (and how recently) the user picked them for this type.
  static List<String> frequentCategories(
    List<TransactionModel> history,
    String type, {
    int limit = 6,
  }) {
    final recent =
        history
            .where(
              (t) =>
                  t.type == type &&
                  (t.category?.trim().isNotEmpty ?? false) &&
                  (t.category!.toLowerCase() != 'transfer'),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final counts = <String, int>{};
    for (final t in recent.take(300)) {
      counts[t.category!] = (counts[t.category!] ?? 0) + 1;
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.take(limit).map((e) => e.key).toList();
  }

  static String _clean(String? note) {
    var s = (note ?? '').replaceFirst(RegExp(r'^\[\[wallet:[^\]]+\]\]'), '');
    final i = s.indexOf(' · ');
    if (i >= 0) s = s.substring(0, i);
    return s.trim();
  }

  /// Past descriptions matching what the user is typing (word prefix match), most used first,
  /// with the category, type and the last amount used for them.
  static List<LogSuggestion> suggestions(
    List<TransactionModel> history,
    String input, {
    int limit = 3,
  }) {
    final words = input
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where(
          (w) =>
              w.length >= 2 &&
              w.runes.any(
                (r) =>
                    String.fromCharCode(r).toLowerCase() !=
                    String.fromCharCode(r).toUpperCase(),
              ),
        )
        .toList();
    if (words.isEmpty) return const [];
    final groups = <String, List<(String, TransactionModel)>>{};
    for (final tx in history) {
      if ((tx.category ?? '').toLowerCase() == 'transfer' || tx.isReceiptGroup)
        continue;
      final desc = _clean(tx.note);
      if (desc.length < 3) continue;
      final d = desc.toLowerCase();
      final parts = d.split(' ');
      if (!words.every((w) => parts.any((p) => p.startsWith(w)))) continue;
      groups.putIfAbsent(d, () => []).add((desc, tx));
    }
    final out = <LogSuggestion>[];
    for (final list in groups.values) {
      var latest = list.first;
      for (final e in list) {
        if (e.$2.date.isAfter(latest.$2.date)) latest = e;
      }
      out.add(
        LogSuggestion(
          latest.$1,
          latest.$2.category ?? '',
          latest.$2.type,
          latest.$2.amount,
          list.length,
        ),
      );
    }
    out.sort((a, b) => b.uses.compareTo(a.uses));
    return out.take(limit).toList();
  }
}
