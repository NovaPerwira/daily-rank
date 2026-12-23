import 'dart:convert';

/// Which kinds of notification senders auto-capture may read.
enum CaptureSourceCategory {
  bank,
  wallet,
  commerce;

  /// Exact, case-sensitive match; anything else is not a supported category.
  static CaptureSourceCategory? tryParse(Object? name) {
    if (name is! String) return null;
    for (final c in values) {
      if (c.name == name) return c;
    }
    return null;
  }
}

/// What happens to a detected transaction.
/// [automatic] records everything, [hybrid] records only high-confidence ones and asks about the rest,
/// [manualReview] always asks.
enum CaptureMode {
  automatic,
  hybrid,
  manualReview;

  static CaptureMode? tryParse(Object? name) {
    if (name is! String) return null;
    for (final m in values) {
      if (m.name == name) return m;
    }
    return null;
  }
}

/// Where captured data may go. Only [local] exists: nothing is uploaded by auto-capture.
enum CapturePrivacy {
  local;

  static CapturePrivacy? tryParse(Object? name) {
    if (name is! String) return null;
    for (final p in values) {
      if (p.name == name) return p;
    }
    return null;
  }
}

enum CaptureSettingsFailure { corrupted, unsupportedVersion }

/// Thrown for a stored configuration that cannot be used. The message never contains the stored text.
class CaptureSettingsException implements Exception {
  final CaptureSettingsFailure failure;
  final String message;
  const CaptureSettingsException(this.failure, this.message);

  @override
  String toString() => 'CaptureSettingsException(${failure.name}): $message';
}

/// Feature configuration only. It holds no notification text, no transaction data and no Android
/// permission state (listener access is read from the OS, never stored here), and `enabled == true`
/// is not consent: capture still needs the user's explicit opt-in and OS access.
class AutoCaptureSettings {
  /// Version written by [toJson]. Bump it together with a step in [AutoCaptureSettings.migrate].
  static const int schemaVersion = 2;

  /// Persisted under this key as one JSON string (readable by native code as `flutter.<key>`).
  static const String storageKey = 'auto_capture_settings';

  final bool enabled;
  final Set<CaptureSourceCategory> sources;
  final CaptureMode mode;
  final CapturePrivacy privacy;

  /// Package names of the apps the user explicitly chose to be read. Empty by default: nothing is
  /// read until the user picks apps (asked before notification access is requested).
  final Set<String> apps;

  AutoCaptureSettings({
    required this.enabled,
    required Set<CaptureSourceCategory> sources,
    required this.mode,
    this.privacy = CapturePrivacy.local,
    Set<String> apps = const {},
  }) : sources = Set.unmodifiable(sources),
       apps = Set.unmodifiable(apps);

  factory AutoCaptureSettings.defaults() => AutoCaptureSettings(
    enabled: true,
    sources: CaptureSourceCategory.values.toSet(),
    mode: CaptureMode.hybrid,
  );

  AutoCaptureSettings copyWith({
    bool? enabled,
    Set<CaptureSourceCategory>? sources,
    CaptureMode? mode,
    Set<String>? apps,
  }) => AutoCaptureSettings(
    enabled: enabled ?? this.enabled,
    sources: sources ?? this.sources,
    mode: mode ?? this.mode,
    privacy: privacy,
    apps: apps ?? this.apps,
  );

  /// Canonical form: sources in declaration order and apps sorted, so equal settings serialize identically.
  Map<String, Object> toJson() => {
    'schemaVersion': schemaVersion,
    'enabled': enabled,
    'sources': [
      for (final c in CaptureSourceCategory.values)
        if (sources.contains(c)) c.name,
    ],
    'mode': mode.name,
    'privacy': privacy.name,
    'apps': apps.toList()..sort(),
  };

  String encode() => jsonEncode(toJson());

  /// Strict decode of a stored string, migrating older schemas. Throws [CaptureSettingsException]
  /// for malformed JSON, unknown keys/values, duplicates or a schema newer than this build.
  static AutoCaptureSettings decode(String raw) =>
      decodeWithMigration(raw).settings;

  static ({AutoCaptureSettings settings, bool migrated}) decodeWithMigration(
    String raw,
  ) {
    Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } catch (_) {
      throw const CaptureSettingsException(
        CaptureSettingsFailure.corrupted,
        'not valid JSON',
      );
    }
    if (parsed is! Map<String, dynamic>) {
      throw const CaptureSettingsException(
        CaptureSettingsFailure.corrupted,
        'not a JSON object',
      );
    }
    final from = _versionOf(parsed);
    final migrated = migrate(parsed);
    return (settings: _fromCurrent(migrated), migrated: from != schemaVersion);
  }

  /// A payload without `schemaVersion` is schema 0 (`enabled`, `sources`, `mode` only).
  static int _versionOf(Map<String, dynamic> json) {
    if (!json.containsKey('schemaVersion')) return 0;
    final v = json['schemaVersion'];
    if (v is! int || v < 1) {
      throw const CaptureSettingsException(
        CaptureSettingsFailure.corrupted,
        'invalid schemaVersion',
      );
    }
    if (v > schemaVersion) {
      throw const CaptureSettingsException(
        CaptureSettingsFailure.unsupportedVersion,
        'written by a newer app version',
      );
    }
    return v;
  }

  /// Applies one step per version until the map is at [schemaVersion]. Never mutates [json].
  static Map<String, dynamic> migrate(Map<String, dynamic> json) {
    var version = _versionOf(json);
    var current = Map<String, dynamic>.of(json);
    while (version < schemaVersion) {
      switch (version) {
        case 0:
          // v0 -> v1: adds the explicit schemaVersion and privacy fields.
          _requireKeys(current, const {'enabled', 'sources', 'mode'});
          current = {
            ...current,
            'schemaVersion': 1,
            'privacy': CapturePrivacy.local.name,
          };
        case 1:
          // v1 -> v2: adds the apps the user picked. None yet: they choose before anything is read.
          _requireKeys(current, const {
            'schemaVersion',
            'enabled',
            'sources',
            'mode',
            'privacy',
          });
          current = {...current, 'schemaVersion': 2, 'apps': const <String>[]};
        default:
          throw const CaptureSettingsException(
            CaptureSettingsFailure.corrupted,
            'no migration path',
          );
      }
      version = _versionOf(current);
    }
    return current;
  }

  static Never _bad(String message) =>
      throw CaptureSettingsException(CaptureSettingsFailure.corrupted, message);

  static void _requireKeys(Map<String, dynamic> json, Set<String> keys) {
    final present = json.keys.toSet();
    if (present.difference(keys).isNotEmpty ||
        keys.difference(present).isNotEmpty) {
      throw const CaptureSettingsException(
        CaptureSettingsFailure.corrupted,
        'unexpected or missing fields',
      );
    }
  }

  static AutoCaptureSettings _fromCurrent(Map<String, dynamic> json) {
    _requireKeys(json, const {
      'schemaVersion',
      'enabled',
      'sources',
      'mode',
      'privacy',
      'apps',
    });
    final enabled = json['enabled'];
    if (enabled is! bool) {
      _bad('enabled must be a boolean');
    }
    final rawSources = json['sources'];
    if (rawSources is! List) {
      _bad('sources must be a list');
    }
    final sources = <CaptureSourceCategory>{};
    for (final s in rawSources) {
      final c = CaptureSourceCategory.tryParse(s);
      if (c == null) {
        _bad('unsupported source category');
      }
      if (!sources.add(c)) {
        _bad('duplicate source category');
      }
    }
    final mode = CaptureMode.tryParse(json['mode']);
    if (mode == null) {
      _bad('unsupported capture mode');
    }
    final privacy = CapturePrivacy.tryParse(json['privacy']);
    if (privacy == null) {
      _bad('unsupported privacy mode');
    }
    final rawApps = json['apps'];
    if (rawApps is! List) {
      _bad('apps must be a list');
    }
    final apps = <String>{};
    for (final a in rawApps) {
      if (a is! String || a.isEmpty) {
        _bad('apps must be package names');
      }
      if (!apps.add(a)) {
        _bad('duplicate app');
      }
    }
    return AutoCaptureSettings(
      enabled: enabled,
      sources: sources,
      mode: mode,
      privacy: privacy,
      apps: apps,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AutoCaptureSettings &&
      other.enabled == enabled &&
      other.mode == mode &&
      other.privacy == privacy &&
      other.apps.length == apps.length &&
      other.apps.containsAll(apps) &&
      other.sources.length == sources.length &&
      other.sources.containsAll(sources);

  @override
  int get hashCode => Object.hash(
    enabled,
    mode,
    privacy,
    Object.hashAllUnordered(sources),
    Object.hashAllUnordered(apps),
  );
}
