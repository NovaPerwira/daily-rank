import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../journey/journey.dart';
import 'daily_chest.dart';

/// Peti Harian (Q-01): the three missions of the day and what the chest holds, shown before it is opened.
class ChestScreen extends StatefulWidget {
  final DailyChestPorts? ports;
  const ChestScreen({super.key, this.ports});

  @override
  State<ChestScreen> createState() => _ChestScreenState();
}

class _ChestScreenState extends State<ChestScreen> {
  late final DailyChestPorts _p = widget.ports ?? DailyChestPorts.live();
  late DailyChestState _s;
  bool _busy = false;
  int? _paid;

  @override
  void initState() {
    super.initState();
    if (widget.ports == null) JourneyStore.ensureLoaded();
    _s = _p.read();
  }

  Future<void> _open() async {
    if (_busy || !_s.canOpen) return;
    setState(() => _busy = true);
    final xp = await _p.open();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _paid = xp;
      _s = _p.read();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar(
        'Peti Harian',
        onBack: () => AppNav.popOr(Routes.capaian),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                Center(
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.gold.al(s.claimed ? 0.08 : 0.16),
                    ),
                    child: Icon(
                      s.claimed
                          ? Icons.check_circle_rounded
                          : Icons.card_giftcard_rounded,
                      color: AppColors.gold,
                      size: 44,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  s.claimed ? 'Peti hari ini sudah diambil' : 'Peti Harian',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Isi peti ditampilkan sebelum dibuka. Tidak ada hadiah acak.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Misi hari ini',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${s.doneCount} dari ${s.missions.length}',
                      key: const ValueKey('chest-progress'),
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final m in s.missions)
                  AppCard(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        CircleCheck(checked: m.done, color: AppColors.xpGreen),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.title,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                m.hint,
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                AppCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      IconBadge(
                        Icons.bolt_rounded,
                        color: AppColors.gold,
                        size: 40,
                        radius: 12,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '+${s.rewardXp} XP',
                              key: const ValueKey('chest-reward'),
                              style: TextStyle(
                                color: AppColors.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Bonus kalau ketiga misi hari ini selesai',
                              style: TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Pill('Pasti', color: AppColors.gold, fontSize: 10),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 14,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Hadiah hanya dari kebiasaan sehat, bukan dari besar uang atau risiko.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if ((_paid ?? 0) > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        '+$_paid XP masuk ke rankmu',
                        key: const ValueKey('chest-paid'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.xpGreen,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  PrimaryButton(
                    s.claimed ? 'Sudah diambil' : 'Ambil hadiah',
                    enabled: s.canOpen,
                    loading: _busy,
                    onPressed: _open,
                  ),
                  if (!s.allDone) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Selesaikan misi di atas untuk membuka peti.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
