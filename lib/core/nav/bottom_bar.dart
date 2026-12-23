import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../ui/components.dart';
import '../ui/tutorial.dart';
import 'nav.dart';

class BarTab {
  final String label;
  final IconData icon;
  final String route;
  const BarTab(this.label, this.icon, this.route);
}

/// The four tabs around the centre Catat button, left to right: Hari ini, Catatan, [+ Catat], Jalur, Capaian.
/// Profil is not a tab: it opens from the avatar at the top right of each tab page.
const barTabs = <BarTab>[
  BarTab('Hari ini', CupertinoIcons.house_fill, Routes.dashboard),
  BarTab('Catatan', CupertinoIcons.list_bullet, Routes.cashflow),
  BarTab('Jalur', Icons.track_changes_rounded, Routes.goals),
  BarTab('Capaian', Icons.emoji_events_outlined, Routes.capaian),
];

/// The centre button's icon (public so tests can find it).
const barAddIcon = CupertinoIcons.add;

/// Index into [barTabs] of the tab a route belongs to, or null when no tab should be lit.
/// Inbox and Rekening are sub-pages of Catatan; the statistics page belongs to Capaian; Profil lights nothing.
int? barTabIndexFor(String route) {
  final owner = switch (route) {
    Routes.accounts || Routes.inbox => Routes.cashflow,
    Routes.stats => Routes.capaian,
    _ => route,
  };
  final i = barTabs.indexWhere((t) => t.route == owner);
  return i < 0 ? null : i;
}

/// Bottom bar: four labelled tabs and the centre Catat button (quick add is at most two taps from anywhere).
class AppBottomBar extends StatelessWidget {
  final String route;
  final ValueChanged<String> onTab;
  final VoidCallback onAdd;
  const AppBottomBar({
    super.key,
    required this.route,
    required this.onTab,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final selected = barTabIndexFor(route);
    final bottom = MediaQuery.of(context).padding.bottom;
    Widget tab(int i) => Expanded(
      child: _BarItem(
        tab: barTabs[i],
        active: selected == i,
        onTap: () => onTab(barTabs[i].route),
      ),
    );
    return TutorialTarget(
      id: 'bar',
      child: Container(
        height: 66 + bottom,
        padding: EdgeInsets.only(bottom: bottom),
        decoration: BoxDecoration(
          color: AppColors.navBar,
          border: Border(top: BorderSide(color: AppColors.cardBorder)),
        ),
        child: Row(
          children: [
            tab(0),
            tab(1),
            Expanded(child: _AddButton(onTap: onAdd)),
            tab(2),
            tab(3),
          ],
        ),
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  final BarTab tab;
  final bool active;
  final VoidCallback onTap;
  const _BarItem({
    required this.tab,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.navInactive;
    return Semantics(
      container: true,
      button: true,
      selected: active,
      label: tab.label,
      excludeSemantics: true,
      child: Pressable(
        scale: 0.92,
        onTap: onTap,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The active tab sits in a soft pill, so it reads at a glance and not by colour alone.
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 56,
                height: 30,
                decoration: BoxDecoration(
                  color: active
                      ? AppColors.primary.al(0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Icon(tab.icon, color: color, size: 22),
              ),
              const SizedBox(height: 2),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final VoidCallback onTap;
  const _AddButton({required this.onTap});

  @override
  Widget build(BuildContext context) => Center(
    child: TutorialTarget(
      id: 'goals',
      child: Semantics(
        button: true,
        label: 'Catat transaksi',
        excludeSemantics: true,
        child: Pressable(
          scale: 0.9,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.al(0.33),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Icon(barAddIcon, color: AppColors.onPrimary, size: 24),
              ),
              const SizedBox(height: 2),
              Text(
                'Catat',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
