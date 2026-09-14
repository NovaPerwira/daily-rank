import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/features/web3/pages/web3_wallet_page.dart';

void main() {
  testWidgets('missing configuration never presents a connected wallet', (
    tester,
  ) async {
    dotenv.testLoad(fileInput: 'REOWN_PROJECT_ID=\nWEB3_APP_URL=');
    await tester.pumpWidget(const MaterialApp(home: Web3WalletPage()));
    await tester.pump();
    expect(
      find.textContaining('Koneksi wallet belum dikonfigurasi'),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
