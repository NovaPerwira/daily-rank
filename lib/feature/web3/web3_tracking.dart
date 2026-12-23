import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/model/models.dart';
import '../../core/services/prefs.dart';
import '../../core/services/supa.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import '../auth/auth_store.dart';
import '../auth/web3_identity.dart';
import '../cashflow/cashflow_logic.dart';
import '../../core/services/local_stores.dart';

const String web3PocketId = 'web3';

const Map<int, String> chainNames = {
  1: 'Ethereum',
  10: 'Optimism',
  56: 'BNB Chain',
  137: 'Polygon',
  8453: 'Base',
  42161: 'Arbitrum',
};

const Map<int, String> _explorers = {
  1: 'https://etherscan.io',
  10: 'https://optimistic.etherscan.io',
  56: 'https://bscscan.com',
  137: 'https://polygonscan.com',
  8453: 'https://basescan.org',
  42161: 'https://arbiscan.io',
};

class Web3Leg {
  final bool incoming;
  final String symbol;
  final String amount;
  final int idr;
  const Web3Leg({
    required this.incoming,
    required this.symbol,
    required this.amount,
    required this.idr,
  });

  factory Web3Leg.fromJson(Json j) => Web3Leg(
    incoming: j.str('dir') == 'in',
    symbol: j.str('symbol') ?? '',
    amount: j.str('amount') ?? '0',
    idr: j.dbl('idr')?.round() ?? 0,
  );
}

class Web3Activity {
  final String id;
  final int chainId;
  final String txHash;
  final DateTime occurredAt;
  final String kind;
  final List<Web3Leg> legs;
  final int netIdr;
  final int gasIdr;
  const Web3Activity({
    required this.id,
    required this.chainId,
    required this.txHash,
    required this.occurredAt,
    required this.kind,
    required this.legs,
    required this.netIdr,
    required this.gasIdr,
  });

  String get chainName => chainNames[chainId] ?? 'Chain $chainId';
  Uri? get explorerUrl {
    final base = _explorers[chainId];
    return base == null ? null : Uri.parse('$base/tx/$txHash');
  }

  factory Web3Activity.fromJson(Json j) => Web3Activity(
    id: j.str('id') ?? '',
    chainId: j.int_('chain_id') ?? 0,
    txHash: j.str('tx_hash') ?? '',
    occurredAt: Dates.parseDateTime(j.str('occurred_at')) ?? DateTime.now(),
    kind: j.str('kind') ?? 'contract',
    legs: jsonObjects(j['legs']).map(Web3Leg.fromJson).toList(),
    netIdr: j.dbl('net_idr')?.toInt() ?? 0,
    gasIdr: j.dbl('gas_idr')?.toInt() ?? 0,
  );
}

class Web3WalletInfo {
  final String id;
  final String address;
  final bool trackingEnabled;
  final DateTime? lastSyncedAt;
  final String? lastError;
  const Web3WalletInfo({
    required this.id,
    required this.address,
    required this.trackingEnabled,
    this.lastSyncedAt,
    this.lastError,
  });

  factory Web3WalletInfo.fromJson(Json j) => Web3WalletInfo(
    id: j.str('id') ?? '',
    address: j.str('address') ?? '',
    trackingEnabled: j.bool_('tracking_enabled') ?? true,
    lastSyncedAt: Dates.parseDateTime(j.str('last_synced_at')),
    lastError: j.str('last_error'),
  );
}

class SyncOutcome {
  final int added;
  final List<String> errors;
  const SyncOutcome(this.added, this.errors);
}

abstract interface class Web3TrackingBackend {
  Future<SyncOutcome> sync();
  Future<List<Web3WalletInfo>> wallets(String user);
  Future<List<Web3Activity>> activity(String user, {int limit = 50});
  Future<void> setTracking(String walletId, bool enabled);
}

class SupabaseWeb3Backend implements Web3TrackingBackend {
  @override
  Future<SyncOutcome> sync() async {
    final response = await Supa.client.functions.invoke('web3-sync');
    final data = response.data;
    if (data is! Map) return const SyncOutcome(0, []);
    final map = Map<String, dynamic>.from(data);
    var added = 0;
    final errors = <String>[];
    for (final row in jsonObjects(map['results'])) {
      added += row.int_('added') ?? 0;
      for (final e in (row['errors'] as List? ?? const [])) {
        errors.add(e.toString());
      }
    }
    return SyncOutcome(added, errors);
  }

  @override
  Future<List<Web3WalletInfo>> wallets(String user) async {
    final rows = await Supa.client
        .from('web3_wallets')
        .select('id,address,tracking_enabled,last_synced_at,last_error')
        .eq('user_id', user);
    return jsonObjects(rows).map(Web3WalletInfo.fromJson).toList();
  }

  @override
  Future<List<Web3Activity>> activity(String user, {int limit = 50}) async {
    final rows = await Supa.client
        .from('web3_activity')
        .select('id,chain_id,tx_hash,occurred_at,kind,legs,net_idr,gas_idr')
        .eq('user_id', user)
        .order('occurred_at', ascending: false)
        .limit(limit);
    return jsonObjects(rows).map(Web3Activity.fromJson).toList();
  }

  @override
  Future<void> setTracking(String walletId, bool enabled) async {
    await Supa.client
        .from('web3_wallets')
        .update({'tracking_enabled': enabled})
        .eq('id', walletId);
  }
}

class Web3State {
  final bool isWalletAccount;
  final bool syncing;
  final String? error;
  final List<Web3WalletInfo> wallets;
  final List<Web3Activity> activity;

  /// Bumped whenever new transactions were recorded; transaction pages reload on change.
  final int revision;
  const Web3State({
    this.isWalletAccount = false,
    this.syncing = false,
    this.error,
    this.wallets = const [],
    this.activity = const [],
    this.revision = 0,
  });

  Web3State copyWith({
    bool? isWalletAccount,
    bool? syncing,
    Object? error = _keep,
    List<Web3WalletInfo>? wallets,
    List<Web3Activity>? activity,
    int? revision,
  }) => Web3State(
    isWalletAccount: isWalletAccount ?? this.isWalletAccount,
    syncing: syncing ?? this.syncing,
    error: identical(error, _keep) ? this.error : error as String?,
    wallets: wallets ?? this.wallets,
    activity: activity ?? this.activity,
    revision: revision ?? this.revision,
  );
}

const Object _keep = Object();

/// Keeps a wallet-login account's on-chain history flowing into Transactions with no user
/// action: syncs right after sign-in and whenever the app returns to the foreground (at most
/// every 5 minutes); a server cron covers the time the app is closed.
class Web3TrackingController extends ChangeNotifier
    with WidgetsBindingObserver {
  Web3TrackingController._();
  static final Web3TrackingController instance = Web3TrackingController._();

  static const _autoInterval = Duration(minutes: 5);
  final Web3TrackingBackend _backend = SupabaseWeb3Backend();

  Web3State _state = const Web3State();
  Web3State get state => _state;

  String? _user;
  DateTime? _lastAttempt;
  bool _started = false;

  void _set(Web3State s) {
    _state = s;
    notifyListeners();
  }

  void start() {
    if (_started) return;
    _started = true;
    AuthStore.instance.addListener(_onAuthChange);
    _onAuthChange();
    WidgetsBinding.instance.addObserver(this);
  }

  void _onAuthChange() {
    final auth = AuthStore.current;
    final isWallet = auth.isAuthenticated && auth.authMethod == AuthMethod.web3;
    _onAuth(isWallet ? auth.userId : null);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(sync());
  }

  void _onAuth(String? newUser) {
    if (newUser == _user) return;
    _user = newUser;
    _lastAttempt = null;
    _set(
      Web3State(isWalletAccount: newUser != null, revision: _state.revision),
    );
    if (newUser != null) {
      _ensurePocket(newUser);
      unawaited(sync());
    }
  }

  Future<void> sync({bool force = false}) async {
    final u = _user;
    if (u == null) return;
    if (_state.syncing) return;
    final last = _lastAttempt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < _autoInterval)
      return;
    _lastAttempt = DateTime.now();
    _set(_state.copyWith(syncing: true, error: null));
    try {
      final outcome = await _backend.sync();
      if (_user != u) return;
      if (outcome.added > 0)
        _set(_state.copyWith(revision: _state.revision + 1));
      if (outcome.errors.isNotEmpty) {
        _set(
          _state.copyWith(
            error: 'Sebagian jaringan belum tersinkron. Dicoba lagi otomatis.',
          ),
        );
      }
    } catch (e) {
      if (_user == u)
        _set(
          _state.copyWith(
            error: 'Sinkronisasi gagal. Periksa koneksi; dicoba lagi otomatis.',
          ),
        );
      debugPrint('Web3Tracking: web3 sync failed: ${e.runtimeType}');
    } finally {
      _set(_state.copyWith(syncing: false));
      if (_user == u) {
        unawaited(reload());
      } else if (_user != null) {
        unawaited(sync());
      }
    }
  }

  Future<void> reload() async {
    final u = _user;
    if (u == null) return;
    try {
      final results = await Future.wait([
        _backend.wallets(u),
        _backend.activity(u),
      ]);
      if (_user != u) return;
      _set(
        _state.copyWith(
          wallets: results[0] as List<Web3WalletInfo>,
          activity: results[1] as List<Web3Activity>,
        ),
      );
    } catch (_) {
      _set(
        _state.copyWith(
          error: _state.error ?? 'Riwayat on-chain belum bisa dimuat.',
        ),
      );
    }
  }

  Future<void> setTracking(Web3WalletInfo wallet, bool enabled) async {
    await _backend.setTracking(wallet.id, enabled);
    await reload();
    if (enabled) await sync(force: true);
  }

  /// Synced rows are tagged "[[wallet:web3]]"; give them a pocket to land in.
  void _ensurePocket(String u) {
    try {
      if (AccountScope.user != u) return;
      if (WalletPocketService.getPockets().any((p) => p.id == web3PocketId))
        return;
      WalletPocketService.upsertPocket(
        WalletPocket(
          id: web3PocketId,
          name: 'Web3 Wallet',
          emoji: '💎',
          color: const Color(0xFF8B5CF6),
          initialBalance: 0.0,
          createdAt: DateTime.now(),
        ),
      );
      WalletStore.instance.reload();
    } catch (e) {
      debugPrint('Web3Tracking: web3 pocket not created: ${e.runtimeType}');
    }
  }
}
