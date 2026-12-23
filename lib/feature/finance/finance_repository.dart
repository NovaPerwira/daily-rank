import '../../core/services/supa.dart';
import '../onboarding/assessment.dart';

abstract interface class FinanceBackend {
  Future<Map<String, dynamic>?> load(String user);
  Future<void> save(String user, Map<String, dynamic> value);
}

class SupabaseFinanceBackend implements FinanceBackend {
  void _check(String user) {
    if (Supa.client.auth.currentUser?.id != user)
      throw StateError('Sesi akun berubah. Masuk kembali.');
  }

  @override
  Future<Map<String, dynamic>?> load(String user) async {
    _check(user);
    final row = await Supa.client
        .from('finance_plans')
        .select('data,revision')
        .eq('user_id', user)
        .maybeSingle();
    _check(user);
    if (row == null) return null;
    final data = Map<String, dynamic>.from((row['data'] as Map?) ?? {});
    data['revision'] = row['revision'];
    return data;
  }

  @override
  Future<void> save(String user, Map<String, dynamic> value) async {
    _check(user);
    await Supa.client.rpc(
      'save_finance_plan',
      params: {
        'p_data': value,
        'p_revision': (value['revision'] as num?)?.toInt() ?? 0,
      },
    );
    _check(user);
  }
}

class FinanceData {
  final Map<String, dynamic> json;
  FinanceData([Map<String, dynamic>? data]) : json = data ?? const {};

  Map<String, String> get answers {
    final raw = json['answers'];
    if (raw is! Map) return const {};
    return {
      for (final e in raw.entries)
        if (e.value is String) e.key.toString(): e.value as String,
    };
  }

  /// Null when no v2 assessment is saved (legacy v1 answers need a retake).
  RiskProfile? get riskProfile {
    final a = answers;
    if (a.isNotEmpty &&
        (json['assessmentVersion'] as num?)?.toInt() == assessmentVersion) {
      return RiskProfile.fromAnswers(a);
    }
    return null;
  }

  bool get setupComplete => json['setupComplete'] == true;
  int? get openingBalance => (json['openingBalance'] as num?)?.toInt();
}

/// Account-level plan: quiz answers and the wallet setup gate. Goals, budgets and savings live in the
/// journey (JourneyStore); this no longer keeps its own copies of them.
class FinanceRepository {
  final String user;
  final FinanceBackend _backend;
  FinanceData data = FinanceData();

  FinanceRepository(this.user, [FinanceBackend? backend])
    : _backend = backend ?? SupabaseFinanceBackend();

  /// Repository for the currently signed-in account.
  factory FinanceRepository.forCurrentUser() {
    final id = Supa.client.auth.currentUser?.id;
    if (id == null) throw StateError('Login diperlukan');
    return FinanceRepository(id);
  }

  Future<void> load() async {
    data = FinanceData(await _backend.load(user));
  }

  Future<void> _save(Map<String, dynamic> changes) async {
    final next = {...data.json, ...changes};
    await _backend.save(user, next);
    data = FinanceData({
      ...next,
      'revision': ((next['revision'] as num?)?.toInt() ?? 0) + 1,
    });
  }

  String _nowUtc() => DateTime.now().toUtc().toIso8601String();

  Future<void> importAnswers(
    String draft,
    Map<String, String> answers, {
    required bool replace,
  }) async {
    if (data.json['draftId'] == draft) return;
    if (data.answers.isNotEmpty && !replace)
      throw StateError('Konfirmasi ganti personalisasi terlebih dahulu.');
    await _save({
      'answers': answers,
      'draftId': draft,
      'riskProfile': RiskProfile.fromAnswers(answers).toJson(),
      'ruleVersion': assessmentVersion,
      'consentVersion': 1,
      'assessmentVersion': assessmentVersion,
      'completedAt': _nowUtc(),
    });
  }

  Future<void> setup(
    String wallet,
    int? openingBalance,
    String timezone,
  ) async {
    if (wallet.trim().isEmpty || (openingBalance != null && openingBalance < 0))
      throw ArgumentError('Dompet/saldo tidak valid');
    if (!const [
      'Asia/Jakarta',
      'Asia/Makassar',
      'Asia/Jayapura',
      'UTC',
    ].contains(timezone))
      throw ArgumentError('Zona waktu tidak valid');
    await _save({
      'wallet': wallet.trim(),
      'openingBalance': openingBalance,
      'currency': 'IDR',
      'timezone': timezone,
      'setupComplete': true,
    });
  }
}
