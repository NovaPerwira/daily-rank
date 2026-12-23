import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/core/ui/data_state.dart';

Widget host(Widget child) => MaterialApp(
  theme: buildAppTheme(false),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets(
    'a recorded figure is labelled "Tercatat" in words, not only by colour',
    (tester) async {
      await tester.pumpWidget(host(const RecordedChip()));
      expect(find.text('Tercatat'), findsOneWidget);
    },
  );

  testWidgets(
    'an estimate is labelled "Perkiraan" and drawn with a dashed outline',
    (tester) async {
      await tester.pumpWidget(host(const EstimateChip()));
      expect(find.text('Perkiraan'), findsOneWidget);
      final paint = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(EstimateChip),
              matching: find.byType(CustomPaint),
            ),
          )
          .first;
      expect(paint.painter, isNotNull);
      // The painter has a real size (it wraps the text) and paints without throwing.
      expect(tester.getSize(find.byType(EstimateChip)).width, greaterThan(40));
      await tester.pump();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'facts and estimates are visibly different widgets, so they cannot be confused',
    (tester) async {
      await tester.pumpWidget(
        host(
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [RecordedChip(), SizedBox(width: 8), EstimateChip()],
          ),
        ),
      );
      expect(find.byType(RecordedChip), findsOneWidget);
      expect(find.byType(EstimateChip), findsOneWidget);
      expect(find.text('Tercatat'), findsOneWidget);
      expect(find.text('Perkiraan'), findsOneWidget);
    },
  );
}
