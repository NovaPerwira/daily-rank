import 'dart:convert';

import '../../core/services/local_stores.dart';
import '../../core/services/prefs.dart';
import '../../core/util/json.dart';

class AssessmentDraft {
  final String id;
  final DateTime expires;
  final Map<String, String> answers;
  final int step;
  final bool complete;
  const AssessmentDraft({
    required this.id,
    required this.expires,
    required this.answers,
    required this.step,
    required this.complete,
  });
}

/// Local assessment draft kept for 7 days until the account exists (finance_assessment_v2).
class DraftStore {
  DraftStore._();

  static const String key = 'finance_assessment_v2';

  static AssessmentDraft? load([DateTime? now]) {
    final at = now ?? DateTime.now();
    try {
      final raw = Prefs.getString(key);
      if (raw == null) return null;
      final d = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final expires = DateTime.parse(
        (d.str('expires') ?? '').replaceFirst(RegExp(r'Z$'), ''),
      );
      if (d.int_('version') != 2 || !expires.isAfter(at)) return null;
      final answers = <String, String>{};
      final rawAnswers = d.obj('answers');
      if (rawAnswers != null) {
        rawAnswers.forEach((k, v) {
          final s = v?.toString() ?? '';
          if (s.isNotEmpty) answers[k] = s;
        });
      }
      return AssessmentDraft(
        id: d.str('id') ?? newId(),
        expires: expires,
        answers: answers,
        step: d.int_('step') ?? 0,
        complete: d.bool_('complete') ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(
    Map<String, String> answers,
    int step, {
    DateTime? now,
    bool complete = false,
  }) async {
    final at = now ?? DateTime.now();
    final old = load(at);
    final ok = await Prefs.setString(
      key,
      jsonEncode({
        'id': old?.id ?? newId(),
        'version': 2,
        'expires': (old?.expires ?? at.add(const Duration(days: 7)))
            .toIso8601String(),
        'answers': answers,
        'step': step,
        'complete': complete,
      }),
    );
    if (!ok) throw StateError('Jawaban belum tersimpan di perangkat');
  }

  static Future<void> clear() async {
    await Prefs.remove(key);
  }
}
