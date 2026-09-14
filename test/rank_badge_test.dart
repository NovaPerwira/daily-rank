import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/shared/widgets/rank_badge_widget.dart';
import 'package:life_rank/shared/widgets/wealth_badge_widget.dart';

void main() {
  Widget host(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('rank details show remaining XP and can be dismissed', (
    tester,
  ) async {
    await tester.pumpWidget(host(const RankBadgeWidget(xp: 750)));
    await tester.tap(find.byType(InkResponse).first);
    await tester.pumpAndSettle();
    expect(find.text('250 XP to Elite'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      0.75,
    );
    await tester.tap(find.text('Continue leveling up'));
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('maximum wealth rank has a completed progress bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const WealthBadgeWidget(financialXp: 1000000)),
    );
    await tester.tap(find.byType(InkResponse).first);
    await tester.pumpAndSettle();
    expect(find.text('Highest wealth rank reached!'), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1,
    );
  });

  testWidgets('animated badges settle when reduced motion is enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              RankBadgeWidget(xp: 0, animated: true),
              WealthBadgeWidget(financialXp: 0, animated: true),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
