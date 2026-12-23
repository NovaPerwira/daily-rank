import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:life_rank/core/services/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:life_rank/core/nav/bottom_bar.dart';
import 'package:life_rank/core/nav/nav.dart';
import 'package:life_rank/core/theme/app_colors.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/feature/closeday/close_day_card.dart';
import 'package:life_rank/feature/closeday/close_day_controller.dart';
import 'package:life_rank/feature/closeday/close_day_logic.dart';
import 'package:life_rank/feature/closeday/close_day_screen.dart';
import 'package:life_rank/feature/closeday/day_closed_screen.dart';
import 'package:life_rank/feature/dashboard/home_header.dart';
import 'package:life_rank/feature/importer/classifier.dart';
import 'package:life_rank/feature/importer/import_engine.dart';
import 'package:life_rank/feature/capaian/capaian_screen.dart';
import 'package:life_rank/feature/onboarding/onboarding_screens.dart';
import 'package:life_rank/feature/auth/ui/auth_screens.dart';
import 'package:life_rank/feature/journey/journey_setup.dart';
import 'package:life_rank/feature/dashboard/home_sections.dart';
import 'package:life_rank/feature/journey/freedom_map.dart';
import 'package:life_rank/feature/journey/journey.dart';
import 'package:life_rank/feature/journey/journey_data.dart';

/// Visual QA: renders the new screens to PNG with the real Poppins font so they can be compared with the design.
/// Run:  RENDER=1 flutter test test/visual_qa/render_screens_test.dart   (images go to build/visual_qa/)
/// Skipped in a normal `flutter test`.
final bool _on = Platform.environment['RENDER'] == '1';

Future<void> _loadFonts() async {
  final loader = FontLoader('Poppins');
  for (final f in ['regular', 'medium', 'semibold', 'bold']) {
    loader.addFont(rootBundle.load('assets/fonts/poppins_$f.ttf'));
  }
  await loader.load();
  // Icon fonts: without them every icon renders as a square.
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final material = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (material.existsSync()) {
      final l = FontLoader('MaterialIcons')
        ..addFont(
          Future.value(ByteData.sublistView(material.readAsBytesSync())),
        );
      await l.load();
    }
  }
  final cupertino = FontLoader('packages/cupertino_icons/CupertinoIcons')
    ..addFont(
      rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
    );
  await cupertino.load();
}

ImportedTx row(
  String id,
  String merchant,
  double amount, {
  TxKind kind = TxKind.expense,
  String category = 'Makanan',
  String account = 'GoPay',
}) => ImportedTx(
  id: id,
  line: 1,
  raw: 'raw',
  date: DateTime(2026, 11, 26),
  time: null,
  description: merchant,
  merchant: merchant,
  amount: amount,
  direction: kind == TxKind.income ? 1 : -1,
  kind: kind,
  category: category,
  account: account,
  currency: 'IDR',
  reference: null,
  sourceFile: 'mutasi.csv',
  batchId: 'b',
  confidence: .9,
  needsReview: false,
  reasons: const [],
);

CloseDayController controller(
  List<ImportedTx> rows, {
  int recorded = 0,
  bool closed = false,
}) {
  final waiting = List.of(rows);
  final closedDays = <DateTime>{
    DateTime(2026, 11, 23),
    DateTime(2026, 11, 24),
    DateTime(2026, 11, 25),
    if (closed) DateTime(2026, 11, 26),
  };
  return CloseDayController(
    CloseDayPorts(
      today: () => DateTime(2026, 11, 26),
      pending: () => List.of(waiting),
      refresh: () async {},
      commit: (r) async {
        final ids = r.map((t) => t.id).toSet();
        waiting.removeWhere((t) => ids.contains(t.id));
        return r.length;
      },
      closedDays: () => closedDays,
      markClosed: (d, k) {},
      claimXp: (_) async => 10,
      streakDays: () async => 5,
      recordedToday: () async => recorded,
    ),
  );
}

final _key = GlobalKey();

Widget frame(Widget child, {required bool dark}) {
  // flutter_test draws shadows hard-edged by default; the app has soft ones. Restored in shoot().
  debugDisableShadows = false;
  AppColors.palette = dark ? Palette.dark : Palette.light;
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(dark),
    home: RepaintBoundary(
      key: _key,
      child: ClipRect(child: child),
    ),
  );
}

Future<void> shoot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  await tester.runAsync(() async {
    final b = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final img = await b.toImage(pixelRatio: 2);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    final f = File('build/visual_qa/$name.png');
    await f.parent.create(recursive: true);
    await f.writeAsBytes(data!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Prefs.init();
    await initializeDateFormatting('id_ID');
    await _loadFonts();
  });

  for (final dark in [false, true]) {
    final t = dark ? 'gelap' : 'terang';

    testWidgets('close day screen $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final c = controller([
        row('a', 'Kopi Kenangan', 28000),
        row('b', 'Gojek', 17500, category: 'Transportasi'),
        row('c', 'Alfamart', 64200, category: 'Belanja'),
        row(
          'd',
          'Gaji November',
          6000000,
          kind: TxKind.income,
          category: 'Gaji',
          account: 'BCA',
        ),
      ]);
      await c.load();
      await c.confirm(c.items[1]);
      await c.confirm(c.items.first);
      await tester.pumpWidget(frame(CloseDayScreen(controller: c), dark: dark));
      await shoot(tester, 'tutup_hari_$t');
    }, skip: !_on);

    testWidgets('day closed $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final r = CloseResult(
        day: DateTime(2026, 11, 26),
        kind: CloseKind.confirmed,
        xpPaid: 10,
        streakDays: 5,
        totalClosed: 42,
        confirmedCount: 4,
        week: weekProgress({
          DateTime(2026, 11, 23),
          DateTime(2026, 11, 24),
          DateTime(2026, 11, 25),
          DateTime(2026, 11, 26),
        }, DateTime(2026, 11, 26)),
      );
      await tester.pumpWidget(
        frame(
          DayClosedScreen(result: r, totalXp: () => 1450),
          dark: dark,
        ),
      );
      await shoot(tester, 'hari_tertutup_$t');
    }, skip: !_on);

    testWidgets('home top + bar $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final week = weekProgress({
        DateTime(2026, 11, 23),
        DateTime(2026, 11, 24),
        DateTime(2026, 11, 25),
      }, DateTime(2026, 11, 26));
      await tester.pumpWidget(
        frame(
          Scaffold(
            backgroundColor: AppColors.background,
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 56, 16, 24),
              children: [
                HomeHeader(
                  name: 'Rahmat',
                  rankLabel: 'Pencatat III',
                  rankProgress: .62,
                  avatar: Container(
                    color: AppColors.primary,
                    alignment: Alignment.center,
                    child: const Text(
                      'R',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  streakDays: 5,
                  hidden: false,
                  onToggleHidden: () {},
                  onProfile: () {},
                ),
                const SizedBox(height: 16),
                CloseDayCardView(
                  waiting: 4,
                  closed: false,
                  week: week,
                  onClose: () {},
                  rankLabel: 'Pencatat III',
                  rankProgress: .62,
                  rankHint: '150 XP lagi',
                ),
                const SizedBox(height: 12),
                BalanceCard(
                  amount: Text(
                    'Rp 13.220.000',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: AppBottomBar(
              route: Routes.dashboard,
              onTab: (_) {},
              onAdd: () {},
            ),
          ),
          dark: dark,
        ),
      );
      await shoot(tester, 'beranda_atas_$t');
    }, skip: !_on);

    testWidgets('home sections $t', (tester) async {
      tester.view.physicalSize = const Size(780, 2400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final week = weekProgress({
        DateTime(2026, 11, 23),
        DateTime(2026, 11, 24),
        DateTime(2026, 11, 25),
      }, DateTime(2026, 11, 26));
      final d = JourneyData(const [], JourneyState(), 0, false);
      await tester.pumpWidget(
        frame(
          Scaffold(
            backgroundColor: AppColors.background,
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 56, 16, 24),
              children: [
                MissionsCard(d),
                const SizedBox(height: 12),
                WeeklyChestCard(week: week),
                const SizedBox(height: 12),
                LeagueCard(rank: 7, players: 30, xp: 540),
                const SizedBox(height: 12),
                WeekCard(week: week),
                const SizedBox(height: 12),
                PathCard(d),
              ],
            ),
          ),
          dark: dark,
        ),
      );
      await shoot(tester, 'beranda_bawah_$t');
    }, skip: !_on);

    testWidgets('jalur map $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1400);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final phases = [
        for (var i = 0; i < 6; i++)
          Phase(i + 1, 'T$i', 'sub', i <= 2, i < 2),
      ];
      await tester.pumpWidget(
        frame(
          Scaffold(
            backgroundColor: AppColors.background,
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 56, 16, 24),
              children: [FreedomMap(phases)],
            ),
          ),
          dark: dark,
        ),
      );
      await shoot(tester, 'jalur_peta_$t');
    }, skip: !_on);

    testWidgets('capaian $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(frame(const CapaianScreen(), dark: dark));
      await shoot(tester, 'capaian_$t');
    }, skip: !_on);

    testWidgets('welcome $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(frame(const WelcomeScreen(), dark: dark));
      await shoot(tester, 'welcome1_$t');
      await tester.drag(find.byType(PageView), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(PageView), const Offset(-600, 0));
      await shoot(tester, 'welcome3_$t');
    }, skip: !_on);

    testWidgets('login $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(frame(const LoginScreen(), dark: dark));
      await shoot(tester, 'login_$t');
    }, skip: !_on);

    testWidgets('journey setup $t', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(frame(const JourneySetupScreen(), dark: dark));
      await shoot(tester, 'setup1_$t');
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      await shoot(tester, 'setup2_$t');
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      await shoot(tester, 'setup4_$t');
    }, skip: !_on);
  }
}
