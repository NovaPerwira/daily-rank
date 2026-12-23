import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/ui/components.dart';
import 'package:life_rank/feature/autocapture/capture_settings.dart';
import 'package:life_rank/feature/autocapture/capture_settings_store.dart';
import 'package:life_rank/feature/autocapture/notification_access.dart';
import 'package:life_rank/feature/autocapture/ui/auto_capture_screen.dart';
import 'package:life_rank/feature/autocapture/ui/capture_consent.dart';

import 'test_support.dart';

const _all = {
  CaptureSourceCategory.bank,
  CaptureSourceCategory.wallet,
  CaptureSourceCategory.commerce,
};

class _Harness {
  final FakeSettingsStorage storage;
  final FakeAccessGateway gateway;
  final AutoCaptureSettingsStore settings;
  final NotificationAccessStore access;
  int manualEntryTaps = 0;
  _Harness(this.storage, this.gateway, this.settings, this.access);

  AutoCaptureSettings get stored => AutoCaptureSettings.decode(storage.value!);
}

/// Lets the purpose sheet finish sliding in: one frame starts the route, the next ends the animation.
Future<void> _openSheet(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Confirms the purpose sheet that guards switching auto-capture on.
Future<void> _agree(WidgetTester tester) async {
  await _openSheet(tester);
  await tester.tap(find.text('Setuju dan aktifkan'));
  await tester.pump(const Duration(milliseconds: 500));
}

/// One synthetic app per category; labels and package IDs are made up.
CaptureSourceApp _appFor(CaptureSourceCategory c) =>
    CaptureSourceApp('test.${c.name}', 'Contoh ${c.name}', c);

/// [verified] decides which categories have an app. With nothing [stored], every available app starts
/// picked (a user who already chose); pass [stored] to start from other settings.
Future<_Harness> _pump(
  WidgetTester tester, {
  NotificationAccess access = NotificationAccess.notGranted,
  Set<CaptureSourceCategory> verified = const {},
  String? stored,
}) async {
  tester.view.physicalSize = const Size(800, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final apps = [
    for (final c in CaptureSourceCategory.values)
      if (verified.contains(c)) _appFor(c),
  ];
  final storage = FakeSettingsStorage()
    ..value =
        stored ??
        (apps.isEmpty
            ? null
            : AutoCaptureSettings.defaults()
                  .copyWith(apps: {for (final a in apps) a.packageName})
                  .encode());
  final gateway = FakeAccessGateway(access, apps);
  final settings = AutoCaptureSettingsStore.withStorage(storage);
  await settings.load();
  final accessStore = NotificationAccessStore.withGateway(gateway);
  final h = _Harness(storage, gateway, settings, accessStore);
  await tester.pumpWidget(
    MaterialApp(
      home: AutoCaptureScreen(
        settingsStore: settings,
        accessStore: accessStore,
        onManualEntry: () => h.manualEntryTaps++,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return h;
}

/// Simulates leaving the app (e.g. to Android settings) and coming back.
Future<void> _leaveAndReturn(WidgetTester tester) async {
  final b = tester.binding;
  b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  b.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  b.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  b.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  b.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump();
  await tester.pump();
}

/// Opens the access sheet, keeps the picked apps, and asks to open Android settings.
Future<void> _grantViaSheet(WidgetTester tester) async {
  await tester.tap(find.text('Beri akses notifikasi'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Lanjut'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Buka Pengaturan Android'));
  await tester.pumpAndSettle();
}

Switch _switchAt(WidgetTester tester, int i) =>
    tester.widget<Switch>(find.byType(Switch).at(i));

void main() {
  group('state rendering', () {
    testWidgets(
      'default settings with no Android access: permission missing, never "ready"',
      (tester) async {
        await _pump(tester);
        expect(find.text('Perlu akses notifikasi'), findsOneWidget);
        expect(find.text('Beri akses notifikasi'), findsOneWidget);
        expect(find.text('Siap mencatat'), findsNothing);
      },
    );

    testWidgets(
      'shows the defaults: master on, all sources on, hybrid selected',
      (tester) async {
        await _pump(tester);
        for (var i = 0; i < 4; i++) {
          expect(_switchAt(tester, i).value, isTrue, reason: 'switch $i');
        }
        expect(find.text('Hybrid (disarankan)'), findsOneWidget);
        expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
        expect(
          find.textContaining('Privasi: hanya di perangkat'),
          findsOneWidget,
        );
      },
    );

    testWidgets('shows the checking state until Android answers', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = AutoCaptureSettingsStore.withStorage(
        FakeSettingsStorage(),
      );
      final access = NotificationAccessStore.withGateway(FakeAccessGateway());
      await tester.pumpWidget(
        MaterialApp(
          home: AutoCaptureScreen(settingsStore: settings, accessStore: access),
        ),
      );
      expect(find.text('Memeriksa akses notifikasi…'), findsOneWidget);
      expect(find.text('Siap mencatat'), findsNothing);
      await tester.pump();
      await tester.pump();
      expect(find.text('Memeriksa akses notifikasi…'), findsNothing);
    });

    testWidgets(
      'granted access with verified sources: ready, no manual-entry nag',
      (tester) async {
        await _pump(tester, access: NotificationAccess.granted, verified: _all);
        expect(find.text('Siap mencatat'), findsOneWidget);
        expect(find.text('Beri akses notifikasi'), findsNothing);
        expect(find.text('Catat transaksi manual'), findsNothing);
      },
    );

    testWidgets(
      'granted access, some sources verified: partially supported names the gaps',
      (tester) async {
        await _pump(
          tester,
          access: NotificationAccess.granted,
          verified: {CaptureSourceCategory.bank},
        );
        expect(find.text('Sebagian sumber didukung'), findsOneWidget);
        expect(
          find.textContaining(
            'E-wallet, Belanja online belum punya aplikasi terverifikasi',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'granted access but no verified sources: does not claim capture works',
      (tester) async {
        await _pump(tester, access: NotificationAccess.granted);
        expect(find.text('Belum ada sumber yang didukung'), findsOneWidget);
        expect(find.text('Siap mencatat'), findsNothing);
        expect(find.text('Catat transaksi manual'), findsOneWidget);
      },
    );

    testWidgets('unsupported platform', (tester) async {
      await _pump(tester, access: NotificationAccess.unsupported);
      expect(find.text('Tidak tersedia di perangkat ini'), findsOneWidget);
      expect(find.text('Beri akses notifikasi'), findsNothing);
      expect(find.text('Catat transaksi manual'), findsOneWidget);
    });

    testWidgets('access that cannot be checked is an error with a retry', (
      tester,
    ) async {
      final h = await _pump(tester, access: NotificationAccess.unknown);
      expect(find.text('Perlu tindakanmu'), findsOneWidget);
      h.gateway.access = NotificationAccess.granted;
      await tester.tap(find.text('Periksa lagi'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Perlu tindakanmu'), findsNothing);
    });
  });

  group('toggles and persistence', () {
    testWidgets(
      'master toggle off: disabled state, persisted, sources and modes locked',
      (tester) async {
        final h = await _pump(
          tester,
          access: NotificationAccess.granted,
          verified: _all,
        );
        await tester.tap(find.text('Catat transaksi otomatis'));
        await tester.pump();
        await tester.pump();
        expect(find.text('Dimatikan'), findsOneWidget);
        expect(h.stored.enabled, isFalse);
        expect(_switchAt(tester, 1).onChanged, isNull);
        await tester.tap(find.text('Tinjau manual'));
        await tester.pump();
        expect(h.settings.settings.mode, CaptureMode.hybrid);
        expect(find.text('Catat transaksi manual'), findsOneWidget);
      },
    );

    testWidgets('"Aktifkan" turns it back on', (tester) async {
      final h = await _pump(
        tester,
        access: NotificationAccess.granted,
        verified: _all,
        stored: AutoCaptureSettings.defaults()
            .copyWith(enabled: false, apps: {'test.bank'})
            .encode(),
      );
      expect(find.text('Dimatikan'), findsOneWidget);
      await tester.tap(find.text('Aktifkan'));
      await _agree(tester);
      expect(find.text('Siap mencatat'), findsOneWidget);
      expect(h.stored.enabled, isTrue);
    });

    testWidgets('turning it on asks first; declining keeps it off', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        access: NotificationAccess.granted,
        verified: _all,
        stored: AutoCaptureSettings.defaults()
            .copyWith(enabled: false, apps: {'test.bank'})
            .encode(),
      );
      await tester.tap(find.text('Catat transaksi otomatis'));
      await _openSheet(tester);
      expect(find.text(capturePurposeText), findsWidgets);
      await tester.tap(find.text('Tidak sekarang'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(h.stored.enabled, isFalse);
      expect(find.text('Dimatikan'), findsOneWidget);
    });

    testWidgets('turning it off needs no confirmation', (tester) async {
      final h = await _pump(
        tester,
        access: NotificationAccess.granted,
        verified: _all,
      );
      await tester.tap(find.text('Catat transaksi otomatis'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Setuju dan aktifkan'), findsNothing);
      expect(h.stored.enabled, isFalse);
    });

    testWidgets(
      'turning the master on does not open Android settings by itself',
      (tester) async {
        final h = await _pump(
          tester,
          stored: AutoCaptureSettings.defaults()
              .copyWith(enabled: false)
              .encode(),
        );
        await tester.tap(find.text('Catat transaksi otomatis'));
        await _agree(tester);
        expect(h.stored.enabled, isTrue);
        expect(h.gateway.openCalls, 0);
        expect(find.text('Sebelum membuka Pengaturan Android'), findsNothing);
      },
    );

    testWidgets('source toggles add and remove categories and persist', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        access: NotificationAccess.granted,
        verified: _all,
      );
      await tester.tap(find.text('E-wallet'));
      await tester.pump();
      await tester.pump();
      expect(h.stored.sources, {
        CaptureSourceCategory.bank,
        CaptureSourceCategory.commerce,
      });
      expect(_switchAt(tester, 2).value, isFalse);
      await tester.tap(find.text('E-wallet'));
      await tester.pump();
      await tester.pump();
      expect(h.stored.sources, _all);
    });

    testWidgets('removing every source shows an error asking for one', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        access: NotificationAccess.granted,
        verified: _all,
      );
      for (final t in ['Bank', 'E-wallet', 'Belanja online']) {
        await tester.tap(find.text(t));
        await tester.pump();
        await tester.pump();
      }
      expect(h.stored.sources, isEmpty);
      expect(
        find.text('Pilih minimal satu sumber agar ada yang bisa dicatat.'),
        findsOneWidget,
      );
    });

    testWidgets('every capture mode can be selected and persists', (
      tester,
    ) async {
      final h = await _pump(tester);
      for (final entry in {
        'Otomatis': CaptureMode.automatic,
        'Tinjau manual': CaptureMode.manualReview,
        'Hybrid (disarankan)': CaptureMode.hybrid,
      }.entries) {
        await tester.tap(find.text(entry.key));
        await tester.pump();
        await tester.pump();
        expect(h.settings.settings.mode, entry.value);
        expect(h.stored.mode, entry.value);
      }
    });

    testWidgets('settings survive a screen rebuild from storage', (
      tester,
    ) async {
      final first = await _pump(tester);
      await tester.tap(find.text('Otomatis'));
      await tester.pump();
      await tester.pump();
      final saved = first.storage.value;
      await tester.pumpWidget(const SizedBox());
      final second = await _pump(tester, stored: saved);
      expect(second.settings.settings.mode, CaptureMode.automatic);
      expect(find.byIcon(Icons.radio_button_checked_rounded), findsOneWidget);
    });

    testWidgets('a failed save keeps the old value and tells the user', (
      tester,
    ) async {
      final h = await _pump(tester);
      h.storage.failWrites = true;
      await tester.tap(find.text('Catat transaksi otomatis'));
      await tester.pump();
      await tester.pump();
      expect(_switchAt(tester, 0).value, isTrue);
      expect(
        find.text(
          'Perubahan terakhir tidak tersimpan. Pengaturan sebelumnya masih berlaku.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('unreadable stored settings are explained and can be reset', (
      tester,
    ) async {
      final h = await _pump(
        tester,
        access: NotificationAccess.granted,
        verified: _all,
        stored: 'garbage',
      );
      expect(find.text('Perlu tindakanmu'), findsOneWidget);
      await tester.tap(find.text('Atur ulang pengaturan'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Atur ulang pengaturan'), findsNothing);
      expect(h.stored, AutoCaptureSettings.defaults());
      // The defaults pick no app, so the user is asked to choose again.
      expect(
        find.textContaining('Belum ada aplikasi yang kamu izinkan'),
        findsOneWidget,
      );
    });
  });

  group('permission flow', () {
    testWidgets('explains first; nothing opens until the user agrees', (
      tester,
    ) async {
      final h = await _pump(tester, verified: _all);
      await tester.tap(find.text('Beri akses notifikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(find.text('Sebelum membuka Pengaturan Android'), findsOneWidget);
      expect(find.textContaining('tidak diunggah'), findsWidgets);
      expect(h.gateway.openCalls, 0);
      await tester.tap(find.text('Buka Pengaturan Android'));
      await tester.pumpAndSettle();
      expect(h.gateway.openCalls, 1);
    });

    testWidgets(
      'the user picks the apps before access is asked; nothing is pre-picked',
      (tester) async {
        final h = await _pump(
          tester,
          verified: _all,
          stored: AutoCaptureSettings.defaults().encode(),
        );
        await tester.tap(find.text('Beri akses notifikasi'));
        await tester.pumpAndSettle();
        expect(find.text('Notifikasi mana yang boleh dibaca?'), findsOneWidget);
        final lanjut = find.widgetWithText(PrimaryButton, 'Lanjut');
        expect(tester.widget<PrimaryButton>(lanjut).onPressed, isNull);

        await tester.tap(find.text('Contoh wallet').last);
        await tester.pumpAndSettle();
        expect(tester.widget<PrimaryButton>(lanjut).onPressed, isNotNull);
        await tester.tap(lanjut);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('yang dibaca: Contoh wallet.'),
          findsOneWidget,
        );
        expect(h.gateway.openCalls, 0);
        expect(h.stored.apps, isEmpty); // saved only on agreement

        await tester.tap(find.text('Buka Pengaturan Android'));
        await tester.pumpAndSettle();
        expect(h.stored.apps, {'test.wallet'});
        expect(h.gateway.openCalls, 1);
      },
    );

    testWidgets(
      'access granted but no app picked: "Pilih aplikasi" saves the pick without opening Android settings',
      (tester) async {
        final h = await _pump(
          tester,
          access: NotificationAccess.granted,
          verified: _all,
          stored: AutoCaptureSettings.defaults().encode(),
        );
        expect(find.text('Perlu tindakanmu'), findsOneWidget);
        await tester.tap(find.text('Pilih aplikasi'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Contoh wallet').last);
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(PrimaryButton, 'Simpan'));
        await tester.pumpAndSettle();
        expect(h.stored.apps, {'test.wallet'});
        expect(h.gateway.openCalls, 0);
        expect(find.text('Perlu tindakanmu'), findsNothing);
      },
    );

    testWidgets('picking an app switches its category back on', (tester) async {
      final h = await _pump(
        tester,
        verified: _all,
        stored: AutoCaptureSettings.defaults()
            .copyWith(sources: {CaptureSourceCategory.bank})
            .encode(),
      );
      await tester.tap(find.text('Beri akses notifikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contoh wallet').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Buka Pengaturan Android'));
      await tester.pumpAndSettle();
      expect(h.stored.sources, {
        CaptureSourceCategory.bank,
        CaptureSourceCategory.wallet,
      });
    });

    testWidgets('with no supported app, access is not requested at all', (
      tester,
    ) async {
      final h = await _pump(tester);
      await tester.tap(find.text('Beri akses notifikasi'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('akses notifikasi belum diperlukan'),
        findsOneWidget,
      );
      expect(find.text('Lanjut'), findsNothing);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();
      expect(h.gateway.openCalls, 0);
    });

    testWidgets(
      'access granted but no app picked asks for one; picking makes it ready',
      (tester) async {
        final h = await _pump(
          tester,
          access: NotificationAccess.granted,
          verified: _all,
          stored: AutoCaptureSettings.defaults().encode(),
        );
        expect(
          find.textContaining('Belum ada aplikasi yang kamu izinkan'),
          findsOneWidget,
        );
        await tester.tap(find.text('Contoh bank'));
        await tester.pump();
        await tester.pump();
        expect(h.stored.apps, {'test.bank'});
        expect(find.text('Siap mencatat'), findsOneWidget);
      },
    );

    testWidgets('"Nanti saja" does not open settings and shows no warning', (
      tester,
    ) async {
      final h = await _pump(tester, verified: _all);
      await tester.tap(find.text('Beri akses notifikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nanti saja'));
      await tester.pumpAndSettle();
      expect(h.gateway.openCalls, 0);
      expect(find.text('Sebelum membuka Pengaturan Android'), findsNothing);
      expect(find.textContaining('belum diaktifkan'), findsNothing);
      expect(find.text('Catat transaksi manual'), findsOneWidget);
    });

    testWidgets(
      'returning from Android settings without access: gentle notice, no new dialog, still usable',
      (tester) async {
        final h = await _pump(tester, verified: _all);
        await _grantViaSheet(tester);
        await _leaveAndReturn(tester);
        expect(
          find.textContaining('Akses notifikasi belum diaktifkan'),
          findsOneWidget,
        );
        expect(find.text('Sebelum membuka Pengaturan Android'), findsNothing);
        expect(h.gateway.openCalls, 1);
        expect(find.text('Perlu akses notifikasi'), findsOneWidget);
        await tester.tap(find.text('Catat transaksi manual'));
        expect(h.manualEntryTaps, 1);
      },
    );

    testWidgets(
      'returning from Android settings with access updates the status',
      (tester) async {
        final h = await _pump(tester, verified: _all);
        await _grantViaSheet(tester);
        h.gateway.access = NotificationAccess.granted;
        await _leaveAndReturn(tester);
        expect(find.text('Siap mencatat'), findsOneWidget);
        expect(find.textContaining('belum diaktifkan'), findsNothing);
      },
    );

    testWidgets(
      'revocation while the screen is open: no crash, status falls back, user is told',
      (tester) async {
        final h = await _pump(
          tester,
          access: NotificationAccess.granted,
          verified: _all,
        );
        expect(find.text('Siap mencatat'), findsOneWidget);
        h.gateway.access = NotificationAccess.notGranted;
        await _leaveAndReturn(tester);
        expect(tester.takeException(), isNull);
        expect(find.text('Siap mencatat'), findsNothing);
        expect(find.text('Perlu akses notifikasi'), findsOneWidget);
        expect(
          find.text('Akses notifikasi dicabut di Pengaturan Android.'),
          findsOneWidget,
        );
        expect(find.text('Catat transaksi manual'), findsOneWidget);
        expect(
          h.settings.settings.enabled,
          isTrue,
        ); // the preference is untouched by revocation
      },
    );

    testWidgets('a settings page that cannot be opened is explained', (
      tester,
    ) async {
      final h = await _pump(tester, verified: _all);
      h.gateway.openResult = false;
      await _grantViaSheet(tester);
      expect(
        find.textContaining('Pengaturan Android tidak dapat dibuka'),
        findsOneWidget,
      );
    });

    testWidgets(
      'permission is re-read on open and on resume only, never polled',
      (tester) async {
        final h = await _pump(tester);
        expect(h.gateway.statusCalls, 1);
        await tester.pump(const Duration(minutes: 5));
        expect(h.gateway.statusCalls, 1);
        await _leaveAndReturn(tester);
        expect(h.gateway.statusCalls, 2);
      },
    );

    testWidgets('the lifecycle observer is removed when the screen closes', (
      tester,
    ) async {
      final h = await _pump(tester);
      await tester.pumpWidget(const SizedBox());
      final before = h.gateway.statusCalls;
      await _leaveAndReturn(tester);
      expect(h.gateway.statusCalls, before);
    });
  });

  group('manual entry fallback', () {
    testWidgets(
      'is offered whenever capture cannot run and never blocks entry',
      (tester) async {
        for (final access in [
          NotificationAccess.notGranted,
          NotificationAccess.unsupported,
          NotificationAccess.unknown,
        ]) {
          final h = await _pump(tester, access: access);
          await tester.tap(find.text('Catat transaksi manual'));
          expect(h.manualEntryTaps, 1, reason: access.name);
          await tester.pumpWidget(const SizedBox());
        }
      },
    );

    testWidgets('is offered when the feature is disabled', (tester) async {
      final h = await _pump(
        tester,
        access: NotificationAccess.granted,
        verified: _all,
        stored: AutoCaptureSettings.defaults()
            .copyWith(enabled: false)
            .encode(),
      );
      await tester.tap(find.text('Catat transaksi manual'));
      expect(h.manualEntryTaps, 1);
    });
  });

  group('privacy and accessibility', () {
    testWidgets(
      'privacy text states local processing and the sensitivity of notification access',
      (tester) async {
        await _pump(tester);
        expect(find.textContaining('diproses di perangkatmu'), findsOneWidget);
        expect(find.textContaining('informasi sensitif'), findsOneWidget);
      },
    );

    testWidgets('states that the feature only exists to record transactions', (
      tester,
    ) async {
      await _pump(tester);
      expect(find.text(capturePurposeText), findsOneWidget);
    });

    testWidgets('the master switch is a labelled toggle for screen readers', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      expect(
        tester.getSemantics(find.byType(Switch).first),
        matchesSemantics(
          label:
              'Catat transaksi otomatis\nMembaca notifikasi transaksi dari aplikasi yang didukung',
          hasToggledState: true,
          isToggled: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets(
      'tap targets and labels meet Flutter accessibility guidelines',
      (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(tester);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      },
    );

    testWidgets('uses the shared design-system components', (tester) async {
      await _pump(tester);
      expect(find.byType(AppSwitch), findsNWidgets(4));
      expect(find.byType(AppTopBar), findsOneWidget);
    });
  });
}
