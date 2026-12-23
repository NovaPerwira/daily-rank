import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../ui/components.dart';
import 'bottom_bar.dart';
import 'nav.dart';
import '../../feature/assistant/assistant_screen.dart';

/// Wraps every page: draws the floating bottom bar on the tab pages and keeps Back going
/// tab to Beranda to exit instead of replaying every tab visited.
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
        if (!didPop && isTab && route != Routes.dashboard) {
          AppNav.go(Routes.dashboard);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        resizeToAvoidBottomInset: true,
        extendBody: true,
        body: child,
        floatingActionButton: isTab && !imeVisible
            ? FloatingActionButton.small(
                heroTag: 'assistant',
                tooltip: 'AI Assistant',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const AssistantScreen(),
                  ),
                ),
                child: const Icon(Icons.auto_awesome),
              )
            : null,
        bottomNavigationBar: (isTab && !imeVisible)
            ? AppBottomBar(
                route: route,
                onTab: AppNav.openTab,
                onAdd: () => AppNav.push(Routes.addTransaction),
              )
            : null,
      ),
    );
  }
}
