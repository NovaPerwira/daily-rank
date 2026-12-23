import 'package:flutter/material.dart';

import '../services/currency_service.dart';
import '../theme/app_colors.dart';
import '../util/format.dart';

enum CurrencyMode { usd, idr }

class WealthRank {
  final String name;
  final String subtitle;
  final double minUSD;

  /// -1 means unlimited
  final double maxUSD;
  final Color color;
  final Color glowColor;
  final String emoji;
  final String badge;
  const WealthRank(
    this.name,
    this.subtitle,
    this.minUSD,
    this.maxUSD,
    this.color,
    this.glowColor,
    this.emoji,
    this.badge,
  );
}

class DailyTodoSeed {
  final String id;
  final String title;
  final String desc;
  final String icon;
  final int points;
  const DailyTodoSeed(this.id, this.title, this.desc, this.icon, this.points);
}

class WealthConfig {
  WealthConfig._();

  /// Live 1 USD → IDR rate (fallback 16,000).
  static double get usdToIdr => CurrencyService.usdToIdr;

  /// 1 financial XP = IDR 100,000.
  static const double xpToIdr = 100000.0;

  static const ranks = [
    WealthRank(
      'Beginner',
      'Just Starting',
      0,
      1000,
      AppColors.wealthBeginner,
      AppColors.wealthBeginnerGlow,
      '🌱',
      'BG',
    ),
    WealthRank(
      'Starter',
      'Building Foundation',
      1000,
      10000,
      AppColors.wealthStarter,
      AppColors.wealthStarterGlow,
      '⚡',
      'ST',
    ),
    WealthRank(
      'Builder',
      'Wealth Builder',
      10000,
      50000,
      AppColors.wealthBuilder,
      AppColors.wealthBuilderGlow,
      '🔷',
      'BL',
    ),
    WealthRank(
      'Elite',
      'Elite Investor',
      50000,
      250000,
      AppColors.wealthElite,
      AppColors.wealthEliteGlow,
      '💎',
      'EL',
    ),
    WealthRank(
      'Wealth Master',
      'Financial Freedom',
      250000,
      -1,
      AppColors.wealthMaster,
      AppColors.wealthMasterGlow,
      '👑',
      'WM',
    ),
  ];

  static const dailyFinancialTodos = [
    DailyTodoSeed(
      'todo-f1',
      'Catat pengeluaran hari ini',
      'Track setiap rupiah yang keluar',
      '📝',
      50,
    ),
    DailyTodoSeed(
      'todo-f2',
      'Review saldo rekening tabungan',
      'Cek apakah sesuai target bulan ini',
      '🏦',
      30,
    ),
    DailyTodoSeed(
      'todo-f3',
      'Pelajari satu konsep investasi',
      'Saham, reksa dana, atau crypto 15 menit',
      '📚',
      40,
    ),
    DailyTodoSeed(
      'todo-f4',
      'Hindari pembelian impulsif',
      'Tahan diri dari 1 keinginan hari ini',
      '🛑',
      60,
    ),
    DailyTodoSeed(
      'todo-f5',
      'Update net worth tracker',
      'Input data keuangan terkini kamu',
      '💰',
      100,
    ),
    DailyTodoSeed(
      'todo-f6',
      'Kurangi satu biaya langganan',
      'Cek aplikasi/langganan yang jarang dipakai',
      '✂️',
      80,
    ),
    DailyTodoSeed(
      'todo-f7',
      'Siapkan bekal makan siang',
      'Hemat pengeluaran makan hari ini',
      '🍱',
      70,
    ),
    DailyTodoSeed(
      'todo-f8',
      'Baca artikel finansial',
      'Tambah ilmu seputar perencanaan keuangan',
      '📖',
      40,
    ),
    DailyTodoSeed(
      'todo-f9',
      'Bayar tagihan lebih awal',
      'Hindari denda keterlambatan',
      '⚡',
      60,
    ),
    DailyTodoSeed(
      'todo-f10',
      'Pisahkan uang tabungan di awal',
      'Lakukan "pay yourself first"',
      '💸',
      90,
    ),
    DailyTodoSeed(
      'todo-f11',
      'Cek performa portofolio investasi',
      'Evaluasi alokasi dan return',
      '📈',
      70,
    ),
    DailyTodoSeed(
      'todo-f12',
      'Rencanakan pengeluaran akhir pekan',
      'Buat budget khusus agar tidak bocor',
      '🏖️',
      50,
    ),
    DailyTodoSeed(
      'todo-f13',
      'Sedekah atau donasi hari ini',
      'Sisihkan rezeki untuk yang membutuhkan',
      '🤲',
      50,
    ),
    DailyTodoSeed(
      'todo-f14',
      'Lakukan 24-hour rule',
      'Tunda beli barang non-esensial selama 24 jam',
      '⏳',
      80,
    ),
    DailyTodoSeed(
      'todo-f15',
      'Evaluasi tujuan keuangan',
      'Lihat lagi apakah targetmu masih relevan',
      '🎯',
      100,
    ),
  ];

  static int idrToXp(double idr) => (idr / xpToIdr).round();
  static int usdToXp(double usd) => idrToXp(usd * usdToIdr);
  static double xpToUsd(int financialXp) => financialXp * xpToIdr / usdToIdr;
  static double xpToIdrAmount(int financialXp) => financialXp * xpToIdr;

  static WealthRank getRankFromXp(int financialXp) =>
      getRankFromUsd(xpToUsd(financialXp));

  static WealthRank getRankFromUsd(double usd) {
    for (var i = ranks.length - 1; i >= 0; i--) {
      if (usd >= ranks[i].minUSD) return ranks[i];
    }
    return ranks[0];
  }

  static WealthRank getRankFromIdr(double idr) =>
      getRankFromUsd(idr / usdToIdr);

  static WealthRank? getNextRank(int financialXp) {
    final i = ranks.indexOf(getRankFromXp(financialXp)) + 1;
    return i < ranks.length ? ranks[i] : null;
  }

  static WealthRank? getNextRankFromUsd(double usd) {
    final i = ranks.indexOf(getRankFromUsd(usd)) + 1;
    return i < ranks.length ? ranks[i] : null;
  }

  static double getProgressToNextRank(int financialXp) =>
      getProgressFromUsd(xpToUsd(financialXp));

  static double getProgressFromUsd(double usd) {
    final current = getRankFromUsd(usd);
    final next = getNextRankFromUsd(usd);
    if (next == null) return 1.0;
    return ((usd - current.minUSD) / (next.minUSD - current.minUSD)).clamp(
      0.0,
      1.0,
    );
  }

  static double getUsdToNextRank(int financialXp) {
    final next = getNextRank(financialXp);
    if (next == null) return 0.0;
    return next.minUSD - xpToUsd(financialXp);
  }

  static String formatAmount(double usdAmount, CurrencyMode mode) =>
      mode == CurrencyMode.usd
      ? '\$${usdGroup(usdAmount)}'
      : 'Rp ${idrGroup(usdAmount * usdToIdr)}';

  static String formatAmountCompact(double usdAmount, CurrencyMode mode) {
    if (mode == CurrencyMode.usd) {
      if (usdAmount >= 1000000) return '\$${(usdAmount / 1000000).fixed(1)}M';
      if (usdAmount >= 1000) return '\$${(usdAmount / 1000).fixed(1)}K';
      return '\$${usdAmount.fixed(0)}';
    }
    final idr = usdAmount * usdToIdr;
    if (idr >= 1000000000) return 'Rp ${(idr / 1000000000).fixed(1)}M';
    if (idr >= 1000000) return 'Rp ${(idr / 1000000).fixed(0)}Jt';
    if (idr >= 1000) return 'Rp ${(idr / 1000).fixed(0)}Rb';
    return 'Rp ${idr.fixed(0)}';
  }

  static String formatNextTarget(int financialXp, CurrencyMode mode) {
    final n = getNextRank(financialXp);
    return n == null ? 'MAX RANK' : formatAmount(n.minUSD, mode);
  }
}
