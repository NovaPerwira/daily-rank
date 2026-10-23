import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app.dart';
import 'core/services/currency_service.dart';
import 'core/services/prefs.dart';
import 'core/services/supa.dart';
import 'core/services/transaction_reminder_service.dart';
import 'core/theme/theme.dart';
import 'feature/auth/auth_store.dart';
import 'feature/autocapture/capture_settings_store.dart';
import 'feature/sync/cloud_sync_engine.dart';
import 'feature/journey/insights.dart';
import 'feature/cashflow/cashflow_logic.dart';
import 'feature/importer/inbox.dart';
import 'feature/journey/journey_data.dart';
import 'feature/membership/membership_store.dart';
import 'feature/web3/web3_tracking.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (e) {
    debugPrint('Tidak bisa memuat .env: $e');
  }
  await Prefs.init();
  await AutoCaptureSettingsStore.instance.load();
  await initializeDateFormatting('id_ID');
  await initializeDateFormatting('en_US');
  ThemeStore.instance.init();

  // In-memory caches that are not keyed by account are dropped on every account switch.
  AccountScope.beforeSwitch.add(() {
    JourneyCache.txs = const [];
    CategoryLearner.reset();
  });

  // Stores that react to account switches register their hooks on first access.
  WalletStore.instance;
  InboxStore.instance;
  MembershipStore.instance;

  // Real-time exchange rate (cached value is used until the fetch completes).
  CurrencyService.init();
  await Supa.init();
  AuthStore.instance.init();
  // Not lazy: wallet accounts start syncing on-chain activity at launch.
  Web3TrackingController.instance.start();
  // Opt-in cloud copy of captured transactions: a pass makes no request unless the user turned it on.
  CloudSyncController.instance.start();
  // Restore the user's daily transaction reminder, if enabled.
  try {
    await TransactionReminderService.instance.initialize();
  } catch (e) {
    debugPrint('Reminder initialization skipped: ${e.runtimeType}');
  }
  runApp(const LifeRankApp());
}
