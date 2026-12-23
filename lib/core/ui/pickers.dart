import 'package:flutter/material.dart';

import 'components.dart';

/// showDatePicker with the app's range (2000-01-01 … 2101-12-31). Returns the picked date or null.
Future<DateTime?> pickAppDate(BuildContext context, DateTime initial) async {
  final picked = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(2000),
    lastDate: DateTime(2101, 12, 31),
    builder: (ctx, child) => Theme(
      data: Theme.of(ctx).copyWith(
        colorScheme: Theme.of(ctx).colorScheme.copyWith(
          primary: AppColors.primary,
          onPrimary: AppColors.onPrimary,
          surface: AppColors.card,
        ),
      ),
      child: child!,
    ),
  );
  return picked == null
      ? null
      : DateTime(picked.year, picked.month, picked.day);
}

/// showTimePicker in 24h mode. Returns (hour, minute) or null.
Future<(int, int)?> pickAppTime(
  BuildContext context,
  int hour,
  int minute, {
  String? title,
}) async {
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: hour, minute: minute),
    helpText: title,
    builder: (ctx, child) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
      child: Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
            primary: AppColors.primary,
            surface: AppColors.fill,
          ),
        ),
        child: child!,
      ),
    ),
  );
  return picked == null ? null : (picked.hour, picked.minute);
}

/// 24h "HH:mm".
String formatTime(int hour, int minute) =>
    '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
