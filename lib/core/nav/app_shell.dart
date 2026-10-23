import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../ui/components.dart';
import '../ui/tutorial.dart';
import 'nav.dart';

/// Wraps every page: draws the floating bottom bar on the tab pages and keeps Back going
/// tab → Beranda → exit instead of replaying every tab visited.
class AppShell extends StatelessWidget {
  final GoRouterState state;
  final Widget child;
  const AppShell({super.key, required this.state, required this.child});

  @override
  Widget build(BuildContext context) {
    final route = state.uri.path;
    final isTab = Routes.tabs.contains(route);
    final imeVisible = MediaQuery.of(context).viewInsets.bottom > 0;
    return PopScope(
      // From a non-home tab, Back returns to Beranda first.
      canPop: !(isTab && route != Routes.dashboard),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isTab && route != Routes.dashboard) AppNav.go(Routes.dashboard);
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        resizeToAvoidBottomInset: true,
        body: child,
        bottomNavigationBar: (isTab && !imeVisible) ? _ShellBottomBar(route: route) : null,
      ),
    );
  }
}

class _ShellBottomBar extends StatelessWidget {
  final String route;
  const _ShellBottomBar({required this.route});

  @override
  Widget build(BuildContext context) {
    final selected = switch (route) {
      Routes.dashboard => 0,
      Routes.cashflow => 1,
      Routes.goals => 2,
      Routes.stats => 3,
      Routes.profile => 4,
      _ => -1,
    };
    final bar = NotchedBarBorder(
      borderGradient: LinearGradient(colors: [AppColors.primary.al(0.7), AppColors.cardBorder, AppColors.primary.al(0.35)]),
    );
    return Container(
      color: AppColors.background,
      padding: EdgeInsets.only(left: 14, right: 14, bottom: 10 + MediaQuery.of(context).padding.bottom),
      child: SizedBox(
        height: 28 + 66,
        child: Stack(clipBehavior: Clip.none, children: [
          // Floating bar with a curved notch for the docked button.
          Positioned(
            top: 28,
            left: 0,
            right: 0,
            height: 66,
            child: TutorialTarget(
              id: 'bar',
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: bar,
                  color: AppColors.navBar,
                  shadows: [BoxShadow(color: AppColors.primary.al(0.35), blurRadius: 16, offset: const Offset(0, 4))],
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(children: [
                    _NavItem(Icons.castle_outlined, Icons.castle_rounded, 'Beranda', selected == 0, () => AppNav.openTab(Routes.dashboard)),
                    _NavItem(Icons.menu_book_outlined, Icons.menu_book_rounded, 'Transaksi', selected == 1, () => AppNav.openTab(Routes.cashflow)),
                    const Spacer(),
                    _NavItem(Icons.military_tech_outlined, Icons.military_tech_rounded, 'Progres', selected == 3, () => AppNav.openTab(Routes.stats)),
                    _NavItem(Icons.face_outlined, Icons.face_rounded, 'Profil', selected == 4, () => AppNav.openTab(Routes.profile)),
                  ]),
                ),
              ),
            ),
          ),
          // Centre button: fastest path to log income. Goals stays reachable from Beranda ("Tujuan & budget").
          Positioned(
            top: -7,
            left: 0,
            right: 0,
            child: Center(
              child: TutorialTarget(
                id: 'goals',
                child: Semantics(
                  button: true,
                  label: 'Catat penghasilan',
                  child: GestureDetector(
                    onTap: () => AppNav.push(Routes.addIncome),
                    child: Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: [AppColors.primaryLight, AppColors.primary, AppColors.primaryDark], begin: Alignment.topLeft, end: Alignment.bottomRight),
                        border: Border.all(color: AppColors.navBar, width: 3),
                        boxShadow: [BoxShadow(color: AppColors.primary.al(0.6), blurRadius: 12, offset: const Offset(0, 4))],
                      ),
                      child: Container(
                        margin: const EdgeInsets.all(3),
                        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.al(0.5))),
                        child: Icon(Icons.add_rounded, color: AppColors.onPrimary, size: 28),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 9,
            left: 0,
            right: 0,
            child: ExcludeSemantics(
              child: Text('Penghasilan', textAlign: TextAlign.center, style: TextStyle(color: AppColors.navInactive, fontSize: 11)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _NavItem(this.icon, this.activeIcon, this.label, this.active, this.onTap);

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.primary : AppColors.navInactive;
    final pill = active ? 1.0 : 0.0;
    return Expanded(
      child: Semantics(
        selected: active,
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 48,
              height: 30,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                gradient: LinearGradient(colors: [AppColors.primaryLight.al(0.30 * pill), AppColors.primary.al(0.06 * pill)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                border: Border.all(color: AppColors.primary.al(0.5 * pill), width: 1.2),
              ),
              child: Icon(active ? activeIcon : icon, color: color, size: 22),
            ),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
          ]),
        ),
      ),
    );
  }
}
