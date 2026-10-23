import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/constants/rank_config.dart';
import 'package:life_rank/feature/cashflow/cashflow_logic.dart';
import 'package:life_rank/feature/dashboard/next_step.dart';
import 'package:life_rank/feature/importer/amounts_and_dates.dart';
import 'package:life_rank/feature/learning/lesson_quiz.dart';
import 'package:life_rank/feature/liferank/life_rank.dart';
import 'package:life_rank/feature/membership/membership_policy.dart';

void main() {
  group('QuickTransactionParser', () {
    String cat(String t) => QuickTransactionParser.parse(t).category;
    double? amt(String t) => QuickTransactionParser.parse(t).amount;

    test('meals use the built-in food category', () {
      expect(cat('makan siang 25rb'), 'Makanan');
      expect(cat('sarapan bubur 12rb'), 'Makanan');
    });
    test('bare amounts are read', () {
      expect(amt('kopi 25000'), 25000);
      expect(amt('bayar kos 1.250.000'), 1250000);
      expect(amt('beli 2 kopi'), isNull);
    });
    test('short keywords need whole words', () {
      expect(cat('beli airpods 2jt'), 'Lainnya');
      expect(cat('bayar tol 15rb'), 'Transport');
      expect(cat('bayar pdam 120rb'), 'Tagihan');
    });
  });

  group('NextStepRules', () {
    test('unknown count shows no step', () => expect(NextStepRules.next(null), isNull));
    test('milestones advance with count', () {
      expect(NextStepRules.next(0)!.target, 1);
      expect(NextStepRules.next(1)!.target, 3);
      expect(NextStepRules.next(3)!.target, 10);
      final done = NextStepRules.next(10)!;
      expect(done.toLesson, isTrue);
      expect(done.target, isNull);
    });
  });

  group('LessonQuiz', () {
    test('wrong options never produce a payload; correct keeps server contract', () {
      for (final l in lessons) {
        for (final o in l.options) {
          expect(LessonQuiz.payloadFor(o), o.correct ? false : isNull);
        }
      }
    });
    test('completed ids come only from lesson rewards', () {
      expect(LessonQuiz.completedIds(['cashflow', 'review', null]), {'cashflow'});
      expect(LessonQuiz.completedIds(['review', 'weekly']), isEmpty);
    });
    test('ranks are habit titles with the fixed ladder', () {
      expect(RankConfig.ranks.map((r) => r.minXp).toList(), [0, 1000, 2000, 3000, 4500, 6000, 8000, 10000]);
    });
  });

  group('LifeRank', () {
    test('divisions go from V to I', () {
      expect(lifeRank(0).label, 'Pemula V');
      expect(lifeRank(200).label, 'Pemula IV');
      expect(lifeRank(999).label, 'Pemula I');
      expect(lifeRank(1000).label, 'Pencatat V');
      expect(lifeRank(999).xpToNext, 1);
    });
    test('last rank counts stars', () {
      final r = lifeRank(11200);
      expect(r.division, 0);
      expect(r.stars, 2);
    });
    test('ordinal increases with every division', () {
      final ords = [0, 250, 500, 999, 1000, 4500, 10000, 10600].map((x) => lifeRank(x).ordinal).toList();
      expect(ords, [...ords]..sort());
      expect(ords.toSet().length, ords.length);
    });
  });

  group('AmountParser', () {
    test('formats', () {
      expect(AmountParser.parse('Rp 25.000')!.value, 25000);
      expect(AmountParser.parse('1.250.000')!.value, 1250000);
      expect(AmountParser.parse('DB 50.000')!.direction, -1);
      expect(AmountParser.parse('CR 100.000')!.direction, 1);
      expect(AmountParser.parse('-50.000')!.direction, -1);
      expect(AmountParser.parse('abc'), isNull);
      expect(AmountParser.parse(''), isNull);
    });
  });

  group('MembershipPolicy', () {
    const now = 1800000000000;
    const day = 86400000;
    const me = '11111111-2222-3333-4444-555555555555';
    MembershipSnapshot snap({String? user = me, Tier tier = Tier.pendamping, AccessState state = AccessState.active, int? exp = now + 10 * day, bool verified = true}) =>
        MembershipSnapshot(user, tier: tier, state: state, expiresAtMs: exp, autoRenewing: true, verified: verified);

    test('verified active snapshot for this account is pendamping', () => expect(MembershipPolicy.isPendamping(snap(), me, now), isTrue));
    test('expired by clock stops counting', () {
      expect(MembershipPolicy.isPendamping(snap(exp: now - 1), me, now), isFalse);
      expect(MembershipPolicy.isPendamping(snap(exp: now), me, now), isFalse);
    });
    test('unverified, no expiry, free tier or other account never count', () {
      expect(MembershipPolicy.isPendamping(snap(verified: false), me, now), isFalse);
      expect(MembershipPolicy.isPendamping(snap(exp: null), me, now), isFalse);
      expect(MembershipPolicy.isPendamping(snap(tier: Tier.free), me, now), isFalse);
      expect(MembershipPolicy.isPendamping(snap(user: 'someone-else'), me, now), isFalse);
      expect(MembershipPolicy.isPendamping(snap(), null, now), isFalse);
    });
    test('unknown server state parses to unknown', () {
      expect(AccessState.parse('on_hold'), AccessState.onHold);
      expect(AccessState.parse('lifetime'), AccessState.unknown);
      expect(AccessState.parse(null), AccessState.unknown);
    });
  });
}
