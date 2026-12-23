import 'package:flutter/foundation.dart';

import '../../core/services/prefs.dart';
import 'capture_settings.dart';

/// Raw string persistence for the settings, so the store can be tested with a failing backend.
abstract class CaptureSettingsStorage {
  String? read();

  /// Returns false (or throws) when the value was not durably stored.
  Future<bool> write(String value);
}

class PrefsCaptureSettingsStorage implements CaptureSettingsStorage {
  const PrefsCaptureSettingsStorage();

  @override
  String? read() => Prefs.getString(AutoCaptureSettings.storageKey);

  @override
  Future<bool> write(String value) =>
      Prefs.setString(AutoCaptureSettings.storageKey, value);
}

/// How the last [AutoCaptureSettingsStore.load] ended.
enum CaptureSettingsLoadStatus {
  /// Nothing stored yet: defaults in use.
  missing,
  loaded,

  /// An older schema was upgraded in memory and re-saved.
  migrated,

  /// Stored value unusable: defaults in use, the stored value is left untouched until the next successful save.
  corrupted,

  /// Stored by a newer app version: defaults in use, the stored value is left untouched until the next successful save.
  unsupportedVersion,
}

/// The single source of truth for auto-capture settings. Device-wide (not account-scoped) because the
/// listener runs without a signed-in user. It never touches the network or Supabase.
class AutoCaptureSettingsStore extends ChangeNotifier {
  AutoCaptureSettingsStore._(this._storage);
  static final AutoCaptureSettingsStore instance = AutoCaptureSettingsStore._(
    const PrefsCaptureSettingsStorage(),
  );

  @visibleForTesting
  AutoCaptureSettingsStore.withStorage(CaptureSettingsStorage storage)
    : _storage = storage;

  final CaptureSettingsStorage _storage;
  AutoCaptureSettings _settings = AutoCaptureSettings.defaults();
  CaptureSettingsLoadStatus _status = CaptureSettingsLoadStatus.missing;
  bool _lastSaveFailed = false;
  Future<void> _tail = Future.value();

  AutoCaptureSettings get settings => _settings;
  CaptureSettingsLoadStatus get loadStatus => _status;

  /// True when the most recent change could not be saved (the in-memory settings were not changed).
  bool get lastSaveFailed => _lastSaveFailed;

  /// Reads the stored settings. Never throws: unusable data yields the defaults and a [loadStatus].
  Future<void> load() async {
    String? raw;
    try {
      raw = _storage.read();
    } catch (_) {
      _settings = AutoCaptureSettings.defaults();
      _status = CaptureSettingsLoadStatus.corrupted;
      notifyListeners();
      return;
    }
    if (raw == null) {
      _settings = AutoCaptureSettings.defaults();
      _status = CaptureSettingsLoadStatus.missing;
    } else {
      try {
        final r = AutoCaptureSettings.decodeWithMigration(raw);
        _settings = r.settings;
        _status = r.migrated
            ? CaptureSettingsLoadStatus.migrated
            : CaptureSettingsLoadStatus.loaded;
        if (r.migrated) await _persist(_settings);
      } on CaptureSettingsException catch (e) {
        debugPrint(
          'AutoCaptureSettings: stored settings unusable (${e.failure.name})',
        );
        _settings = AutoCaptureSettings.defaults();
        _status = e.failure == CaptureSettingsFailure.unsupportedVersion
            ? CaptureSettingsLoadStatus.unsupportedVersion
            : CaptureSettingsLoadStatus.corrupted;
      }
    }
    notifyListeners();
  }

  Future<bool> setEnabled(bool enabled) =>
      _update((s) => s.copyWith(enabled: enabled));
  Future<bool> setMode(CaptureMode mode) =>
      _update((s) => s.copyWith(mode: mode));
  Future<bool> setSources(Set<CaptureSourceCategory> sources) =>
      _update((s) => s.copyWith(sources: sources));
  Future<bool> addSource(CaptureSourceCategory source) =>
      _update((s) => s.copyWith(sources: {...s.sources, source}));
  Future<bool> removeSource(CaptureSourceCategory source) =>
      _update((s) => s.copyWith(sources: {...s.sources}..remove(source)));
  Future<bool> setApps(Set<String> apps) =>
      _update((s) => s.copyWith(apps: apps));
  Future<bool> setApp(String packageName, bool allowed) => _update(
    (s) => s.copyWith(
      apps: allowed
          ? {...s.apps, packageName}
          : ({...s.apps}..remove(packageName)),
    ),
  );

  /// Restores the defaults (still persisted, so an unusable stored value gets replaced).
  Future<bool> resetToDefaults() =>
      _update((_) => AutoCaptureSettings.defaults());

  /// Changes are applied one at a time, each on top of the previous result. A change becomes visible
  /// only after it was stored; on failure the previous settings stay in effect.
  Future<bool> _update(
    AutoCaptureSettings Function(AutoCaptureSettings) change,
  ) {
    final done = _tail.then((_) async {
      final next = change(_settings);
      final ok = await _persist(next);
      _lastSaveFailed = !ok;
      if (ok) {
        _settings = next;
        _status = CaptureSettingsLoadStatus.loaded;
      }
      notifyListeners();
      return ok;
    });
    _tail = done.then((_) {}, onError: (_) {});
    return done;
  }

  Future<bool> _persist(AutoCaptureSettings s) async {
    try {
      return await _storage.write(s.encode());
    } catch (e) {
      debugPrint('AutoCaptureSettings: save failed (${e.runtimeType})');
      return false;
    }
  }
}
