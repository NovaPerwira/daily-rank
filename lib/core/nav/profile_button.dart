import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../ui/components.dart';
import 'nav.dart';

/// Profil is not a tab; every tab page offers it from the top right. Keeps the 44 px touch target.
class ProfileButton extends StatelessWidget {
  const ProfileButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Profil',
    onPressed: () => AppNav.open(Routes.profile),
    iconSize: 30,
    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    icon: Icon(
      CupertinoIcons.person_crop_circle_fill,
      color: AppColors.primary,
    ),
  );
}
