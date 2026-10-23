import 'dart:convert';

/// Row / payload type used by every hand-mapped model.
typedef Json = Map<String, dynamic>;

/// Lenient readers over decoded JSON maps (Supabase rows, prefs, edge-function replies).
extension JsonMapX on Map<String, dynamic> {
  String? str(String key) {
    final v = this[key];
    return v == null ? null : v.toString();
  }

  int? int_(String key) => _toNum(this[key])?.toInt();
  int? long(String key) => int_(key);
  double? dbl(String key) => _toNum(this[key])?.toDouble();

  bool? bool_(String key) {
    final v = this[key];
    if (v is bool) return v;
    if (v is String) return v == 'true' ? true : (v == 'false' ? false : null);
    return null;
  }

  Json? obj(String key) {
    final v = this[key];
    if (v is Map) return Map<String, dynamic>.from(v);
    return null;
  }

  List<dynamic>? arr(String key) {
    final v = this[key];
    return v is List ? v : null;
  }
}

num? _toNum(Object? v) {
  if (v == null) return null;
  if (v is num) return v;
  if (v is String) return num.tryParse(v.trim());
  return null;
}

num? asNum(Object? v) => _toNum(v);
double? asDoubleOrNull(Object? v) => _toNum(v)?.toDouble();
String? asStringOrNull(Object? v) => v?.toString();

/// Parses a JSON object string, or null when it is not one.
Json? decodeJsonObject(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    final v = jsonDecode(raw);
    if (v is Map) return Map<String, dynamic>.from(v);
  } catch (_) {}
  return null;
}

/// Casts a decoded list of maps.
List<Json> jsonObjects(Object? v) {
  if (v is! List) return const [];
  return [
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
  ];
}
