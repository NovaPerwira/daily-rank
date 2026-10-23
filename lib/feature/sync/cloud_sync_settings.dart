import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/services/prefs.dart';

/// The user's choice to keep a cloud copy of captured transactions. Its own setting, never derived
/// from auto-capture, and off until the user switches it on while signed in.
class CloudSyncSettings {
  static const int schemaVersion = 1;

  /// Native code reads this same key (`flutter.cloud_sync_settings`) and accepts only this exact schema.
  static const String storageKey = 'cloud_sync_settings';

  final bool enabled;
  final DateTime? optedInAt;

  /// The account that opted in. Sync runs only while this account is signed in, so a different user
  /// signing in on the same phone never uploads someone else's transactions.
  final String? userId;

  const CloudSyncSettings({required this.enabled, this.optedInAt, this.userId});
  const CloudSyncSettings.off() : this(enabled: false);

  Map<String, Object?> toJson() => {
    'schemaVersion': schemaVersion,
    'enabled': enabled,
    'optedInAt': optedInAt?.millisecondsSinceEpoch,
    'userId': userId,
  };

  String encode() => jsonEncode(toJson());

  /// Strict: anything but the exact schema throws [FormatException].
  static CloudSyncSettings decode(String raw) {
    final Object? parsed;
    try {
      parsed = jsonDecode(raw);
    } catch (_) {
      throw const FormatException('not valid JSON');
    }
    if (parsed is! Map<String, dynamic>) {
      throw const FormatException('not an object');
    }
    if (parsed.keys.toSet().difference({
          'schemaVersion',
          'enabled',
          'optedInAt',
          'userId',
        }).isNotEmpty ||
        parsed.length != 4) {
      throw const FormatException('unexpected fields');
    }
    if (parsed['schemaVersion'] != schemaVersion) {
      throw const FormatException('unsupported schema');
    }
    final enabled = parsed['enabled'];
    final at = parsed['optedInAt'];
    final user = parsed['userId'];
    if (enabled is! bool) throw const FormatException('enabled');
    if (at != null && at is! int) throw const FormatException('optedInAt');
    if (user != null && user is! String) throw const FormatException('userId');
    if (enabled && (user == null || at == null)) {
      throw const FormatException('enabled needs an owner');
    }
    return CloudSyncSettings(
      enabled: enabled,
      optedInAt: at == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(at as int),
      userId: user as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CloudSyncSettings &&
      other.enabled == enabled &&
      other.userId == userId &&
      other.optedInAt == optedInAt;

  @override
  int get hashCode => Object.hash(enabled, userId, optedInAt);
}

abstract class KeyValueStorage {
  String? read();
  Future<bool> write(String value);
}

class PrefsKeyValueStorage implements KeyValueStorage {
  final String key;
  const PrefsKeyValueStorage(this.key);

  @override
  String? read() => Prefs.getString(key);

  @override
  Future<bool> write(String value) => Prefs.setString(key, value);
}

/// Single source of truth for the sync choice. A change is visible only after it was stored; unreadable
/// stored data means "off" (sync never starts by accident).
class CloudSyncSettingsStore extends ChangeNotifier {
  CloudSyncSettingsStore._(this._storage);
  static final CloudSyncSettingsStore instance = CloudSyncSettingsStore._(
    const PrefsKeyValueStorage(CloudSyncSettings.storageKey),
  );

  @visibleForTesting
  CloudSyncSettingsStore.withStorage(KeyValueStorage storage)
    : _storage = storage;

  final KeyValueStorage _storage;
  CloudSyncSettings _settings = const CloudSyncSettings.off();
  bool _unreadable = false;
  bool _lastSaveFailed = false;

  CloudSyncSettings get settings => _settings;

  /// The stored value could not be read, so sync is off until the user decides again.
  bool get unreadable => _unreadable;
  bool get lastSaveFailed => _lastSaveFailed;

  void load() {
    try {
      final raw = _storage.read();
      _settings = raw == null
          ? const CloudSyncSettings.off()
          : CloudSyncSettings.decode(raw);
      _unreadable = false;
    } catch (_) {
      _settings = const CloudSyncSettings.off();
      _unreadable = true;
    }
    notifyListeners();
  }

  Future<bool> enable({required String userId, DateTime? now}) => _save(
    CloudSyncSettings(
      enabled: true,
      userId: userId,
      optedInAt: now ?? DateTime.now(),
    ),
  );

  Future<bool> disable() => _save(const CloudSyncSettings.off());

  Future<bool> _save(CloudSyncSettings next) async {
    bool ok;
    try {
      ok = await _storage.write(next.encode());
    } catch (_) {
      ok = false;
    }
    _lastSaveFailed = !ok;
    if (ok) {
      _settings = next;
      _unreadable = false;
    }
    notifyListeners();
    return ok;
  }
}
