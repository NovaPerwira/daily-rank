import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';

/// What the beginner dashboard recommends right now; derived only from how many transactions are recorded.
class NextStep {
  final String title;
  final String body;
  final String cta;

  /// Milestone "n of target transactions recorded"; null once the beginner milestones are done.
  final int? recorded;
  final int? target;
  final bool toLesson;
  const NextStep(
    this.title,
    this.body,
    this.cta, {
    this.recorded,
    this.target,
    this.toLesson = false,
  });
}

class NextStepRules {
  NextStepRules._();

  /// Beginner milestones, by number of recorded transactions.
  static const milestones = [1, 3, 10];

  /// Null while the transaction list is unknown (loading or failed): never guess "0 transactions".
  static NextStep? next(int? transactionCount) {
    final n = transactionCount;
    if (n == null) return null;
    int? target;
    for (final m in milestones) {
      if (n < m) {
        target = m;
        break;
      }
    }
    if (n == 0) {
      return NextStep(
        'Catat transaksi pertamamu',
        'Mulai dari satu pemasukan atau pengeluaran yang baru terjadi. Cukup beberapa detik.',
        'Catat transaksi',
        recorded: 0,
        target: target,
      );
    }
    if (target != null) {
      return NextStep(
        'Catat satu transaksi lagi',
        'Makin lengkap catatanmu, makin jelas gambaran arus uangmu. Mencatat belum berarti hemat, tapi itu dasarnya.',
        'Catat transaksi',
        recorded: n,
        target: target,
      );
    }
    return const NextStep(
      'Pelajari satu materi singkat',
      'Catatanmu sudah cukup untuk mulai belajar. Jawab satu kasus singkat tentang uang.',
      'Mulai belajar',
      toLesson: true,
    );
  }
}

class NextStepCard extends StatelessWidget {
  final int? transactionCount;
  const NextStepCard({super.key, required this.transactionCount});

  @override
  Widget build(BuildContext context) {
    final step = NextStepRules.next(transactionCount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (step != null) ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Langkah berikutnya',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  step.title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  step.body,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                if (step.recorded != null && step.target != null) ...[
                  const SizedBox(height: 10),
                  AppProgressBar(
                    progress: step.recorded! / step.target!,
                    height: 7,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Target terdekat: ${step.recorded} dari ${step.target} transaksi tercatat',
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 12),
                PrimaryButton(
                  step.cta,
                  onPressed: () => step.toLesson
                      ? AppNav.open(Routes.learning)
                      : AppNav.push(Routes.addTransaction),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (step?.toLesson != true)
          TonalButton(
            'Belajar 1 materi singkat',
            onPressed: () => AppNav.open(Routes.learning),
          ),
      ],
    );
  }
}
