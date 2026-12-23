import 'package:flutter/material.dart';

import '../nav/nav.dart';
import 'components.dart';

/// One page of a tab's sub-navigation: its route and the label shown in the segmented control.
class SubnavItem {
  final String route;
  final String label;
  const SubnavItem(this.route, this.label);
}

/// Pages of the "Catatan" tab. They are siblings, so switching replaces the page like a tab does.
const catatanItems = <SubnavItem>[
  SubnavItem(Routes.cashflow, 'Transaksi'),
  SubnavItem(Routes.inbox, 'Perlu ditinjau'),
  SubnavItem(Routes.accounts, 'Rekening'),
];

/// Segmented control that moves between the sibling pages of one tab.
class AppSubnav extends StatelessWidget {
  final List<SubnavItem> items;

  /// Route of the page on screen.
  final String current;

  /// Optional count per route, shown after the label (for example 3 rows waiting for review).
  final Map<String, int> badges;
  const AppSubnav({
    super.key,
    required this.items,
    required this.current,
    this.badges = const {},
  });

  String _label(SubnavItem i) {
    final n = badges[i.route] ?? 0;
    return n > 0 ? '${i.label} · $n' : i.label;
  }

  @override
  Widget build(BuildContext context) => SegmentedPills<SubnavItem>(
    options: items,
    selected: items.firstWhere(
      (i) => i.route == current,
      orElse: () => items.first,
    ),
    label: _label,
    onSelect: (i) {
      if (i.route != current) AppNav.openTab(i.route);
    },
  );
}

/// Sub-navigation of the Catatan tab: Transaksi, Perlu ditinjau, Rekening.
class CatatanSubnav extends StatelessWidget {
  final String current;
  final int waiting;
  const CatatanSubnav({super.key, required this.current, this.waiting = 0});

  @override
  Widget build(BuildContext context) => AppSubnav(
    items: catatanItems,
    current: current,
    badges: {Routes.inbox: waiting},
  );
}
