import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/services/prefs.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/feature/autocapture/ui/capture_consent.dart';
import 'package:life_rank/feature/closeday/calm_mode.dart';
import 'package:life_rank/feature/onboarding/reason_plan.dart';
import 'package:life_rank/feature/onboarding/reason_screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(Widget home) => MaterialApp(theme: buildAppTheme(false), home: home);

Future<void> setUpPrefs() async {
  SharedPreferences.setMockInitialValues({});
  Prefs.useInstance(await SharedPreferences.getInstance());
  AccountScope.setUser('user-1');
}

Future<void> next(WidgetTester t, String label) async {
  await t.tap(find.text(label));
  await t.pumpAndSettle();
}

void main() {
  group('ReasonPlan', () {
    setUp(setUpPrefs);
    tearDown(() => AccountScope.setUser(null));

    test('round-trips through the device store', () async {
      const p = ReasonPlan(
        goals: {ReasonGoal.emergency, ReasonGoal.trip},
        barrier: Barrier.forget,
        hour: 22,
        minute: 0,
        reminder: false,
        importFirst: true,
      );
      await ReasonPlanStore.write(p);
      final r = ReasonPlanStore.read();
      expect(r.goals, p.goals);
      expect(r.barrier, Barrier.forget);
      expect(
        [r.hour, r.minute, r.reminder, r.importFirst],
        [22, 0, false, true],
      );
    });

    test('garbage or out-of-range data falls back to defaults', () async {
      await Prefs.setString(ReasonPlanStore.key, 'not json');
      expect(ReasonPlanStore.read().goals, isEmpty);
      final r = ReasonPlan.fromJson({
        'goals': ['nope', 'home'],
        'barrier': 'nope',
        'hour': 99,
        'minute': -1,
      });
      expect(r.goals, {ReasonGoal.home});
      expect(r.barrier, isNull);
      expect([r.hour, r.minute], [20, 30]);
    });

    test(
      'the 90-day plan uses the XP the app really pays and adds the first goal',
      () {
        final steps = ninetyDayPlan(
          const ReasonPlan(goals: {ReasonGoal.trip, ReasonGoal.emergency}),
        );
        expect(steps.map((s) => s.day), ['H1', 'H7', 'H21', 'H60', 'H90']);
        expect(steps.first.reward, '+10 XP');
        expect(steps[3].title, ReasonGoal.emergency.milestone);
        expect(steps[3].reward, '+250 XP');
        expect(ninetyDayPlan(const ReasonPlan()).length, 4);
      },
    );

    test(
      'applying after sign-in starts calm mode for people afraid of numbers, once',
      () async {
        await ReasonPlanStore.write(
          const ReasonPlan(barrier: Barrier.afraid, importFirst: true),
        );
        expect(await applyReasonPlanAfterSignIn(), isTrue);
        expect(CalmMode.on, isTrue);
        expect(await applyReasonPlanAfterSignIn(), isFalse);
      },
    );

    test(
      'other barriers leave calm mode alone and nothing happens without a plan',
      () async {
        expect(await applyReasonPlanAfterSignIn(), isFalse);
        await ReasonPlanStore.write(const ReasonPlan(barrier: Barrier.forget));
        expect(await applyReasonPlanAfterSignIn(), isFalse);
        expect(CalmMode.on, isFalse);
      },
    );
  });

  group('ReasonFlowScreen', () {
    setUp(setUpPrefs);
    tearDown(() => AccountScope.setUser(null));

    testWidgets(
      'walks all steps, keeps the choices and applies the reminder at the end',
      (tester) async {
        ReasonPlan? saved;
        (int, int)? reminder;
        var finished = false;
        await tester.pumpWidget(
          app(
            ReasonFlowScreen(
              initialPlan: const ReasonPlan(),
              save: (p) async => saved = p,
              enableReminder: (h, m) async {
                reminder = (h, m);
                return true;
              },
              applyAutoCapture: (_) async {},
            onFinished: () => finished = true,
            ),
          ),
        );
        expect(find.byKey(const ValueKey('reason-counter')), findsNothing);

        await next(tester, 'Mulai, gratis');
        expect(find.text('1/6'), findsOneWidget);
        // Lanjut stays disabled until a goal is picked.
        await tester.tap(find.text('Lanjut'), warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.text('Apa yang ingin kamu capai?'), findsOneWidget);
        await tester.tap(find.text('Dana darurat'));
        await tester.pumpAndSettle();
        await next(tester, 'Lanjut');

        expect(find.text('2/6'), findsOneWidget);
        await tester.tap(find.text('Takut lihat angkanya'));
        await tester.pumpAndSettle();
        await next(tester, 'Lanjut');

        expect(find.text('3/6'), findsOneWidget);
        expect(find.text('Pelan-pelan, tanpa menghakimi'), findsOneWidget);
        expect(find.textContaining('Mode tenang akan aktif'), findsOneWidget);
        await next(tester, 'Mulai');

        expect(find.text('4/6'), findsOneWidget);
        expect(find.text('Perkiraan'), findsOneWidget);
        expect(find.text('Dana darurat 1 bulan'), findsOneWidget);
        await next(tester, 'Ini rencanaku');

        expect(find.text('5/6'), findsOneWidget);
        expect(find.text('Contoh'), findsOneWidget);
        await next(tester, 'Lewati, mulai dari nol');

        expect(find.text('6/6'), findsOneWidget);
        await tester.tap(find.text('22:00'));
        await tester.pumpAndSettle();
        await next(tester, 'Mulai hari pertama');

        expect(finished, isTrue);
        expect(reminder, (22, 0));
        expect(saved?.goals, {ReasonGoal.emergency});
        expect(saved?.barrier, Barrier.afraid);
        expect(saved?.importFirst, isFalse);
      },
    );

    testWidgets('the reminder is not requested when the switch is off', (
      tester,
    ) async {
      var asked = false;
      var finished = false;
      await tester.pumpWidget(
        app(
          ReasonFlowScreen(
            initialStep: 6,
            initialPlan: const ReasonPlan(),
            save: (_) async {},
            enableReminder: (a, b) async {
              asked = true;
              return true;
            },
            applyAutoCapture: (_) async {},
            onFinished: () => finished = true,
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('reason-reminder')));
      await tester.pumpAndSettle();
      await next(tester, 'Mulai hari pertama');
      expect(asked, isFalse);
      expect(finished, isTrue);
    });

    testWidgets('a refused permission or a failed save never blocks the flow', (
      tester,
    ) async {
      var finished = false;
      await tester.pumpWidget(
        app(
          ReasonFlowScreen(
            initialStep: 6,
            initialPlan: const ReasonPlan(),
            save: (_) async => throw StateError('disk full'),
            enableReminder: (a, b) async => false,
            applyAutoCapture: (_) async {},
            onFinished: () => finished = true,
          ),
        ),
      );
      await next(tester, 'Mulai hari pertama');
      expect(finished, isTrue);
    });

    testWidgets(
      'asking for an import on the sample step is saved with the plan',
      (tester) async {
        ReasonPlan? saved;
        await tester.pumpWidget(
          app(
            ReasonFlowScreen(
              initialStep: 5,
              initialPlan: const ReasonPlan(),
              save: (p) async => saved = p,
              enableReminder: (a, b) async => true,
              applyAutoCapture: (_) async {},
            onFinished: () {},
            ),
          ),
        );
        await next(tester, 'Impor mutasi 1 bulan saya');
        await next(tester, 'Mulai hari pertama');
        expect(saved?.importFirst, isTrue);
      },
    );

    group('auto-capture before sign-in', () {
      Future<List<bool>> pumpCommitment(
        WidgetTester tester, {
        void Function(ReasonPlan)? onSave,
      }) async {
        tester.view.physicalSize = const Size(800, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final applied = <bool>[];
        await tester.pumpWidget(
          app(
            ReasonFlowScreen(
              initialStep: 6,
              initialPlan: const ReasonPlan(),
              save: (p) async => onSave?.call(p),
              enableReminder: (a, b) async => true,
              applyAutoCapture: (on) async => applied.add(on),
              onFinished: () {},
            ),
          ),
        );
        return applied;
      }

      Switch captureSwitch(WidgetTester tester) => tester.widget<Switch>(
        find.descendant(
          of: find.byKey(const ValueKey('reason-autocapture')),
          matching: find.byType(Switch),
        ),
      );

      testWidgets(
        'is offered with its purpose, off by default, and applied as off',
        (tester) async {
          final applied = await pumpCommitment(tester);
          expect(find.text('Catat otomatis dari notifikasi'), findsOneWidget);
          expect(find.text(capturePurposeText), findsOneWidget);
          expect(captureSwitch(tester).value, isFalse);
          await next(tester, 'Mulai hari pertama');
          expect(applied, [false]);
        },
      );

      testWidgets('switching on asks first; declining keeps it off', (
        tester,
      ) async {
        final applied = await pumpCommitment(tester);
        await tester.tap(find.byKey(const ValueKey('reason-autocapture')));
        await tester.pumpAndSettle();
        expect(find.text('Setuju dan aktifkan'), findsOneWidget);
        await next(tester, 'Tidak sekarang');
        expect(captureSwitch(tester).value, isFalse);
        await next(tester, 'Mulai hari pertama');
        expect(applied, [false]);
      });

      testWidgets(
        'agreeing turns it on, saves it with the plan and applies it',
        (tester) async {
          ReasonPlan? saved;
          final applied = await pumpCommitment(
            tester,
            onSave: (p) => saved = p,
          );
          await tester.tap(find.byKey(const ValueKey('reason-autocapture')));
          await tester.pumpAndSettle();
          await next(tester, 'Setuju dan aktifkan');
          expect(captureSwitch(tester).value, isTrue);
          await next(tester, 'Mulai hari pertama');
          expect(saved?.autoCapture, isTrue);
          expect(applied, [true]);
        },
      );

      test('an old stored plan without the field reads as off', () {
        expect(ReasonPlan.fromJson({'hour': 20}).autoCapture, isFalse);
        expect(
          ReasonPlan.fromJson(
            const ReasonPlan(autoCapture: true).toJson(),
          ).autoCapture,
          isTrue,
        );
      });
    });
  });

  testWidgets('Cara kerjanya states the honest rules', (tester) async {
    await tester.pumpWidget(app(const HowItWorksScreen()));
    expect(find.text('Satu lingkaran kecil, tiap hari'), findsOneWidget);
    expect(find.byKey(const ValueKey('how-rules')), findsOneWidget);
    expect(
      find.textContaining('tidak pernah datang dari besar uang'),
      findsOneWidget,
    );
  });
}
