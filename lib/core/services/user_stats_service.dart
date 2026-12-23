import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../demo/demo.dart';
import '../model/models.dart';
import '../util/format.dart';
import '../util/json.dart';
import 'supa.dart';

/// Supabase tables + RPCs for profile, stats, transactions, todos and achievements.
class UserStatsService {
  UserStatsService._();

  static SupabaseClient get _client => Supa.client;

  /// Rows per request (PostgREST's default max).
  static const int _transactionPage = 1000;

  /// Safety cap on the history loaded into memory.
  static const int transactionLimit = 20000;

  // ── Profile ─────────────────────────────────────────────────────────────
  static Future<UserProfile?> getProfile(String userId) async {
    try {
      final rows = await _client
          .from('profiles')
          .select()
          .eq('user_id', userId);
      final list = jsonObjects(rows);
      return list.isEmpty ? null : UserProfile.fromJson(list.first);
    } catch (e) {
      debugPrint('Error getting profile: $e');
      return null;
    }
  }

  static Future<void> createProfile(String userId, String username) async {
    try {
      await _client
          .from('profiles')
          .upsert(
            {'user_id': userId, 'username': username},
            onConflict: 'user_id',
            ignoreDuplicates: true,
          );
    } catch (e) {
      debugPrint('createProfile error (may already exist): $e');
    }
  }

  static Future<void> updateUsername(String userId, String username) async {
    await _client
        .from('profiles')
        .update({'username': username})
        .eq('user_id', userId);
  }

  /// Uploads a JPEG avatar to the public "avatars" bucket and stores its URL.
  static Future<String?> uploadAvatar(
    String userId,
    Uint8List jpegBytes,
  ) async {
    try {
      final path = 'avatars/$userId.jpg';
      final bucket = _client.storage.from('avatars');
      await bucket.uploadBinary(
        path,
        jpegBytes,
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
      );
      final url = bucket.getPublicUrl(path);
      await _client
          .from('profiles')
          .update({'avatar_url': url})
          .eq('user_id', userId);
      return url;
    } catch (e) {
      debugPrint('Error uploading avatar: $e');
      return null;
    }
  }

  // ── User stats ──────────────────────────────────────────────────────────
  static Future<UserStats?> getUserStats(String userId) async {
    try {
      final rows = await _client
          .from('user_stats')
          .select()
          .eq('user_id', userId);
      final list = jsonObjects(rows);
      return list.isEmpty ? null : UserStats.fromJson(list.first);
    } catch (e) {
      debugPrint('Error getting user stats: $e');
      return null;
    }
  }

  static Future<void> createUserStats(String userId) async {
    try {
      await _client
          .from('user_stats')
          .upsert(
            {
              'user_id': userId,
              'financial_xp': 0,
              'career_xp': 0,
              'habit_xp': 0,
              'knowledge_xp': 0,
              'health_xp': 0,
            },
            onConflict: 'user_id',
            ignoreDuplicates: true,
          );
    } catch (e) {
      debugPrint('createUserStats error (may already exist): $e');
    }
  }

  static Future<UserStats?> updateCategoryXp(
    String userId,
    String category,
    int xpToAdd,
  ) async {
    try {
      final current = await getUserStats(userId);
      if (current == null) return null;
      final (String, int)? column = switch (category) {
        'financial' => ('financial_xp', current.financialXp),
        'career' => ('career_xp', current.careerXp),
        'habit' => ('habit_xp', current.habitXp),
        'knowledge' => ('knowledge_xp', current.knowledgeXp),
        'health' => ('health_xp', current.healthXp),
        _ => null,
      };
      final update = <String, dynamic>{
        'updated_at': DateTime.now().toUtc().toIso8601String(),
        if (column != null) column.$1: column.$2 + xpToAdd,
      };
      final row = await _client
          .from('user_stats')
          .update(update)
          .eq('user_id', userId)
          .select()
          .single();
      return UserStats.fromJson(Map<String, dynamic>.from(row));
    } catch (e) {
      debugPrint('Error updating XP: $e');
      return null;
    }
  }

  // ── Transactions ────────────────────────────────────────────────────────
  /// Every transaction of the account (newest first), or an error the screen can show with a retry
  /// (an empty list means the account really is empty). Pages through all rows.
  static Future<List<TransactionModel>> fetchTransactions(String userId) async {
    if (kDemo) return demoTransactions();
    final all = <TransactionModel>[];
    while (all.length < transactionLimit) {
      final from = all.length;
      final rows = await _client
          .from('transactions')
          .select()
          .eq('user_id', userId)
          .order('date', ascending: false)
          .order('id', ascending: true)
          .range(from, from + _transactionPage - 1);
      final page = jsonObjects(rows).map(TransactionModel.fromJson).toList();
      all.addAll(page);
      if (page.length < _transactionPage) break;
    }
    return all;
  }

  static Future<List<TransactionModel>> getTransactions(String userId) async {
    try {
      return await fetchTransactions(userId);
    } catch (e) {
      debugPrint('Error getting transactions: $e');
      return [];
    }
  }

  static Future<void> addTransaction(TransactionModel tx) async {
    await _client.from('transactions').insert(tx.toJson());
  }

  static Future<void> deleteTransaction(String txId) async {
    await _client.from('transactions').delete().eq('id', txId);
  }

  static Future<void> updateTransaction(TransactionModel tx) async {
    await _client
        .from('transactions')
        .update(tx.toUpdateJson())
        .eq('id', tx.id);
  }

  /// {month, amount} saving+investment totals for the last 6 months (oldest first).
  static List<(DateTime, double)> getMonthlySavingsHistory(
    List<TransactionModel> txs,
  ) {
    final now = Dates.today();
    return [
      for (var i = 5; i >= 0; i--)
        () {
          final month = DateTime(now.year, now.month - i, 1);
          final sum = txs
              .where(
                (t) =>
                    (t.type == 'saving' || t.type == 'investment') &&
                    t.date.month == month.month &&
                    t.date.year == month.year,
              )
              .fold(0.0, (a, t) => a + t.amount);
          return (month, sum);
        }(),
    ];
  }

  /// Day numbers of this month with at least one transaction.
  static Set<int> getMonthlyActiveDays(List<TransactionModel> txs) {
    final now = Dates.today();
    return txs
        .where((t) => t.date.month == now.month && t.date.year == now.year)
        .map((t) => t.date.day)
        .toSet();
  }

  static Future<void> unlockAchievement(
    String userId,
    String title,
    String description,
    int xpReward,
  ) async {
    await _client.from('achievements').insert({
      'user_id': userId,
      'title': title,
      'description': description,
      'xp_reward': xpReward,
    });
  }

  // ── Financial todos ─────────────────────────────────────────────────────
  static Future<List<FinancialTodo>> getTodayFinancialTodos(
    String userId,
  ) async {
    try {
      await _client.rpc(
        'seed_daily_financial_todos',
        params: {'p_user_id': userId},
      );
      final today = Dates.iso(Dates.today());
      final rows = await _client
          .from('financial_todos')
          .select()
          .eq('user_id', userId)
          .or('todo_date.eq.$today,todo_type.eq.custom')
          .order('completed', ascending: true)
          .order('created_at', ascending: false);
      return jsonObjects(rows).map(FinancialTodo.fromJson).toList();
    } catch (e) {
      debugPrint('Error getting financial todos: $e');
      return [];
    }
  }

  static Future<void> completeFinancialTodo(String todoId) async {
    await _client
        .from('financial_todos')
        .update({
          'completed': true,
          'completed_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', todoId);
  }

  static Json _customTodoRow(FinancialTodo todo) {
    // Supabase generates id/updated_at; custom todos have no date.
    final json = todo.toJson();
    json.remove('id');
    json.remove('todo_date');
    return json;
  }

  static Future<void> addCustomFinancialTodo(FinancialTodo todo) async {
    await _client.from('financial_todos').insert(_customTodoRow(todo));
  }

  static Future<void> deleteFinancialTodo(String todoId) async {
    await _client.from('financial_todos').delete().eq('id', todoId);
  }

  static Future<void> addCustomFinancialTodos(List<FinancialTodo> todos) async {
    await _client
        .from('financial_todos')
        .insert(todos.map(_customTodoRow).toList());
  }
}
