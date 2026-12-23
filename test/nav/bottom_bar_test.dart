import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/nav/bottom_bar.dart';
import 'package:life_rank/core/nav/nav.dart';
import 'package:life_rank/core/theme/theme.dart';

Widget host({
  String route = Routes.dashboard,
  ValueChanged<String>? onTab,
  VoidCallback? onAdd,
}) => MaterialApp(
  theme: buildAppTheme(false),
  home: Scaffold(
    body: const SizedBox.expand(),
    bottomNavigationBar: AppBottomBar(
      route: route,
      onTab: onTab ?? (_) {},
      onAdd: onAdd ?? () {},
    ),
  ),
);

void main() {
  group('barTabIndexFor', () {
    test(
      'maps each tab route to its slot: Hari ini, Catatan, Jalur, Capaian',
      () {
        expect(barTabs.map((t) => t.label).toList(), [
          'Hari ini',
          'Catatan',
          'Jalur',
          'Capaian',
        ]);
        expect(barTabIndexFor(Routes.dashboard), 0);
        expect(barTabIndexFor(Routes.cashflow), 1);
        expect(barTabIndexFor(Routes.goals), 2);
        expect(barTabIndexFor(Routes.capaian), 3);
      },
    );

    test(
      'Inbox and Rekening are sub-pages of Catatan, so they keep Catatan lit',
      () {
        expect(barTabIndexFor(Routes.inbox), barTabIndexFor(Routes.cashflow));
        expect(
          barTabIndexFor(Routes.accounts),
          barTabIndexFor(Routes.cashflow),
        );
      },
    );

    test('the statistics page belongs to Capaian', () {
      expect(barTabIndexFor(Routes.stats), barTabIndexFor(Routes.capaian));
    });

    test('Profil is opened from the avatar, so it lights no tab', () {
      expect(barTabIndexFor(Routes.profile), isNull);
    });

    test('routes without a tab light nothing', () {
      expect(barTabIndexFor(Routes.login), isNull);
      expect(barTabIndexFor(Routes.addTransaction), isNull);
      expect(barTabIndexFor(Routes.closeDay), isNull);
      expect(barTabIndexFor(Routes.dayClosed), isNull);
      expect(barTabIndexFor('/nope'), isNull);
    });

    test(
      'every tab route is a shell tab, so the bar is actually shown on it',
      () {
        for (final t in barTabs) {
          expect(Routes.tabs, contains(t.route), reason: t.label);
        }
        expect(
          Routes.tabs,
          containsAll([
            Routes.inbox,
            Routes.accounts,
            Routes.stats,
            Routes.profile,
          ]),
        );
      },
    );

    test('the Tutup Hari pages are full screen: no bottom bar', () {
      expect(Routes.tabs, isNot(contains(Routes.closeDay)));
      expect(Routes.tabs, isNot(contains(Routes.dayClosed)));
    });
  });

  group('AppBottomBar', () {
    testWidgets('shows four labelled tabs and the Catat button', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host());
      for (final l in ['Hari ini', 'Catatan', 'Jalur', 'Capaian']) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
      expect(find.text('Profil'), findsNothing);
      expect(find.text('Catat'), findsOneWidget);
      expect(find.bySemanticsLabel('Catat transaksi'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('tapping a tab reports its route; tapping + reports add', (
      tester,
    ) async {
      final tabs = <String>[];
      var adds = 0;
      await tester.pumpWidget(host(onTab: tabs.add, onAdd: () => adds++));
      await tester.tap(find.text('Jalur'));
      await tester.tap(find.text('Capaian'));
      await tester.tap(find.byIcon(barAddIcon));
      expect(tabs, [Routes.goals, Routes.capaian]);
      expect(adds, 1);
    });

    testWidgets('exposes the selected tab to screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(route: Routes.cashflow));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Catatan')),
        containsSemantics(
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Hari ini')),
        containsSemantics(
          isButton: true,
          hasSelectedState: true,
          isSelected: false,
        ),
      );
      handle.dispose();
    });

    testWidgets('on a sub-page the parent tab stays selected', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(route: Routes.inbox));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Catatan')),
        containsSemantics(hasSelectedState: true, isSelected: true),
      );
      handle.dispose();
    });

    testWidgets('on Profil no tab is selected', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host(route: Routes.profile));
      for (final l in ['Hari ini', 'Catatan', 'Jalur', 'Capaian']) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(l)),
          containsSemantics(hasSelectedState: true, isSelected: false),
          reason: l,
        );
      }
      handle.dispose();
    });

    testWidgets('meets tap target and label guidelines', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(host());
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });
}
