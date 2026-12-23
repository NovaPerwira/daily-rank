import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/assistant/assistant_screen.dart';

void main() {
  testWidgets('sends question once and displays reply', (tester) async {
    final pending = Completer<String>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: AssistantScreen(
          reply: (_) {
            calls++;
            return pending.future;
          },
        ),
      ),
    );
    await tester.tap(find.text('Bantu buat rencana menabung'));
    await tester.pump();
    expect(calls, 1);
    expect(find.text('Sedang menyiapkan saran...'), findsOneWidget);
    pending.complete('Mulai dengan target mingguan.');
    await tester.pumpAndSettle();
    expect(find.text('Mulai dengan target mingguan.'), findsOneWidget);
  });
  testWidgets('failure restores input for retry', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AssistantScreen(reply: (_) async => throw StateError('offline')),
      ),
    );
    await tester.tap(find.text('Bantu buat rencana menabung'));
    await tester.pumpAndSettle();
    expect(find.textContaining('AI belum bisa menjawab'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Bantu buat rencana menabung',
    );
  });
}
