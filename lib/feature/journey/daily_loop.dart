import 'dart:math' as math;

/// Habit-loop helpers. Cosmetic only: logging a transaction never pays XP (see TransactionComposer.record),
/// so a surprise here can't be farmed for rank.
class DailyLoop {
  DailyLoop._();

  static const streakMilestones = [3, 7, 14, 30, 60, 100, 200, 365];

  /// Next milestone above [days], or null once every milestone is passed.
  static int? nextMilestone(int days) {
    for (final m in streakMilestones) {
      if (m > days) return m;
    }
    return null;
  }

  static const _finds = [
    '🪙 Kamu menemukan koin emas di dompetmu!',
    '🎁 Peti kecil terbuka: catatanmu makin rapi!',
    '✨ Karaktermu bersinar. Satu catatan lagi, satu langkah lebih jelas.',
    '🍀 Beruntung! Kebiasaan kecilmu terasa makin kuat.',
    '💎 Kamu menemukan permata konsistensi!',
  ];

  static const _rare = [
    '🌟 LANGKA: Peti emas! Kamu salah satu dari sedikit yang mencatat hari ini.',
    '🐉 LANGKA: Naga tidur menyingkir. Catatanmu menjaga uangmu aman.',
  ];

  /// A surprise shown after saving; null on most saves so it stays a surprise.
  /// The first record of a day always gets one (anchors the habit), later ones roughly 1 in 4, and rare finds about 1 in 20.
  static String? logSurprise(
    bool firstOfDay,
    int streakDays, [
    math.Random? random,
  ]) {
    final r = random ?? math.Random();
    final roll = r.nextInt(100);
    if (roll < 5) return _rare[r.nextInt(_rare.length)];
    if (firstOfDay || roll < 30) {
      final base = _finds[r.nextInt(_finds.length)];
      int? hit;
      for (final m in streakMilestones) {
        if (m == streakDays + 1) {
          hit = m;
          break;
        }
      }
      return (firstOfDay && hit != null)
          ? '$base Besok streak-mu tembus $hit hari!'
          : base;
    }
    return null;
  }
}
