import 'dart:convert';

import '../../core/services/prefs.dart';
import '../../core/util/format.dart';
import 'close_day_logic.dart';

/// How each day was closed (confirmed items or "nothing to record"), kept on the device per account.
/// The closed days themselves live in `JourneyStore.checkIns`; this only adds the kind, so a future
/// sync or a check against empty-day abuse can tell the two apart.
class CloseKindStore {
  CloseKindStore._();

  static String _key() => 'close_kinds_v1:${AccountScope.user ?? 'guest'}';

  static Map<String, String> _read() {
    try {
      final raw = Prefs.getString(_key());
      if (raw == null) return {};
      final o = jsonDecode(raw);
      return o is Map
          ? {for (final e in o.entries) e.key.toString(): e.value.toString()}
          : {};
    } catch (_) {
      return {};
    }
  }

  static void set(DateTime day, CloseKind kind) {
    final m = _read()..[Dates.iso(day)] = kind.name;
    Prefs.setString(_key(), jsonEncode(m));
  }

  static CloseKind? get(DateTime day) =>
      CloseKind.parse(_read()[Dates.iso(day)]);

  /// Days closed as "nothing to record" among [days]; a high share is a signal, not a rule.
  static int emptyCount(Iterable<DateTime> days) =>
      days.where((d) => get(d) == CloseKind.empty).length;
}
