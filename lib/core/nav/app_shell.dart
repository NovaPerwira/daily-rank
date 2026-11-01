import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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
        extendBody: true,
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
      Routes.accounts => 1,
      Routes.goals => 3,
      Routes.cashflow => 4,
      _ => -1,
    };
    final bottom = MediaQuery.of(context).padding.bottom;
    final dark = AppColors.palette.isDark;
    return TutorialTarget(
      id: 'bar',
      child: SizedBox(
        height: 64 + bottom + 14,
        child: Stack(clipBehavior: Clip.none, children: [
          // Figma "Tab bar": plain bar, a wide faint indigo shadow upwards, the active tab as an indigo pill.
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 64 + bottom,
            child: Container(
              padding: EdgeInsets.only(bottom: bottom),
              decoration: BoxDecoration(
                color: AppColors.navBar,
                border: dark ? Border(top: BorderSide(color: AppColors.cardBorder)) : null,
                boxShadow: dark ? null : const [BoxShadow(color: Color(0x123629B7), blurRadius: 30, offset: Offset(0, -5))],
              ),
              child: Row(children: [
                _NavItem((c) => SvgPicture.asset('assets/images/figma/home/tab_home.svg', height: 20, colorFilter: ColorFilter.mode(c, BlendMode.srcIn)), 'Beranda', selected == 0, () => AppNav.openTab(Routes.dashboard)),
                _NavItem((c) => Icon(CupertinoIcons.chart_bar_fill, color: c, size: 22), 'Rekening', selected == 1, () => AppNav.openTab(Routes.accounts)),
                const Spacer(flex: 2),
                _NavItem((c) => Icon(CupertinoIcons.chart_pie_fill, color: c, size: 22), 'Anggaran', selected == 3, () => AppNav.openTab(Routes.goals)),
                _NavItem((c) => Icon(CupertinoIcons.creditcard_fill, color: c, size: 22), 'Transaksi', selected == 4, () => AppNav.openTab(Routes.cashflow)),
              ]),
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Center(
              child: TutorialTarget(
                id: 'goals',
                child: Semantics(
                  button: true,
                  label: 'Catat transaksi',
                  child: Pressable(
                    scale: 0.9,
                    onTap: () => AppNav.push(Routes.addTransaction),
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFFFF4267),
                        border: Border.all(color: AppColors.navBar, width: 4),
                      ),
                      child: const Icon(CupertinoIcons.add, color: Colors.white, size: 26),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Active tab: indigo pill with icon + label. Inactive tabs: grey icon only.
class _NavItem extends StatelessWidget {
  final Widget Function(Color) icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _NavItem(this.icon, this.label, this.active, this.onTap);

  @override
  Widget build(BuildContext context) => Expanded(
        flex: active ? 3 : 2,
        child: Semantics(
          selected: active,
          button: true,
          label: label,
          child: Pressable(
            scale: 0.92,
            onTap: onTap,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                height: 40,
                padding: EdgeInsets.symmetric(horizontal: active ? 14 : 8),
                decoration: BoxDecoration(color: active ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  icon(active ? AppColors.onPrimary : AppColors.navInactive),
                  if (active) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(label,
                          maxLines: 1, overflow: TextOverflow.fade, softWrap: false, style: TextStyle(color: AppColors.onPrimary, fontSize: 12, height: 16 / 12)),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      );
}
