import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/services/prefs.dart';
import 'package:life_rank/feature/autocapture/capture_settings.dart';
import 'package:life_rank/feature/autocapture/capture_settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = AutoCaptureSettings.storageKey;

class _FakeStorage implements CaptureSettingsStorage {
  String? value;
  bool failWrites = false;
  int failNextWrites = 0;
  bool throwOnWrite = false;
  bool throwOnRead = false;
  int writes = 0;

  @override
  String? read() {
    if (throwOnRead) throw StateError('read failed');
    return value;
  }

  @override
  Future<bool> write(String v) async {
    if (throwOnWrite) throw StateError('write failed');
    if (failNextWrites > 0) {
      failNextWrites--;
      throw StateError('write failed');
    }
    if (failWrites) return false;
    writes++;
    value = v;
    return true;
  }
}

Future<AutoCaptureSettingsStore> _prefsStore(
  Map<String, Object> initial,
) async {
  SharedPreferences.setMockInitialValues(initial);
  Prefs.useInstance(await SharedPreferences.getInstance());
  final store = AutoCaptureSettingsStore.withStorage(
    const PrefsCaptureSettingsStorage(),
  );
  await store.load();
  return store;
}

Future<AutoCaptureSettingsStore> _fakeStore(_FakeStorage s) async {
  final store = AutoCaptureSettingsStore.withStorage(s);
  await store.load();
  return store;
}

String _v1({
  Object enabled = true,
  Object sources = const ['bank'],
  Object mode = 'hybrid',
  Object privacy = 'local',
  Object version = 1,
}) => jsonEncode({
  'schemaVersion': version,
  'enabled': enabled,
  'sources': sources,
  'mode': mode,
  'privacy': privacy,
});

void main() {
  group('defaults', () {
    test('initial defaults', () async {
      final store = await _prefsStore({});
      expect(store.loadStatus, CaptureSettingsLoadStatus.missing);
      expect(store.settings.enabled, isTrue);
      expect(store.settings.sources, {
        CaptureSourceCategory.bank,
        CaptureSourceCategory.wallet,
        CaptureSourceCategory.commerce,
      });
      expect(store.settings.mode, CaptureMode.hybrid);
      expect(store.settings.privacy, CapturePrivacy.local);
    });

    test('loading defaults does not write anything', () async {
      final s = _FakeStorage();
      await _fakeStore(s);
      expect(s.writes, 0);
      expect(s.value, isNull);
    });

    test('settings are immutable', () {
      expect(
        () => AutoCaptureSettings.defaults().sources.add(
          CaptureSourceCategory.bank,
        ),
        throwsUnsupportedError,
      );
    });

    test('stored form holds only configuration', () {
      expect(AutoCaptureSettings.defaults().toJson().keys.toSet(), {
        'schemaVersion',
        'enabled',
        'sources',
        'mode',
        'privacy',
        'apps',
      });
    });

    test('no app is picked until the user picks one', () {
      expect(AutoCaptureSettings.defaults().apps, isEmpty);
    });
  });

  group('apps', () {
    test('picked apps round-trip in a canonical order', () {
      final s = AutoCaptureSettings.defaults().copyWith(
        apps: {'z.app', 'a.app'},
      );
      expect(s.toJson()['apps'], ['a.app', 'z.app']);
      expect(AutoCaptureSettings.decode(s.encode()), s);
    });

    test('settings differing only in apps are not equal', () {
      final a = AutoCaptureSettings.defaults();
      expect(a == a.copyWith(apps: {'a.app'}), isFalse);
    });

    test('store sets and clears one app', () async {
      final store = await _prefsStore({});
      expect(await store.setApp('a.app', true), isTrue);
      expect(store.settings.apps, {'a.app'});
      expect(await store.setApp('a.app', false), isTrue);
      expect(store.settings.apps, isEmpty);
    });

    for (final bad in <Object?>[
      null,
      'a.app',
      [1],
      [''],
      ['a.app', 'a.app'],
    ]) {
      test('invalid apps $bad is rejected', () {
        final json = jsonEncode({
          ...AutoCaptureSettings.defaults().toJson(),
          'apps': bad,
        });
        expect(
          () => AutoCaptureSettings.decode(json),
          throwsA(isA<CaptureSettingsException>()),
        );
      });
    }

    test('schema 1 migrates with no app picked and is re-saved', () async {
      final store = await _prefsStore({
        _key: _v1(sources: const ['wallet']),
      });
      expect(store.loadStatus, CaptureSettingsLoadStatus.migrated);
      expect(store.settings.apps, isEmpty);
      expect(store.settings.sources, {CaptureSourceCategory.wallet});
      final stored = jsonDecode(Prefs.getString(_key)!) as Map<String, dynamic>;
      expect(stored['schemaVersion'], 2);
      expect(stored['apps'], isEmpty);
    });
  });

  group('persistence', () {
    test('save and reload through SharedPreferences', () async {
      final a = await _prefsStore({});
      expect(await a.setMode(CaptureMode.manualReview), isTrue);
      expect(await a.setEnabled(false), isTrue);
      expect(await a.setSources({CaptureSourceCategory.wallet}), isTrue);

      final b = AutoCaptureSettingsStore.withStorage(
        const PrefsCaptureSettingsStorage(),
      );
      await b.load();
      expect(b.loadStatus, CaptureSettingsLoadStatus.loaded);
      expect(b.settings, a.settings);
      expect(b.settings.enabled, isFalse);
      expect(b.settings.mode, CaptureMode.manualReview);
      expect(b.settings.sources, {CaptureSourceCategory.wallet});
    });

    for (final m in CaptureMode.values) {
      test('mode ${m.name} round-trips', () async {
        final store = await _prefsStore({});
        expect(await store.setMode(m), isTrue);
        expect(AutoCaptureSettings.decode(Prefs.getString(_key)!).mode, m);
      });
    }

    test('enable and disable', () async {
      final store = await _prefsStore({});
      await store.setEnabled(false);
      expect(store.settings.enabled, isFalse);
      expect(
        AutoCaptureSettings.decode(Prefs.getString(_key)!).enabled,
        isFalse,
      );
      await store.setEnabled(true);
      expect(store.settings.enabled, isTrue);
    });

    test('add and remove sources', () async {
      final store = await _prefsStore({});
      await store.removeSource(CaptureSourceCategory.bank);
      expect(store.settings.sources, {
        CaptureSourceCategory.wallet,
        CaptureSourceCategory.commerce,
      });
      await store.removeSource(CaptureSourceCategory.bank); // already absent
      expect(store.settings.sources.length, 2);
      await store.addSource(CaptureSourceCategory.bank);
      await store.addSource(CaptureSourceCategory.bank); // already present
      expect(store.settings.sources.length, 3);
      await store.setSources({});
      expect(store.settings.sources, isEmpty);
      expect(
        AutoCaptureSettings.decode(Prefs.getString(_key)!).sources,
        isEmpty,
      );
    });

    test('equal settings serialize identically regardless of source order', () {
      final a = AutoCaptureSettings(
        enabled: true,
        sources: {CaptureSourceCategory.commerce, CaptureSourceCategory.bank},
        mode: CaptureMode.hybrid,
      );
      final b = AutoCaptureSettings(
        enabled: true,
        sources: {CaptureSourceCategory.bank, CaptureSourceCategory.commerce},
        mode: CaptureMode.hybrid,
      );
      expect(a.encode(), b.encode());
      expect(a, b);
    });

    test('does not touch other preferences', () async {
      final store = await _prefsStore({
        'transaction_reminder_enabled': true,
        'theme': 'dark',
      });
      await store.setMode(CaptureMode.automatic);
      expect(Prefs.getBool('transaction_reminder_enabled'), isTrue);
      expect(Prefs.getString('theme'), 'dark');
    });

    test(
      'concurrent changes are applied in order without losing any',
      () async {
        final store = await _prefsStore({});
        await Future.wait([
          store.removeSource(CaptureSourceCategory.bank),
          store.removeSource(CaptureSourceCategory.wallet),
          store.setMode(CaptureMode.automatic),
        ]);
        expect(store.settings.sources, {CaptureSourceCategory.commerce});
        expect(store.settings.mode, CaptureMode.automatic);
      },
    );
  });

  group('validation', () {
    test('valid payload decodes', () {
      final s = AutoCaptureSettings.decode(
        _v1(sources: ['bank', 'commerce'], mode: 'automatic'),
      );
      expect(s.sources, {
        CaptureSourceCategory.bank,
        CaptureSourceCategory.commerce,
      });
      expect(s.mode, CaptureMode.automatic);
    });

    test('invalid source categories are rejected, not skipped', () {
      for (final bad in [
        ['crypto'],
        ['bank', 'Bank'],
        ['BANK'],
        [''],
        [1],
        [null],
        ['bank', 'bank'],
        'bank',
      ]) {
        expect(
          () => AutoCaptureSettings.decode(_v1(sources: bad)),
          throwsA(isA<CaptureSettingsException>()),
          reason: '$bad',
        );
      }
      expect(CaptureSourceCategory.tryParse('crypto'), isNull);
      expect(CaptureSourceCategory.tryParse(null), isNull);
      expect(
        CaptureSourceCategory.tryParse('wallet'),
        CaptureSourceCategory.wallet,
      );
    });

    test('invalid modes are rejected', () {
      for (final bad in [
        'auto',
        'Hybrid',
        'manual_review',
        '',
        null,
        1,
        true,
      ]) {
        final json = jsonEncode({
          'schemaVersion': 1,
          'enabled': true,
          'sources': ['bank'],
          'mode': bad,
          'privacy': 'local',
        });
        expect(
          () => AutoCaptureSettings.decode(json),
          throwsA(isA<CaptureSettingsException>()),
          reason: '$bad',
        );
      }
      expect(CaptureMode.tryParse('manualReview'), CaptureMode.manualReview);
      expect(CaptureMode.tryParse('manual'), isNull);
    });

    test('privacy other than local is rejected', () {
      for (final bad in ['cloud', 'LOCAL', '']) {
        expect(
          () => AutoCaptureSettings.decode(_v1(privacy: bad)),
          throwsA(isA<CaptureSettingsException>()),
          reason: bad,
        );
      }
    });

    test('wrong types and unexpected fields are rejected', () {
      expect(
        () => AutoCaptureSettings.decode(_v1(enabled: 'true')),
        throwsA(isA<CaptureSettingsException>()),
      );
      expect(
        () => AutoCaptureSettings.decode(_v1(enabled: 1)),
        throwsA(isA<CaptureSettingsException>()),
      );
      final extra = jsonDecode(_v1()) as Map<String, dynamic>
        ..['note'] = 'Transfer from X';
      expect(
        () => AutoCaptureSettings.decode(jsonEncode(extra)),
        throwsA(isA<CaptureSettingsException>()),
      );
      final missing = jsonDecode(_v1()) as Map<String, dynamic>..remove('mode');
      expect(
        () => AutoCaptureSettings.decode(jsonEncode(missing)),
        throwsA(isA<CaptureSettingsException>()),
      );
    });

    test('error messages never echo the stored content', () {
      try {
        AutoCaptureSettings.decode(
          _v1(sources: ['Rp 1.500.000 dari 1234567890']),
        );
        fail('should throw');
      } on CaptureSettingsException catch (e) {
        expect(e.toString(), isNot(contains('1234567890')));
      }
    });
  });

  group('corrupted and unsupported stored configuration', () {
    for (final entry in {
      'not json': 'not json {',
      'empty string': '',
      'json array': '[1,2]',
      'json null': 'null',
      'bad version type':
          '{"schemaVersion":"1","enabled":true,"sources":[],"mode":"hybrid","privacy":"local"}',
      'version zero explicit':
          '{"schemaVersion":0,"enabled":true,"sources":[],"mode":"hybrid","privacy":"local"}',
      'unknown source':
          '{"schemaVersion":1,"enabled":true,"sources":["crypto"],"mode":"hybrid","privacy":"local"}',
      'unknown mode':
          '{"schemaVersion":1,"enabled":true,"sources":["bank"],"mode":"yolo","privacy":"local"}',
    }.entries) {
      test(
        '${entry.key} falls back to defaults and keeps the stored value',
        () async {
          final store = await _prefsStore({_key: entry.value});
          expect(store.loadStatus, CaptureSettingsLoadStatus.corrupted);
          expect(store.settings, AutoCaptureSettings.defaults());
          expect(Prefs.getString(_key), entry.value); // not overwritten by load
        },
      );
    }

    test('non-string stored value does not crash', () async {
      final store = await _prefsStore({_key: 42});
      expect(store.loadStatus, CaptureSettingsLoadStatus.corrupted);
      expect(store.settings, AutoCaptureSettings.defaults());
    });

    test('a read that throws falls back to defaults', () async {
      final s = _FakeStorage()..throwOnRead = true;
      final store = await _fakeStore(s);
      expect(store.loadStatus, CaptureSettingsLoadStatus.corrupted);
      expect(store.settings, AutoCaptureSettings.defaults());
    });

    test(
      'newer schema is reported as unsupported and left untouched',
      () async {
        final newer = _v1(version: 99);
        final store = await _prefsStore({_key: newer});
        expect(store.loadStatus, CaptureSettingsLoadStatus.unsupportedVersion);
        expect(store.settings, AutoCaptureSettings.defaults());
        expect(Prefs.getString(_key), newer);
      },
    );

    test('the next successful change replaces a corrupted value', () async {
      final store = await _prefsStore({_key: 'garbage'});
      expect(await store.setMode(CaptureMode.manualReview), isTrue);
      expect(store.loadStatus, CaptureSettingsLoadStatus.loaded);
      expect(
        AutoCaptureSettings.decode(Prefs.getString(_key)!).mode,
        CaptureMode.manualReview,
      );
    });

    test('resetToDefaults replaces a corrupted value', () async {
      final store = await _prefsStore({_key: 'garbage'});
      expect(await store.resetToDefaults(), isTrue);
      expect(
        AutoCaptureSettings.decode(Prefs.getString(_key)!),
        AutoCaptureSettings.defaults(),
      );
    });
  });

  group('migration', () {
    test(
      'schema 0 (no schemaVersion) migrates to the current schema and is re-saved',
      () async {
        final v0 = jsonEncode({
          'enabled': false,
          'sources': ['wallet', 'bank'],
          'mode': 'manualReview',
        });
        final store = await _prefsStore({_key: v0});
        expect(store.loadStatus, CaptureSettingsLoadStatus.migrated);
        expect(store.settings.enabled, isFalse);
        expect(store.settings.mode, CaptureMode.manualReview);
        expect(store.settings.sources, {
          CaptureSourceCategory.bank,
          CaptureSourceCategory.wallet,
        });
        expect(store.settings.privacy, CapturePrivacy.local);

        final stored =
            jsonDecode(Prefs.getString(_key)!) as Map<String, dynamic>;
        expect(stored['schemaVersion'], AutoCaptureSettings.schemaVersion);
        expect(stored['privacy'], 'local');

        final again = AutoCaptureSettingsStore.withStorage(
          const PrefsCaptureSettingsStorage(),
        );
        await again.load();
        expect(again.loadStatus, CaptureSettingsLoadStatus.loaded);
        expect(again.settings, store.settings);
      },
    );

    test('schema 0 with an invalid value is rejected, not repaired', () async {
      final v0 = jsonEncode({
        'enabled': true,
        'sources': ['crypto'],
        'mode': 'hybrid',
      });
      final store = await _prefsStore({_key: v0});
      expect(store.loadStatus, CaptureSettingsLoadStatus.corrupted);
      expect(Prefs.getString(_key), v0);
    });

    test('schema 0 with extra fields is rejected', () {
      final v0 = jsonEncode({
        'enabled': true,
        'sources': [],
        'mode': 'hybrid',
        'lastText': 'x',
      });
      expect(
        () => AutoCaptureSettings.decode(v0),
        throwsA(isA<CaptureSettingsException>()),
      );
    });

    test('migrate does not mutate its input', () {
      final input = <String, dynamic>{
        'enabled': true,
        'sources': ['bank'],
        'mode': 'hybrid',
      };
      AutoCaptureSettings.migrate(input);
      expect(input.containsKey('schemaVersion'), isFalse);
    });

    test('current schema is not reported as migrated', () {
      expect(
        AutoCaptureSettings.decodeWithMigration(
          AutoCaptureSettings.defaults().encode(),
        ).migrated,
        isFalse,
      );
    });

    test(
      'migration whose re-save fails still yields the migrated settings',
      () async {
        final s = _FakeStorage()
          ..value = jsonEncode({
            'enabled': true,
            'sources': ['bank'],
            'mode': 'automatic',
          })
          ..failWrites = true;
        final store = await _fakeStore(s);
        expect(store.loadStatus, CaptureSettingsLoadStatus.migrated);
        expect(store.settings.mode, CaptureMode.automatic);
      },
    );
  });

  group('persistence failures', () {
    test(
      'a write that returns false leaves the settings unchanged and reports the failure',
      () async {
        final s = _FakeStorage();
        final store = await _fakeStore(s);
        s.failWrites = true;
        expect(await store.setMode(CaptureMode.automatic), isFalse);
        expect(store.settings.mode, CaptureMode.hybrid);
        expect(store.lastSaveFailed, isTrue);
        expect(s.value, isNull);
      },
    );

    test('a write that throws leaves the settings unchanged', () async {
      final s = _FakeStorage();
      final store = await _fakeStore(s);
      s.throwOnWrite = true;
      expect(await store.setEnabled(false), isFalse);
      expect(store.settings.enabled, isTrue);
      expect(store.lastSaveFailed, isTrue);
    });

    test('the store recovers once writes work again', () async {
      final s = _FakeStorage();
      final store = await _fakeStore(s);
      s.failWrites = true;
      await store.removeSource(CaptureSourceCategory.bank);
      s.failWrites = false;
      expect(await store.removeSource(CaptureSourceCategory.bank), isTrue);
      expect(store.lastSaveFailed, isFalse);
      expect(
        store.settings.sources.contains(CaptureSourceCategory.bank),
        isFalse,
      );
      expect(AutoCaptureSettings.decode(s.value!), store.settings);
    });

    test('a failed change does not block later queued changes', () async {
      final s = _FakeStorage();
      final store = await _fakeStore(s);
      s.failNextWrites = 1;
      final first = store.setMode(CaptureMode.automatic);
      final second = store.setEnabled(false);
      expect(await first, isFalse);
      expect(await second, isTrue);
      expect(store.settings.mode, CaptureMode.hybrid);
      expect(store.settings.enabled, isFalse);
    });

    test('listeners are notified on success and on failure', () async {
      final s = _FakeStorage();
      final store = await _fakeStore(s);
      var n = 0;
      store.addListener(() => n++);
      await store.setEnabled(false);
      s.failWrites = true;
      await store.setEnabled(true);
      expect(n, 2);
    });
  });
}
