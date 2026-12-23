import 'package:flutter/material.dart';

import '../../core/nav/nav.dart';
import '../../core/ui/components.dart';
import '../auth/auth_store.dart';
import '../liferank/life_rank.dart';
import 'character.dart';
import 'character_avatar.dart';

extension RiskLevelIconX on RiskLevel {
  IconData get icon => switch (this) {
    RiskLevel.low => Icons.shield_rounded,
    RiskLevel.medium => Icons.warning_amber_rounded,
    RiskLevel.high => Icons.local_fire_department_rounded,
  };
}

IconData _accessoryIcon(Accessory a) => switch (a) {
  Accessory.none => Icons.block_rounded,
  Accessory.glasses => Icons.visibility_rounded,
  Accessory.headband => Icons.face_rounded,
  Accessory.crown => Icons.workspace_premium_rounded,
  Accessory.wizardHat => Icons.auto_awesome_rounded,
};

/// Small risk pill with icon.
class RiskBadge extends StatelessWidget {
  final RiskLevel level;
  const RiskBadge(this.level, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: level.color.al(0.14),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(level.icon, color: level.color, size: 14),
        const SizedBox(width: 4),
        Text(
          level.label,
          style: TextStyle(
            color: level.color,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

/// Dashboard card: the guide reacts to the current risk tier with a speech bubble.
class MentorCard extends StatefulWidget {
  const MentorCard({super.key});
  @override
  State<MentorCard> createState() => _MentorCardState();
}

class _MentorCardState extends State<MentorCard> {
  @override
  void initState() {
    super.initState();
    CharacterStore.instance.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CharacterStore.instance,
    builder: (context, _) {
      final store = CharacterStore.instance;
      final mentor = store.mentor;
      final risk = store.risk;
      final (title, body) = mentorMessage(risk, mentor.name);
      final fierce = risk == RiskLevel.high;
      final r = leafRadius(big: 30, small: 12);
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: r,
          onTap: () => AppNav.push(Routes.character),
          child: Ink(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: fierce
                  ? const LinearGradient(
                      colors: [Color(0xFF3A0B14), Color(0xFF1A0610)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : LinearGradient(
                      colors: [AppColors.primarySoft, AppColors.card],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              borderRadius: r,
              border: Border.all(
                color: fierce ? risk.color.al(0.6) : AppColors.cardBorder,
              ),
            ),
            child: Row(
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Container(
                    key: ValueKey(risk),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: risk.color.al(0.7), width: 2),
                    ),
                    child: CharacterAvatar(
                      config: mentor,
                      risk: risk,
                      size: 76,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              mentor.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: fierce
                                    ? Colors.white
                                    : AppColors.textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          RiskBadge(risk),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        title,
                        style: TextStyle(
                          color: risk.color,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        body,
                        style: TextStyle(
                          color: fierce
                              ? Colors.white.al(0.8)
                              : AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: fierce ? Colors.white.al(0.6) : AppColors.textMuted,
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

enum _EditTarget {
  hero('Karakterku'),
  mentor('Pembimbing');

  final String label;
  const _EditTarget(this.label);
}

/// Customise the player's hero and the guide, with a live preview of every risk mood.
class CharacterEditorScreen extends StatefulWidget {
  const CharacterEditorScreen({super.key});
  @override
  State<CharacterEditorScreen> createState() => _CharacterEditorScreenState();
}

class _CharacterEditorScreenState extends State<CharacterEditorScreen> {
  _EditTarget _target = _EditTarget.hero;
  late CharacterConfig _hero;
  late CharacterConfig _mentor;
  late RiskLevel _preview;
  late final TextEditingController _name;

  @override
  void initState() {
    super.initState();
    final s = CharacterStore.instance..ensureLoaded();
    _hero = s.hero;
    _mentor = s.mentor;
    _preview = s.risk;
    _name = TextEditingController(text: _hero.name);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  CharacterConfig get _config => _target == _EditTarget.hero ? _hero : _mentor;

  void _update(CharacterConfig c) => setState(() {
    if (_target == _EditTarget.hero) {
      _hero = c;
    } else {
      _mentor = c;
    }
  });

  void _switchTarget(_EditTarget t) {
    setState(() {
      _target = t;
      _name.text = _config.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final config = _config;
    final rankIndex = lifeRank(AuthStore.current.stats?.totalXp ?? 0).rankIndex;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppTopBar('Karakter', onBack: () => AppNav.popOr(Routes.profile)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: PrimaryButton(
            'Simpan karakter',
            leading: const Icon(Icons.check_rounded),
            onPressed: () {
              final h = _hero.name.trim().isEmpty
                  ? CharacterConfig.defaultHero.name
                  : _hero.name.trim();
              final m = _mentor.name.trim().isEmpty
                  ? CharacterConfig.defaultMentor.name
                  : _mentor.name.trim();
              CharacterStore.instance.saveHero(_hero.copyWith(name: h));
              CharacterStore.instance.saveMentor(_mentor.copyWith(name: m));
              Snack.show('Karakter tersimpan');
              AppNav.pop();
            },
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedPills<_EditTarget>(
              options: _EditTarget.values,
              selected: _target,
              label: (t) => t.label,
              onSelect: _switchTarget,
              icon: (t) => t == _EditTarget.hero
                  ? Icons.face_rounded
                  : Icons.psychology_rounded,
            ),
            const SizedBox(height: 20),
            GradientBorderBox(
              radius: leafRadius(big: 36, small: 14),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _preview.color.al(0.7),
                          width: 3,
                        ),
                      ),
                      child: CharacterAvatar(
                        config: config,
                        risk: _preview,
                        size: 148,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      config.name.trim().isEmpty ? 'Tanpa nama' : config.name,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      _target == _EditTarget.hero
                          ? 'Ikon karaktermu di profil'
                          : 'Pembimbing yang memberi saran di Home',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Pratinjau mood berdasarkan risiko',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SegmentedPills<RiskLevel>(
                      options: RiskLevel.values,
                      selected: _preview,
                      label: (r) => r.label,
                      onSelect: (r) => setState(() => _preview = r),
                      icon: (r) => r.icon,
                    ),
                    if (_preview == RiskLevel.high) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Saat risiko keuanganmu tinggi, karakter berubah jadi mode sangar 🔥',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: RiskLevel.high.color,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            const _EditorLabel('Nama'),
            AppTextField(
              controller: _name,
              hint: _target == _EditTarget.hero
                  ? 'Nama hero'
                  : 'Nama pembimbing',
              imeAction: TextInputAction.done,
              maxLength: 24,
              onChanged: (v) => _update(
                config.copyWith(name: v.length > 24 ? v.substring(0, 24) : v),
              ),
            ),
            const SizedBox(height: 18),
            const _EditorLabel('Jenis kelamin'),
            SegmentedPills<Gender>(
              options: Gender.values,
              selected: config.gender,
              label: (g) => g.label,
              onSelect: (g) => _update(config.copyWith(gender: g)),
              icon: (g) =>
                  g == Gender.male ? Icons.male_rounded : Icons.female_rounded,
            ),
            const SizedBox(height: 18),
            const _EditorLabel('Warna kulit'),
            _Swatches(
              skinTones,
              config.skin,
              (i) => _update(config.copyWith(skin: i)),
            ),
            const SizedBox(height: 18),
            const _EditorLabel('Warna rambut'),
            _Swatches(
              hairColors,
              config.hair,
              (i) => _update(config.copyWith(hair: i)),
            ),
            const SizedBox(height: 18),
            const _EditorLabel('Warna kostum'),
            _Swatches(
              outfitColors,
              config.outfit,
              (i) => _update(config.copyWith(outfit: i)),
            ),
            const SizedBox(height: 18),
            const _EditorLabel('Aksesori'),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final a in Accessory.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _AccessoryTile(
                        accessory: a,
                        config: config,
                        selected: a == config.accessory,
                        unlocked: accessoryUnlocked(a, rankIndex),
                        onTap: () {
                          if (accessoryUnlocked(a, rankIndex)) {
                            _update(config.copyWith(accessory: a));
                          } else {
                            Snack.show(
                              '🔒 ${a.label} terbuka di rank ${unlockRankFor(a)?.name} — naikkan rank dengan misi harian',
                            );
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _AccessoryTile extends StatelessWidget {
  final Accessory accessory;
  final CharacterConfig config;
  final bool selected;
  final bool unlocked;
  final VoidCallback onTap;
  const _AccessoryTile({
    required this.accessory,
    required this.config,
    required this.selected,
    required this.unlocked,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final r = leafRadius(big: 22, small: 8);
    final unlockAt = unlockRankFor(accessory);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 84,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.al(0.12) : AppColors.card,
          borderRadius: r,
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.cardBorder,
            width: selected ? 2 : 1.2,
          ),
        ),
        child: Column(
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Opacity(
                  opacity: unlocked ? 1 : 0.35,
                  child: CharacterAvatar(
                    config: config.copyWith(accessory: accessory),
                    risk: RiskLevel.low,
                    size: 44,
                    animated: false,
                  ),
                ),
                if (!unlocked)
                  Icon(
                    Icons.lock_rounded,
                    color: AppColors.textPrimary,
                    size: 18,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _accessoryIcon(accessory),
                  color: selected ? AppColors.primary : AppColors.textMuted,
                  size: 12,
                ),
                const SizedBox(width: 3),
                Flexible(
                  child: Text(
                    unlocked
                        ? accessory.label
                        : (unlockAt?.shortName ?? accessory.label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected
                          ? AppColors.primary
                          : AppColors.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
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

class _EditorLabel extends StatelessWidget {
  final String text;
  const _EditorLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        color: AppColors.textSecondary,
        fontSize: 13,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

class _Swatches extends StatelessWidget {
  final List<Color> colors;
  final int selected;
  final ValueChanged<int> onSelect;
  const _Swatches(this.colors, this.selected, this.onSelect);

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var i = 0; i < colors.length; i++)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: () => onSelect(i),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors[i],
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: i == selected
                        ? AppColors.primary
                        : AppColors.cardBorder,
                    width: i == selected ? 3 : 1,
                  ),
                ),
                child: i == selected
                    ? Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: colors[i].computeLuminance() > 0.6
                            ? Colors.black
                            : Colors.white,
                      )
                    : null,
              ),
            ),
          ),
      ],
    ),
  );
}
