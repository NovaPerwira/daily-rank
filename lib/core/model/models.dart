import '../util/format.dart';
import '../util/json.dart';
import 'receipt_models.dart';

export 'pocket_category.dart';
export 'receipt_models.dart';

class QuestModel {
  final String id;
  final String userId;
  final String category;
  final String title;
  final int xpReward;
  final bool completed;
  final DateTime date;

  const QuestModel({
    required this.id,
    required this.userId,
    required this.category,
    required this.title,
    required this.xpReward,
    this.completed = false,
    required this.date,
  });

  Json toJson({bool includeId = true}) => {
        if (includeId) 'id': id,
        'user_id': userId,
        'category': category,
        'title': title,
        'xp_reward': xpReward,
        'completed': completed,
        'date': Dates.iso(date),
      };

  factory QuestModel.fromJson(Json j) => QuestModel(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        category: j.str('category') ?? '',
        title: j.str('title') ?? '',
        xpReward: j.int_('xp_reward') ?? 0,
        completed: j.bool_('completed') ?? false,
        date: Dates.parseDate(j.str('date')) ?? Dates.today(),
      );
}

class AchievementModel {
  final String id;
  final String userId;
  final String title;
  final String? description;
  final int xpReward;
  final DateTime unlockedAt;

  const AchievementModel({
    required this.id,
    required this.userId,
    required this.title,
    required this.description,
    required this.xpReward,
    required this.unlockedAt,
  });

  factory AchievementModel.fromJson(Json j) => AchievementModel(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        title: j.str('title') ?? '',
        description: j.str('description'),
        xpReward: j.int_('xp_reward') ?? 0,
        unlockedAt: Dates.parseDateTime(j.str('unlocked_at')) ?? DateTime.now(),
      );
}

class TransactionModel {
  final String id;
  final String userId;

  /// 'income', 'expense', 'saving', 'investment'
  final String type;
  final double amount;
  final String? category;
  final DateTime date;

  /// For income: 'fixed' (gaji tetap) or 'side' (sampingan).
  final String? incomeType;

  /// What the money was for / where it came from.
  final String? note;

  const TransactionModel({
    required this.id,
    required this.userId,
    required this.type,
    required this.amount,
    required this.category,
    required this.date,
    this.incomeType,
    this.note,
  });

  Json toJson() => {
        'user_id': userId,
        'type': type,
        'amount': amount.round(), // BIGINT in DB
        'category': category,
        'date': Dates.iso(date),
        if (incomeType != null) 'income_type': incomeType,
        'note': note,
      };

  /// Used for UPDATE (no user_id, all editable fields).
  Json toUpdateJson() => {
        'type': type,
        'amount': amount.round(),
        'category': category,
        'date': Dates.iso(date),
        'income_type': incomeType,
        'note': note,
      };

  ReceiptGroupData? get receiptData => ReceiptGroupData.tryParse(note);
  bool get isReceiptGroup => receiptData != null;
  String? get receiptMerchant => receiptData?.merchant;

  String get displayNote {
    final data = receiptData;
    if (data != null) return '${data.merchant} (${data.items.length} item)';
    return note ?? '';
  }

  TransactionModel copyWith({
    String? id,
    String? userId,
    String? type,
    double? amount,
    String? category,
    DateTime? date,
    String? incomeType,
    String? note,
  }) =>
      TransactionModel(
        id: id ?? this.id,
        userId: userId ?? this.userId,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        category: category ?? this.category,
        date: date ?? this.date,
        incomeType: incomeType ?? this.incomeType,
        note: note ?? this.note,
      );

  factory TransactionModel.fromJson(Json j) {
    final rawCategory = j.str('category');
    var category = rawCategory;
    var note = j.str('note');
    // Legacy rows stored "Category — Note" in the category column.
    if ((note == null || note.trim().isEmpty) && rawCategory != null && rawCategory.contains(' — ')) {
      final parts = rawCategory.split(' — ');
      category = parts[0].trim();
      note = parts.sublist(1).join(' — ').trim();
    }
    return TransactionModel(
      id: j.str('id') ?? '',
      userId: j.str('user_id') ?? '',
      type: j.str('type') ?? '',
      amount: j.dbl('amount') ?? 0.0,
      category: category,
      date: Dates.parseDate(j.str('date')) ?? Dates.today(),
      incomeType: j.str('income_type'),
      note: note,
    );
  }
}

class CareerEntry {
  final String id;
  final String userId;

  /// 'skill', 'project', 'experience', 'network'
  final String type;
  final String title;
  final int xpEarned;
  final DateTime addedAt;
  const CareerEntry({required this.id, required this.userId, required this.type, required this.title, required this.xpEarned, required this.addedAt});

  Json toJson() => {'user_id': userId, 'type': type, 'title': title, 'xp_earned': xpEarned};

  factory CareerEntry.fromJson(Json j) => CareerEntry(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        type: j.str('type') ?? '',
        title: j.str('title') ?? '',
        xpEarned: j.int_('xp_earned') ?? 0,
        addedAt: Dates.parseDateTime(j.str('added_at')) ?? DateTime.now(),
      );
}

class KnowledgeEntry {
  final String id;
  final String userId;

  /// 'book', 'online course', 'certificate', 'research paper'
  final String type;
  final String title;
  final int xpEarned;
  final DateTime addedAt;
  const KnowledgeEntry({required this.id, required this.userId, required this.type, required this.title, required this.xpEarned, required this.addedAt});

  Json toJson() => {'user_id': userId, 'type': type, 'title': title, 'xp_earned': xpEarned};

  factory KnowledgeEntry.fromJson(Json j) => KnowledgeEntry(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        type: j.str('type') ?? '',
        title: j.str('title') ?? '',
        xpEarned: j.int_('xp_earned') ?? 0,
        addedAt: Dates.parseDateTime(j.str('added_at')) ?? DateTime.now(),
      );
}

class HealthEntry {
  final String id;
  final String userId;

  /// 'workout', 'weight', 'streak'
  final String type;
  final String? note;
  final double? value;
  final int xpEarned;
  final DateTime date;
  const HealthEntry({required this.id, required this.userId, required this.type, this.note, this.value, required this.xpEarned, required this.date});

  Json toJson() => {
        'user_id': userId,
        'type': type,
        'note': note,
        'value': value,
        'xp_earned': xpEarned,
        'date': Dates.iso(date),
      };

  factory HealthEntry.fromJson(Json j) => HealthEntry(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        type: j.str('type') ?? '',
        note: j.str('note'),
        value: j.dbl('value'),
        xpEarned: j.int_('xp_earned') ?? 0,
        date: Dates.parseDate(j.str('date')) ?? Dates.today(),
      );
}

class NetWorthEntry {
  final String id;
  final String userId;
  final double amountIdr;
  final String? label;

  /// 'manual' or 'auto'
  final String source;
  final String wealthRank;
  final DateTime recordedAt;

  const NetWorthEntry({
    required this.id,
    required this.userId,
    required this.amountIdr,
    this.label,
    this.source = 'manual',
    required this.wealthRank,
    required this.recordedAt,
  });

  /// INSERT payload — no id so Supabase uses gen_random_uuid().
  Json toJson() => {
        'user_id': userId,
        'amount_idr': amountIdr.round(),
        'label': label,
        'source': source,
        'wealth_rank': wealthRank,
      };

  factory NetWorthEntry.fromJson(Json j) => NetWorthEntry(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        amountIdr: j.dbl('amount_idr') ?? 0.0,
        label: j.str('label'),
        source: j.str('source') ?? 'manual',
        wealthRank: j.str('wealth_rank') ?? 'Beginner',
        recordedAt: Dates.parseDateTime(j.str('recorded_at')) ?? DateTime.now(),
      );
}

class FinancialTodo {
  final String id;
  final String userId;
  final String title;
  final String desc;
  final String icon;
  final int points;
  final bool completed;
  final bool isCustom;
  final String? presetId;
  final DateTime? todoDate;

  const FinancialTodo({
    required this.id,
    required this.userId,
    required this.title,
    required this.desc,
    required this.icon,
    required this.points,
    this.completed = false,
    this.isCustom = false,
    this.presetId,
    this.todoDate,
  });

  Json toJson() => {
        'id': id,
        'user_id': userId,
        'title': title,
        'description': desc,
        'icon': icon,
        'points': points,
        'completed': completed,
        'todo_type': isCustom ? 'custom' : 'preset',
        'preset_id': presetId,
        'todo_date': todoDate == null ? null : Dates.iso(todoDate!),
      };

  factory FinancialTodo.fromJson(Json j) {
    final type = j.str('todo_type') ?? 'custom';
    return FinancialTodo(
      id: j.str('id') ?? '',
      userId: j.str('user_id') ?? '',
      title: j.str('title') ?? '',
      desc: j.str('description') ?? '',
      icon: j.str('icon') ?? '🎯',
      points: j.int_('points') ?? 50,
      completed: j.bool_('completed') ?? false,
      isCustom: type == 'custom',
      presetId: j.str('preset_id'),
      todoDate: Dates.parseDate(j.str('todo_date')),
    );
  }
}

class UserProfile {
  final String id;
  final String userId;
  final String username;
  final String? avatarUrl;
  final DateTime createdAt;
  const UserProfile({required this.id, required this.userId, required this.username, this.avatarUrl, required this.createdAt});

  factory UserProfile.fromJson(Json j) => UserProfile(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        username: j.str('username') ?? '',
        avatarUrl: j.str('avatar_url'),
        createdAt: Dates.parseDateTime(j.str('created_at')) ?? DateTime.now(),
      );
}

class UserStats {
  final String id;
  final String userId;
  final int financialXp;
  final int careerXp;
  final int habitXp;
  final int knowledgeXp;
  final int healthXp;

  const UserStats({
    required this.id,
    required this.userId,
    this.financialXp = 0,
    this.careerXp = 0,
    this.habitXp = 0,
    this.knowledgeXp = 0,
    this.healthXp = 0,
  });

  /// XP that counts toward the rank: money, money habits and financial learning. Career and health
  /// are side stats and don't move the financial-freedom ladder.
  int get totalXp => financialXp + habitXp + knowledgeXp;

  factory UserStats.fromJson(Json j) => UserStats(
        id: j.str('id') ?? '',
        userId: j.str('user_id') ?? '',
        financialXp: j.int_('financial_xp') ?? 0,
        careerXp: j.int_('career_xp') ?? 0,
        habitXp: j.int_('habit_xp') ?? 0,
        knowledgeXp: j.int_('knowledge_xp') ?? 0,
        healthXp: j.int_('health_xp') ?? 0,
      );
}

/// A monthly bill presented as an RPG boss.
class FixedBill {
  final String id;
  final String name;
  final double amount;
  final DateTime dueDate;

  /// 'pending', 'defeated', 'overdue'
  final String status;
  final String? bossName;
  final String? bossIcon;
  final String? bossTaunt;

  const FixedBill({
    required this.id,
    required this.name,
    required this.amount,
    required this.dueDate,
    this.status = 'pending',
    this.bossName,
    this.bossIcon,
    this.bossTaunt,
  });

  FixedBill copyWith({String? status, String? bossName, String? bossIcon, String? bossTaunt}) => FixedBill(
        id: id,
        name: name,
        amount: amount,
        dueDate: dueDate,
        status: status ?? this.status,
        bossName: bossName ?? this.bossName,
        bossIcon: bossIcon ?? this.bossIcon,
        bossTaunt: bossTaunt ?? this.bossTaunt,
      );
}
