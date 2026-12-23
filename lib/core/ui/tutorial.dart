import 'package:flutter/material.dart';

import '../services/prefs.dart';
import 'components.dart';

/// One tutorial card. [target] is the id given to [TutorialTarget]; without a visible target the card is centred.
class TutorialStep {
  final String? target;
  final String emoji;
  final String title;
  final String body;
  const TutorialStep(this.target, this.emoji, this.title, this.body);
}

/// First-run walkthrough of the home screen: what every button does, one spotlight at a time.
class Tutorial extends ChangeNotifier {
  Tutorial._();
  static final Tutorial instance = Tutorial._();

  static const _seenKey = 'tutorial_home_seen_v1';

  final Map<String, GlobalKey> _keys = {};

  static const steps = [
    TutorialStep(
      null,
      '👋',
      'Selamat datang di LifeRank',
      'Catat uangmu setiap hari, kumpulkan XP, dan naikkan rank keuanganmu. Ikuti tur singkat ini untuk tahu fungsi tiap tombol.',
    ),
    TutorialStep(
      'rank',
      '🏅',
      'Rank & XP-mu',
      'Ini rank hidupmu. XP naik setiap kali kamu mencatat transaksi dan menyelesaikan misi. Ketuk untuk melihat detail progres.',
    ),
    TutorialStep(
      'hide',
      '👁️',
      'Sembunyikan nominal',
      'Ketuk ikon mata untuk menyamarkan angka saldo saat layarmu terlihat orang lain.',
    ),
    TutorialStep(
      'money',
      '💰',
      'Kas, Masuk, Keluar',
      'Ringkasan bulan ini: sisa uangmu (Kas), total pemasukan, dan total pengeluaran.',
    ),
    TutorialStep(
      'catat',
      '✍️',
      'Catat',
      'Tombol utamamu. Ketuk setiap kali kamu belanja atau menerima uang, cukup beberapa detik.',
    ),
    TutorialStep(
      'scan',
      '🧾',
      'Scan Struk',
      'Foto struk belanja, lalu item dan totalnya terisi otomatis tanpa mengetik.',
    ),
    TutorialStep(
      'coach',
      '🧠',
      'AI Coach',
      'Tanya saran keuangan. Jawabannya berdasarkan data transaksimu sendiri.',
    ),
    TutorialStep(
      'more',
      '🧰',
      'Lainnya',
      'Fitur tambahan: impor transaksi dari bank atau e-wallet, review bulanan, materi belajar, dan mode permainan.',
    ),
    TutorialStep(
      'quests',
      '⚔️',
      'Misi Hari Ini',
      'Tugas kecil harian, misalnya mencatat pengeluaran. Selesaikan untuk XP dan jaga streak harianmu.',
    ),
    TutorialStep(
      'bar',
      '📍',
      'Menu bawah',
      'Beranda: halaman ini. Transaksi: riwayat dan filter. Progres: rank dan grafikmu. Profil: akun, tema, dan pengaturan.',
    ),
    TutorialStep(
      'goals',
      '💰',
      'Catat Penghasilan',
      'Tombol tengah untuk mencatat uang masuk dengan cepat. Target & budget ada di Beranda → Tujuan & budget.',
    ),
  ];

  /// True while the walkthrough is on screen.
  bool running = false;
  int index = 0;

  GlobalKey keyFor(String id) => _keys.putIfAbsent(id, GlobalKey.new);

  void forget(String id) => _keys.remove(id);

  Rect? boundsOf(String id) {
    final ctx = _keys[id]?.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero);
    return topLeft & box.size;
  }

  bool _seen() {
    try {
      return Prefs.getBool(AccountScope.key(_seenKey)) == true;
    } catch (_) {
      return true; // no signed-in account: never nag
    }
  }

  /// Starts the tour once per account; call when the home screen is first shown.
  void startIfFirstTime() {
    if (running || _seen()) return;
    start();
  }

  /// Replays the tour (the "Panduan aplikasi" entry).
  void start() {
    index = 0;
    running = true;
    notifyListeners();
  }

  void next() {
    if (index >= steps.length - 1) {
      finish();
    } else {
      index++;
      notifyListeners();
    }
  }

  void back() {
    if (index > 0) {
      index--;
      notifyListeners();
    }
  }

  void finish() {
    running = false;
    try {
      Prefs.setBool(AccountScope.key(_seenKey), true);
    } catch (_) {}
    notifyListeners();
  }
}

/// Marks a widget as a spotlight target of the tutorial.
class TutorialTarget extends StatefulWidget {
  final String id;
  final Widget child;
  const TutorialTarget({super.key, required this.id, required this.child});

  @override
  State<TutorialTarget> createState() => _TutorialTargetState();
}

class _TutorialTargetState extends State<TutorialTarget> {
  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: Tutorial.instance.keyFor(widget.id),
    child: widget.child,
  );
}

/// Full-screen overlay; put it above the navigation host.
class TutorialOverlay extends StatelessWidget {
  const TutorialOverlay({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Tutorial.instance,
    builder: (context, _) {
      final t = Tutorial.instance;
      if (!t.running) return const SizedBox.shrink();
      final step = Tutorial.steps[t.index];
      final size = MediaQuery.of(context).size;
      const pad = 6.0;
      final raw = step.target == null ? null : t.boundsOf(step.target!);
      Rect? target;
      if (raw != null &&
          raw.width > 0 &&
          raw.height > 0 &&
          raw.top >= 0 &&
          raw.bottom <= size.height &&
          raw.left >= 0 &&
          raw.right <= size.width) {
        target = Rect.fromLTRB(
          raw.left - pad,
          raw.top - pad,
          raw.right + pad,
          raw.bottom + pad,
        );
      }
      final card = _TutorialCard(step: step);
      Widget placed;
      if (target == null) {
        placed = Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: card,
          ),
        );
      } else if (target.center.dy > size.height / 2) {
        placed = Positioned(
          left: 20,
          right: 20,
          bottom: size.height - target.top + 14,
          child: card,
        );
      } else {
        placed = Positioned(
          left: 20,
          right: 20,
          top: target.bottom + 14,
          child: card,
        );
      }
      return Positioned.fill(
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (_, __) => t.finish(),
          child: Stack(
            children: [
              // Swallow every touch so the tutorial cannot trigger the screen underneath.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: CustomPaint(painter: _ScrimPainter(target)),
                ),
              ),
              if (target != null)
                Positioned.fromRect(
                  rect: target,
                  child: IgnorePointer(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.primary, width: 2),
                      ),
                    ),
                  ),
                ),
              placed,
            ],
          ),
        ),
      );
    },
  );
}

class _ScrimPainter extends CustomPainter {
  final Rect? hole;
  _ScrimPainter(this.hole);

  @override
  void paint(Canvas canvas, Size size) {
    var path = Path()..addRect(Offset.zero & size);
    if (hole != null) {
      path = Path.combine(
        PathOperation.difference,
        path,
        Path()
          ..addRRect(RRect.fromRectAndRadius(hole!, const Radius.circular(16))),
      );
    }
    canvas.drawPath(path, Paint()..color = Colors.black.al(0.78));
  }

  @override
  bool shouldRepaint(covariant _ScrimPainter old) => old.hole != hole;
}

class _TutorialCard extends StatelessWidget {
  final TutorialStep step;
  const _TutorialCard({required this.step});

  @override
  Widget build(BuildContext context) {
    final t = Tutorial.instance;
    final last = t.index == Tutorial.steps.length - 1;
    Widget textButton(
      String label,
      VoidCallback onTap,
      Color color, {
      FontWeight w = FontWeight.w600,
      EdgeInsets pad = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    }) => InkWell(
      borderRadius: BorderRadius.circular(40),
      onTap: onTap,
      child: Padding(
        padding: pad,
        child: Text(
          label,
          style: TextStyle(color: color, fontSize: 14, fontWeight: w),
        ),
      ),
    );
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.primary.al(0.5)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(step.emoji, style: const TextStyle(fontSize: 26)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    step.title,
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${t.index + 1}/${Tutorial.steps.length}',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              step.body,
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (!last)
                  textButton(
                    'Lewati',
                    t.finish,
                    AppColors.textMuted,
                    pad: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 10,
                    ),
                  ),
                const Spacer(),
                if (t.index > 0)
                  textButton('Kembali', t.back, AppColors.primary),
                Material(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(40),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(40),
                    onTap: t.next,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 10,
                      ),
                      child: Text(
                        last ? 'Mulai!' : 'Lanjut',
                        style: TextStyle(
                          color: AppColors.onPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
