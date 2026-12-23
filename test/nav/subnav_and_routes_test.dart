import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:life_rank/core/nav/app_router.dart';
import 'package:life_rank/core/nav/nav.dart';
import 'package:life_rank/core/services/prefs.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/core/ui/subnav.dart';
import 'package:life_rank/feature/capaian/capaian_screen.dart';
import 'package:life_rank/feature/closeday/close_day_logic.dart';
import 'package:life_rank/feature/closeday/close_kind_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Iterable<String> paths(List<RouteBase> routes) sync* {
  for (final r in routes) {
    if (r is GoRoute) yield r.path;
    yield* paths(r.routes);
  }
}

void main() {
  group('route table', () {
    test(
      'every new page is registered, and every Capaian tile leads to a real route',
      () {
        final registered = paths(buildRouter().configuration.routes).toSet();
        for (final r in [
          Routes.capaian,
          Routes.closeDay,
          Routes.dayClosed,
          Routes.inbox,
          Routes.accounts,
          Routes.cashflow,
          Routes.goals,
          Routes.dashboard,
          Routes.profile,
        ]) {
          expect(registered, contains(r), reason: r);
        }
        for (final l in capaianLinks) {
          expect(
            registered,
            contains(l.route),
            reason: 'tile "${l.title}" would be a dead end',
          );
        }
      },
    );

    test('Capaian tiles are unique and described', () {
      expect(
        capaianLinks.map((l) => l.route).toSet().length,
        capaianLinks.length,
      );
      for (final l in capaianLinks) {
        expect(l.title.trim(), isNotEmpty);
        expect(l.subtitle.trim(), isNotEmpty);
      }
    });
  });

  group('Catatan sub-navigation', () {
    Future<GoRouter> pump(WidgetTester tester, String start) async {
      Widget page(String route, String label) => Scaffold(
        body: Column(
          children: [
            CatatanSubnav(current: route, waiting: 3),
            Text('PAGE $label'),
          ],
        ),
      );
      final router = GoRouter(
        initialLocation: start,
        routes: [
          GoRoute(
            path: Routes.cashflow,
            builder: (_, _) => page(Routes.cashflow, 'transaksi'),
          ),
          GoRoute(
            path: Routes.inbox,
            builder: (_, _) => page(Routes.inbox, 'inbox'),
          ),
          GoRoute(
            path: Routes.accounts,
            builder: (_, _) => page(Routes.accounts, 'rekening'),
          ),
        ],
      );
      AppNav.router = router;
      await tester.pumpWidget(
        MaterialApp.router(theme: buildAppTheme(false), routerConfig: router),
      );
      await tester.pumpAndSettle();
      return router;
    }

    testWidgets(
      'shows the three pages and the waiting count on "Perlu ditinjau"',
      (tester) async {
        await pump(tester, Routes.cashflow);
        expect(find.text('Transaksi'), findsOneWidget);
        expect(find.text('Perlu ditinjau · 3'), findsOneWidget);
        expect(find.text('Rekening'), findsOneWidget);
        expect(find.text('PAGE transaksi'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping a sibling switches page; tapping the current one does nothing',
      (tester) async {
        await pump(tester, Routes.cashflow);
        await tester.tap(find.text('Perlu ditinjau · 3'));
        await tester.pumpAndSettle();
        expect(find.text('PAGE inbox'), findsOneWidget);
        await tester.tap(find.text('Rekening'));
        await tester.pumpAndSettle();
        expect(find.text('PAGE rekening'), findsOneWidget);
        await tester.tap(find.text('Rekening'));
        await tester.pumpAndSettle();
        expect(find.text('PAGE rekening'), findsOneWidget);
        await tester.tap(find.text('Transaksi'));
        await tester.pumpAndSettle();
        expect(find.text('PAGE transaksi'), findsOneWidget);
      },
    );

    testWidgets('no count is shown when nothing is waiting', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(false),
          home: const Scaffold(body: CatatanSubnav(current: Routes.cashflow)),
        ),
      );
      expect(find.text('Perlu ditinjau'), findsOneWidget);
    });
  });

  group('CloseKindStore', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      Prefs.useInstance(await SharedPreferences.getInstance());
      AccountScope.setUser('user-1');
    });
    tearDown(() => AccountScope.setUser(null));

    test('remembers how each day was closed, per day', () {
      CloseKindStore.set(DateTime(2026, 11, 26), CloseKind.confirmed);
      CloseKindStore.set(DateTime(2026, 11, 27), CloseKind.empty);
      expect(CloseKindStore.get(DateTime(2026, 11, 26)), CloseKind.confirmed);
      expect(CloseKindStore.get(DateTime(2026, 11, 27, 22)), CloseKind.empty);
      expect(CloseKindStore.get(DateTime(2026, 11, 28)), isNull);
      expect(
        CloseKindStore.emptyCount([
          DateTime(2026, 11, 26),
          DateTime(2026, 11, 27),
        ]),
        1,
      );
    });

    test('is kept per account', () {
      CloseKindStore.set(DateTime(2026, 11, 26), CloseKind.confirmed);
      AccountScope.setUser('user-2');
      expect(CloseKindStore.get(DateTime(2026, 11, 26)), isNull);
    });

    test('a corrupted value is ignored instead of crashing', () async {
      await Prefs.setString('close_kinds_v1:user-1', 'not json');
      expect(CloseKindStore.get(DateTime(2026, 11, 26)), isNull);
      CloseKindStore.set(DateTime(2026, 11, 26), CloseKind.empty);
      expect(CloseKindStore.get(DateTime(2026, 11, 26)), CloseKind.empty);
    });
  });
}
