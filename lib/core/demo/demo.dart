import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import '../api/accounts_api.dart';
import '../api/ledger_models.dart' hide AccountScope;
import '../api/ledger_models.dart' as ledger show AccountScope;
import '../api/money.dart';
import '../../feature/cashflow/cashflow_logic.dart';
import '../../feature/importer/classifier.dart';
import '../../feature/importer/import_engine.dart';
import '../../feature/importer/inbox.dart';
import '../../feature/journey/journey.dart';
import '../model/models.dart';
import '../services/prefs.dart';
import '../util/format.dart';

/// Demo mode: run with `--dart-define=DEMO=true` to open the app signed in as the account shown in the design
/// (Rahmat, his records, accounts, goals and a 42-day streak), with no backend. Never on in a normal build.
const bool kDemo = bool.fromEnvironment('DEMO');

const demoUserId = 'demo-rahmat';

User demoUser() => User(
  id: demoUserId,
  appMetadata: const {},
  userMetadata: const {'username': 'Rahmat'},
  aud: 'authenticated',
  createdAt: DateTime.now().toIso8601String(),
);

UserProfile demoProfile() => UserProfile(
  id: 'demo-profile',
  userId: demoUserId,
  username: 'Rahmat',
  createdAt: DateTime.now(),
);

UserStats demoStats() => const UserStats(
  id: 'demo-stats',
  userId: demoUserId,
  financialXp: 820,
  habitXp: 520,
  knowledgeXp: 110,
);

TransactionModel _tx(
  String id,
  String type,
  double amount,
  String category,
  int daysAgo,
  String note,
  String wallet, {
  String? incomeType,
}) => TransactionModel(
  id: id,
  userId: demoUserId,
  type: type,
  amount: amount,
  category: category,
  date: Dates.addDays(Dates.today(), -daysAgo),
  incomeType: incomeType,
  note: WalletStore.encodeNote(note, wallet),
);

/// The records listed in the design's Catatan screen, newest first.
List<TransactionModel> demoTransactions() => [
  _tx('d1', 'expense', 35000, 'Makanan', 0, 'Makan siang', 'gopay'),
  _tx('d2', 'expense', 25000, 'Transport', 0, 'Ojek ke kantor', 'gopay'),
  _tx(
    'd3',
    'income',
    6000000,
    'Pemasukan',
    1,
    'Gaji November',
    'bca',
    incomeType: 'fixed',
  ),
  _tx('d4', 'expense', 200000, 'Tagihan', 1, 'Token listrik', 'bca'),
  _tx('d5', 'expense', 187500, 'Belanja', 2, 'Belanja bulanan', 'cash'),
  _tx(
    'd6',
    'income',
    500000,
    'Pemasukan',
    2,
    'Freelance desain',
    'bca',
    incomeType: 'side',
  ),
  _tx('d7', 'expense', 42000, 'Makanan', 3, 'Makan malam', 'gopay'),
  _tx('d8', 'expense', 18000, 'Transport', 4, 'Ojek pulang', 'gopay'),
  _tx('d9', 'expense', 55000, 'Makanan', 5, 'Kopi dan roti', 'cash'),
  _tx('d10', 'expense', 30000, 'Transport', 6, 'Parkir bulanan', 'cash'),
];

JourneyState demoJourney() {
  final today = Dates.today();
  return JourneyState(
    goals: const [
      Goal(
        id: 'g1',
        name: 'Dana darurat',
        emoji: '🛡️',
        target: 3200000,
        saved: 2640000,
      ),
      Goal(
        id: 'g2',
        name: 'Liburan Bali',
        emoji: '🌴',
        target: 10000000,
        saved: 3200000,
      ),
    ],
    budgets: const [Budget('Makanan', 1500000), Budget('Transport', 600000)],
    profile: const FreedomProfile(
      monthlyIncome: 6500000,
      balance: 13220000,
      savings: 0,
      investments: 0,
      essentialExpense: 3300000,
      setupDone: true,
      dream: 'Bebas finansial',
    ),
    // Closed every day up to yesterday: with today's records that makes a 42-day streak, still waiting for Tutup Hari.
    checkIns: {for (var i = 1; i <= 41; i++) Dates.addDays(today, -i)},
    claimed: {'daily:${Dates.iso(today)}:complete7'},
  );
}

ImportedTx _row(
  String id,
  String merchant,
  double amount,
  String category,
  String account, {
  bool income = false,
}) => ImportedTx(
  id: id,
  line: 1,
  raw: merchant,
  date: Dates.today(),
  time: null,
  description: merchant,
  merchant: merchant,
  amount: amount,
  direction: income ? 1 : -1,
  kind: income ? TxKind.income : TxKind.expense,
  category: category,
  account: account,
  currency: 'IDR',
  reference: null,
  sourceFile: 'notifikasi',
  batchId: 'demo',
  confidence: .9,
  needsReview: false,
  reasons: const [],
);

/// Writes the design's accounts and the four waiting items into the device stores of the demo account.
/// Call after the account scope points at [demoUserId].
void seedDemoStores() {
  Prefs.setStringList(AccountScope.key('wallet_pockets_v1'), [
    for (final p in [
      WalletPocket(
        id: 'cash',
        name: 'Kas',
        emoji: '💵',
        color: const Color(0xFF26A06A),
        initialBalance: 1500000,
        createdAt: DateTime(2026, 1, 1),
      ),
      WalletPocket(
        id: 'bca',
        name: 'BCA',
        emoji: '🏦',
        color: const Color(0xFF3B82F6),
        initialBalance: 8000000,
        createdAt: DateTime(2026, 1, 1),
        type: AccountType.bank,
      ),
      WalletPocket(
        id: 'gopay',
        name: 'GoPay',
        emoji: '📱',
        color: const Color(0xFF14B8A6),
        initialBalance: 250000,
        createdAt: DateTime(2026, 1, 1),
        type: AccountType.ewallet,
      ),
    ])
      p.toJsonString(),
  ]);
  final rows = [
    _row('i1', 'Kopi Kenangan', 28000, 'Makanan', 'GoPay'),
    _row('i2', 'Gojek', 17500, 'Transport', 'GoPay'),
    _row('i3', 'Alfamart', 64200, 'Belanja', 'BCA'),
    _row('i4', 'Transfer masuk', 500000, 'Pemasukan', 'BCA', income: true),
  ];
  Prefs.setString(
    'transaction_inbox_v1:$demoUserId',
    jsonEncode([
      for (final r in rows)
        {...InboxCodec.toMap(r), 'status': InboxStatus.pending.name},
    ]),
  );
  JourneyStore.replaceFromServer(demoJourney());
}

LedgerAccount _acct(
  String id,
  String name,
  LedgerAccountType type,
  int rupiah, {
  bool known = true,
  String? pocket,
}) => LedgerAccount(
  id: id,
  name: name,
  type: type,
  scope: ledger.AccountScope.personal,
  currency: 'IDR',
  openingBalance: Money.ofMinor(rupiah * 100),
  openingDate: DateTime(2026, 1, 1),
  isLiquid: true,
  isInvestable: false,
  archived: false,
  openingBalanceKnown: known,
  balance: Money.ofMinor(rupiah * 100),
  legacyPocketId: pocket,
);

/// The accounts listed in the design's Rekening screen; edits are accepted and not kept.
class DemoAccountsApi implements AccountsApi {
  @override
  Future<List<LedgerAccount>> listAccounts() async => [
    _acct('a1', 'BCA Tabungan', LedgerAccountType.bank, 8450000, pocket: 'bca'),
    _acct('a2', 'GoPay', LedgerAccountType.ewallet, 650000, pocket: 'gopay'),
    _acct('a3', 'Kas', LedgerAccountType.cash, 320000, pocket: 'cash'),
    _acct('a4', 'Dana Darurat (Jago)', LedgerAccountType.savings, 5000000),
    _acct('a5', 'Kartu Kredit', LedgerAccountType.credit, 0, known: false),
  ];

  @override
  Future<LedgerAccount> createAccount(AccountDraft draft) async => _acct(
    'new',
    draft.name,
    draft.type,
    0,
    known: draft.openingBalance != null,
  );

  @override
  Future<LedgerAccount> updateAccount(String id, AccountPatch patch) async =>
      (await listAccounts()).firstWhere((a) => a.id == id);

  @override
  Future<void> archiveAccount(String id) async {}

  @override
  Future<List<UploadResult>> uploadDeviceAccounts(
    List<DeviceAccount> items,
  ) async => const [];
}
