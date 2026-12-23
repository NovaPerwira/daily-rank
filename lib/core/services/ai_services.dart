import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../model/models.dart';
import '../util/format.dart';
import '../util/json.dart';
import 'ai_quota.dart';
import 'local_stores.dart';
import 'prefs.dart';
import 'supa.dart';

class _ProxyUnavailable implements Exception {
  final String message;
  _ProxyUnavailable(this.message);
  @override
  String toString() => message;
}

/// Gemini / OpenRouter text+image completion, selected by AI_PROVIDER.
class AiClient {
  AiClient._();

  static String get provider {
    final p = Env.aiProvider.toLowerCase();
    return p.isEmpty ? 'gemini' : p;
  }

  /// Server first: the `ai-proxy` Edge Function holds the API key and enforces a per-user daily
  /// limit. The direct call (key inside the app) is only a debug-build fallback.
  static Future<String> complete(
    String prompt, {
    Uint8List? image,
    String? mimeType,
    bool reasoning = false,
  }) async {
    try {
      return await _viaProxy(prompt, image, mimeType);
    } on _ProxyUnavailable catch (e) {
      if (!kDebugMode) {
        throw StateError(
          'Layanan AI belum tersedia, coba lagi nanti (${e.message})',
        );
      }
      final hasKey = provider == 'openrouter'
          ? Env.openRouterApiKey.isNotEmpty
          : Env.geminiApiKey.isNotEmpty;
      if (!hasKey) throw StateError('Layanan AI belum tersedia (${e.message})');
      AiQuotaStore.reset();
      return provider == 'openrouter'
          ? _openRouter(prompt, image, mimeType, reasoning)
          : _gemini(prompt, image, mimeType);
    }
  }

  static Future<String> _viaProxy(
    String prompt,
    Uint8List? image,
    String? mimeType,
  ) async {
    final body = <String, dynamic>{
      'prompt': prompt,
      if (image != null && mimeType != null) 'image': base64Encode(image),
      if (image != null && mimeType != null) 'mimeType': mimeType,
    };
    final owner = AccountScope.user;
    FunctionResponse response;
    try {
      response = await Supa.client.functions.invoke('ai-proxy', body: body);
    } on FunctionException catch (e) {
      final msg = '${e.status} ${e.details ?? e.reasonPhrase ?? ''}';
      if (e.status == 429 || msg.contains('limit'))
        throw AiQuotaExceededException();
      if (e.status == 404 || msg.toLowerCase().contains('not found'))
        throw _ProxyUnavailable('ai-proxy belum di-deploy');
      throw _ProxyUnavailable(msg.length > 120 ? msg.substring(0, 120) : msg);
    } catch (e) {
      final msg = e.toString();
      if (msg.contains('429')) throw AiQuotaExceededException();
      throw _ProxyUnavailable(msg.length > 120 ? msg.substring(0, 120) : msg);
    }
    final data = response.data;
    final Map<String, dynamic> reply = data is Map
        ? Map<String, dynamic>.from(data)
        : (data is String ? (decodeJsonObject(data) ?? {}) : {});
    AiQuotaStore.update(owner, AiQuota.fromJson(reply.obj('quota')));
    final text = reply.str('text');
    if (text == null) throw StateError('AI tidak memberi jawaban');
    return text;
  }

  static Future<String> _gemini(
    String prompt,
    Uint8List? image,
    String? mimeType,
  ) async {
    final apiKey = Env.geminiApiKey;
    if (apiKey.isEmpty)
      throw StateError(
        'API Key Gemini tidak ditemukan di .env. Silakan tambahkan GEMINI_API_KEY Anda.',
      );
    final parts = <Map<String, dynamic>>[
      {'text': prompt},
      if (image != null && mimeType != null)
        {
          'inline_data': {'mime_type': mimeType, 'data': base64Encode(image)},
        },
    ];
    final res = await http
        .post(
          Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=$apiKey',
          ),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'contents': [
              {'role': 'user', 'parts': parts},
            ],
          }),
        )
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200)
      throw StateError('Gemini API Error: ${res.statusCode} - ${res.body}');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final cands = json['candidates'];
    if (cands is List && cands.isNotEmpty) {
      final ps = (cands.first['content']?['parts']) as List?;
      return ps?.map((p) => p['text']?.toString() ?? '').join() ?? '';
    }
    return '';
  }

  static Future<String> _openRouter(
    String prompt,
    Uint8List? image,
    String? mimeType,
    bool reasoning,
  ) async {
    final apiKey = Env.openRouterApiKey;
    if (apiKey.isEmpty)
      throw StateError(
        'API Key OpenRouter tidak ditemukan di .env. Silakan tambahkan OPENROUTER_API_KEY Anda.',
      );
    final Object content = (image != null && mimeType != null)
        ? [
            {'type': 'text', 'text': prompt},
            {
              'type': 'image_url',
              'image_url': {
                'url': 'data:$mimeType;base64,${base64Encode(image)}',
              },
            },
          ]
        : prompt;
    final payload = <String, dynamic>{
      'model': Env.openRouterModel,
      'messages': [
        {'role': 'user', 'content': content},
      ],
      if (reasoning) 'reasoning': {'enabled': true},
    };
    final res = await http
        .post(
          Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $apiKey',
            'HTTP-Referer': 'https://github.com/novap/life_rank',
            'X-Title': 'kavushion',
          },
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 90));
    if (res.statusCode != 200)
      throw StateError('OpenRouter API Error: ${res.statusCode} - ${res.body}');
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final choices = json['choices'];
    if (choices is List && choices.isNotEmpty)
      return choices.first['message']?['content']?.toString() ?? '';
    return '';
  }

  /// Strips ```json fences the model may add.
  static String cleanJson(String raw) {
    var text = raw.trim();
    if (text.startsWith('```json')) {
      text = text.substring(7);
    } else if (text.startsWith('```')) {
      text = text.substring(3);
    }
    if (text.endsWith('```')) text = text.substring(0, text.length - 3);
    return text.trim();
  }
}

/// AI-generated quests, financial todos, gacha rewards and bill bosses.
class AiQuestService {
  AiQuestService._();

  static Future<String> _ask(String prompt) async {
    final r = await AiClient.complete(prompt);
    if (r.isEmpty) throw StateError('Gagal mendapatkan response dari AI');
    return AiClient.cleanJson(r);
  }

  static Future<List<QuestModel>> generateQuests(
    String userId,
    String promptText, {
    String category = 'habit',
  }) async {
    final prompt =
        '''
You are an expert productivity and life-coach AI in an RPG-style habit tracker app.
The user wants to set personal quests/tasks for today with the following focus: "$promptText".
Generate 3 to 5 highly productive, non-repetitive, and actionable tasks tailored to their request.
Make the tasks specific and achievable today.
Assign XP rewards between 10 to 50 for each task based on its difficulty.
Output ONLY a valid JSON array with this exact structure, nothing else:
[
  {
    "title": "Task description here (e.g., Read 1 chapter of Flutter docs)",
    "xpReward": 30
  }
]
''';
    final text = await _ask(prompt);
    try {
      final list = jsonDecode(text) as List;
      return [
        for (final item in list)
          QuestModel(
            id: newId(),
            userId: userId,
            category: category,
            title: (item as Map)['title']?.toString() ?? 'Custom Task',
            xpReward: asDoubleOrNull(item['xpReward'])?.toInt() ?? 20,
            completed: false,
            date: Dates.today(),
          ),
      ];
    } catch (e) {
      throw StateError('Format JSON tidak sesuai: $e\nResponse: $text');
    }
  }

  static Future<List<FinancialTodo>> generateFinancialTodos(
    String userId,
    String promptText,
  ) async {
    final prompt =
        '''
You are an expert financial and life-coach AI in an RPG-style habit tracker app.
The user wants to set personal financial quests/tasks for today with the following focus: "$promptText".
Generate 3 to 5 highly productive, non-repetitive, and actionable financial tasks tailored to their request.
Make the tasks specific and achievable today (e.g. "Review monthly budget", "Save 50,000 IDR").
Assign points (XP rewards) between 10 to 50 for each task based on its difficulty.
Output ONLY a valid JSON array with this exact structure, nothing else:
[
  {
    "title": "Task title here (max 5 words)",
    "description": "Short description of the task",
    "points": 30,
    "icon": "💰"
  }
]
''';
    final text = await _ask(prompt);
    try {
      final list = jsonDecode(text) as List;
      return [
        for (final item in list)
          FinancialTodo(
            id: newId(),
            userId: userId,
            title: (item as Map)['title']?.toString() ?? 'Custom Task',
            desc: item['description']?.toString() ?? '',
            icon: item['icon']?.toString() ?? '🎯',
            points: asDoubleOrNull(item['points'])?.toInt() ?? 20,
            isCustom: true,
            todoDate: Dates.today(),
          ),
      ];
    } catch (e) {
      throw StateError('Format JSON tidak sesuai: $e\nResponse: $text');
    }
  }

  /// Turns a monthly bill into an RPG boss (name, icon, taunt).
  static Future<Map<String, String>> generateBossProfile(
    String billName,
    double amount,
  ) async {
    final prompt =
        '''
You are a creative writer for an RPG-style habit tracker app.
The user has a monthly expense (bill) named "$billName" with the amount of $amount.
Transform this mundane monthly bill into a threatening RPG monster/boss.
Give the boss an epic name (e.g. if the bill is "Listrik", name it "The Voltage Vampire" or "Lord Electrus").
Choose a single suitable emoji for the boss (e.g. ⚡, 🧛, 👹).
Write a short taunt or threat (1 sentence) from the boss.

Output ONLY a valid JSON object with this exact structure, nothing else:
{
  "bossName": "Epic Boss Name",
  "bossIcon": "🧛",
  "bossTaunt": "Short threat message!"
}
''';
    final text = await _ask(prompt);
    try {
      final o = jsonDecode(text) as Map;
      return {
        'bossName': o['bossName']?.toString() ?? 'Unknown Entity',
        'bossIcon': o['bossIcon']?.toString() ?? '👾',
        'bossTaunt': o['bossTaunt']?.toString() ?? 'Pay me or else!',
      };
    } catch (e) {
      throw StateError('Format JSON tidak sesuai: $e\nResponse: $text');
    }
  }
}
