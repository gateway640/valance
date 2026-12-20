import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/layout/sheet_layout.dart';
import '../domain/question_paper_models.dart';
import 'openrouter_http.dart';

typedef OpenRouterPostFn = Future<OpenRouterHttpResponse> Function({
  required Uri url,
  required Map<String, String> headers,
  required String body,
  Duration timeout,
});

typedef OpenRouterGetFn = Future<OpenRouterHttpResponse> Function({
  required Uri url,
  required Map<String, String> headers,
  Duration timeout,
});

class OpenRouterConfig {
  const OpenRouterConfig({
    required this.apiKey,
    required this.model,
  });

  final String apiKey;
  final String model;

  bool get isConfigured =>
      apiKey.trim().isNotEmpty && model.trim().isNotEmpty;

  String get maskedApiKey {
    final k = apiKey.trim();
    if (k.length <= 12) {
      return k.isEmpty ? 'Not set' : '••••${k.substring(k.length - 4)}';
    }
    return '${k.substring(0, 10)}••••${k.substring(k.length - 4)}';
  }
}

class OpenRouterKeyQuota {
  const OpenRouterKeyQuota({
    required this.isFreeTier,
    required this.freeDailyUsed,
    required this.freeDailyLimit,
    required this.freeDailyRemaining,
    required this.limitRemainingUsd,
  });

  final bool isFreeTier;
  final int freeDailyUsed;
  final int freeDailyLimit;
  final int freeDailyRemaining;
  final double? limitRemainingUsd;

  String get summaryLabel {
    if (isFreeTier && freeDailyLimit > 0) {
      return 'Free tier • $freeDailyRemaining/$freeDailyLimit req left today';
    }
    if (limitRemainingUsd != null) {
      return 'Credits • \$${limitRemainingUsd!.toStringAsFixed(2)} remaining';
    }
    return 'OpenRouter key verified';
  }

  factory OpenRouterKeyQuota.fromAuthKeyJson(Map<String, dynamic> root) {
    final data = (root['data'] is Map<String, dynamic>)
        ? root['data'] as Map<String, dynamic>
        : root;
    final freeDaily = data['free_model_daily_requests'];
    var used = 0;
    var limit = 0;
    var remaining = 0;
    if (freeDaily is Map<String, dynamic>) {
      used = (freeDaily['used'] as num?)?.toInt() ?? 0;
      limit = (freeDaily['limit'] as num?)?.toInt() ?? 0;
      remaining = (freeDaily['remaining'] as num?)?.toInt() ?? 0;
    }
    return OpenRouterKeyQuota(
      isFreeTier: (data['is_free_tier'] as bool?) ?? true,
      freeDailyUsed: used,
      freeDailyLimit: limit,
      freeDailyRemaining: remaining,
      limitRemainingUsd: (data['limit_remaining'] as num?)?.toDouble(),
    );
  }
}

class OpenRouterSettingsService {
  OpenRouterSettingsService._();

  static const String endpointUrl =
      'https://openrouter.ai/api/v1/chat/completions';
  static const String authKeyUrl = 'https://openrouter.ai/api/v1/auth/key';

  /// Optional compile-time override via `--dart-define=OPENROUTER_API_KEY=...`.
  /// Never commit a literal API key in source control; users configure their
  /// key directly in Settings (persisted locally via SharedPreferences).
  static const String defaultApiKey =
      String.fromEnvironment('OPENROUTER_API_KEY');
  static const String defaultModel = 'nvidia/nemotron-3.5-lightning:free';

  static const List<({String id, String label})> recommendedFreeModels = [
    (
      id: 'nvidia/nemotron-3.5-lightning:free',
      label: 'NVIDIA Nemotron 3.5 Lightning (Free)',
    ),
    (
      id: 'nvidia/nemotron-3.5-super-vl:free',
      label: 'NVIDIA Nemotron 3.5 Super VL (Free)',
    ),
    (
      id: 'google/gemma-4-31b-it:free',
      label: 'Google Gemma 4 31B (Free)',
    ),
    (
      id: 'nvidia/nemotron-3-ultra-550b-a55b:free',
      label: 'NVIDIA Nemotron 3 Ultra (Free)',
    ),
  ];

  static const _kApiKeyPref = 'openrouter_api_key_v1';
  static const _kModelPref = 'openrouter_model_v1';

  static Future<OpenRouterConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    final key = prefs.getString(_kApiKeyPref);
    final model = prefs.getString(_kModelPref);
    return OpenRouterConfig(
      apiKey: (key == null || key.trim().isEmpty) ? defaultApiKey : key.trim(),
      model: (model == null || model.trim().isEmpty)
          ? defaultModel
          : model.trim(),
    );
  }

  static Future<void> save({
    required String apiKey,
    required String model,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final cleanedKey = apiKey.trim();
    final cleanedModel =
        model.trim().isEmpty ? defaultModel : model.trim();
    if (cleanedKey.isEmpty) {
      await prefs.remove(_kApiKeyPref);
    } else {
      await prefs.setString(_kApiKeyPref, cleanedKey);
    }
    await prefs.setString(_kModelPref, cleanedModel);
  }

  static Future<void> resetDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kApiKeyPref);
    await prefs.remove(_kModelPref);
  }
}

class OpenRouterException implements Exception {
  OpenRouterException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class OpenRouterService {
  OpenRouterService({
    OpenRouterPostFn? postFn,
    OpenRouterGetFn? getFn,
  })  : _postFn = postFn ?? OpenRouterHttp.postJson,
        _getFn = getFn ?? OpenRouterHttp.getJson;

  final OpenRouterPostFn _postFn;
  final OpenRouterGetFn _getFn;

  /// Fetches remaining OpenRouter free-tier daily requests or key credit status.
  Future<OpenRouterKeyQuota> fetchKeyQuota({required String apiKey}) async {
    if (apiKey.trim().isEmpty) {
      throw OpenRouterException(
        'OpenRouter API key and model must be configured in Settings.',
      );
    }
    final resp = await _getFn(
      url: Uri.parse(OpenRouterSettingsService.authKeyUrl),
      headers: {
        'Authorization': 'Bearer ${apiKey.trim()}',
      },
    );
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) {
        return OpenRouterKeyQuota.fromAuthKeyJson(decoded);
      }
    }
    throw OpenRouterException(
      _extractErrorMessage(resp),
      statusCode: resp.statusCode,
    );
  }

  /// Verifies connectivity & model compatibility against OpenRouter.
  Future<String> testConnection({required OpenRouterConfig config}) async {
    final payload = {
      'model': config.model,
      'reasoning': {'enabled': false},
      'max_tokens': 32,
      'temperature': 0.0,
      'messages': [
        {'role': 'user', 'content': 'Reply with the single word: READY'},
      ],
    };

    final resp = await _postWithRetry(config: config, payload: payload);
    final text = _extractAssistantText(resp);
    if (text.trim().isEmpty) {
      throw OpenRouterException(
        'Connected to OpenRouter, but model returned an empty reply.',
      );
    }
    return text.trim();
  }

  /// Stage 1 AI Blueprint Planner: refines concepts & question archetypes when a
  /// custom syllabus prompt is provided so all parallel sub-agents follow one plan.
  Future<List<PlannedQuestionSlot>> refineBlueprintWithAi({
    required OpenRouterConfig config,
    required List<PlannedQuestionSlot> seedSlots,
    required String syllabusFocus,
    required String difficultyProfile,
  }) async {
    if (seedSlots.isEmpty) return seedSlots;
    final slotSpecs = [
      for (final s in seedSlots)
        '${s.number}|${s.section}|${s.difficulty}',
    ].join('\n');

    const systemPrompt = '''
You are an AP/TS EAMCET Exam Blueprint Architect.
Given question slots (number|section|difficulty) and syllabus topics, assign EACH question a distinct, non-overlapping chapter, sub-concept, and question archetype ("Numerical", "Conceptual", "Formula Application", "Analytical", "Statement Check", or "Comparative").
Return ONLY a JSON array of objects:
[{"number": 1, "chapter": "...", "concept": "...", "archetype": "..."}]
''';

    final userPrompt = '''
Syllabus / Topics focus: ${syllabusFocus.trim()}
Difficulty profile: $difficultyProfile
Assign unique sub-concepts for EVERY slot below without repetition:
$slotSpecs
''';

    final payload = <String, dynamic>{
      'model': config.model,
      'max_tokens': 3800,
      'temperature': 0.3,
      'reasoning': {'enabled': false},
      'messages': [
        {'role': 'system', 'content': systemPrompt.trim()},
        {'role': 'user', 'content': userPrompt.trim()},
      ],
    };

    final jsonBody = await _postWithRetry(config: config, payload: payload);
    final rawText = _extractAssistantText(jsonBody);
    final cleaned = _extractJsonPayload(rawText);
    if (cleaned == null) return seedSlots;

    final decoded = jsonDecode(cleaned);
    final list = decoded is List
        ? decoded
        : (decoded is Map<String, dynamic>
            ? (decoded['slots'] ?? decoded['blueprint'] ?? decoded['questions'] ?? const [])
            : const []);
    if (list is! List) return seedSlots;

    final byNum = <int, Map<String, dynamic>>{};
    for (final entry in list) {
      if (entry is Map) {
        final m = Map<String, dynamic>.from(entry);
        final n = (m['number'] as num?)?.toInt();
        if (n != null) byNum[n] = m;
      }
    }

    return [
      for (final s in seedSlots)
        if (byNum.containsKey(s.number))
          s.copyWith(
            chapter: _cleanInlineString(
              (byNum[s.number]!['chapter'] ?? s.chapter).toString(),
            ),
            concept: _cleanInlineString(
              (byNum[s.number]!['concept'] ?? s.concept).toString(),
            ),
            archetype: _cleanInlineString(
              (byNum[s.number]!['archetype'] ?? s.archetype).toString(),
            ),
          )
        else
          s,
    ];
  }

  /// Generates MCQs strictly pinned to a worker's assigned blueprint [slots].
  /// Used both by Parallel Pods (e.g. 6–8 slots/worker) and 1-Agent-Per-Question (1 slot/worker).
  Future<List<McqQuestionItem>> generateForPlannedSlots({
    required OpenRouterConfig config,
    required List<PlannedQuestionSlot> slots,
    String syllabusFocus = '',
    bool deepVerification = false,
  }) async {
    if (slots.isEmpty) return const [];
    if (!config.isConfigured) {
      throw OpenRouterException(
        'OpenRouter API key and model must be configured in Settings.',
      );
    }

    const systemPrompt = '''
You are an AP/TS EAMCET Sub-Agent generating exam-grade 4-option MCQs for your assigned numbered concept slots ONLY.
STRICT RULES:
1. Generate EXACTLY ONE MCQ per assigned slot number in order.
2. Return ONLY a raw JSON array of objects (no markdown fences, no commentary).
3. Keep keys in exact order for each item:
   {"number": 1, "topic": "...", "difficulty": "Easy"|"Medium"|"Hard", "archetype": "...", "question": "...", "explanation": "concise calculation verifying exact numeric/conceptual result", "options": ["...", "...", "...", "..."], "correctAnswerText": "exact copy of the 1 correct option string", "correctLetter": "A"|"B"|"C"|"D"}
4. Compute the explanation first and verify that correctAnswerText matches ONE item in options[] identically.
5. Put NO "A)", "(B)", "1." prefixes inside options[] or correctAnswerText.
6. Use clean plain math text/Unicode (^2, m/s^2, alpha, beta, theta, pi, ohm, H2O, CO2, ->) with zero raw LaTeX delimiters (\$).
''';

    final slotLines = [
      for (final s in slots)
        '- Q${s.number} [${s.section} | ${s.difficulty} | ${s.archetype}] Chapter: "${s.chapter}" -> Specific concept: "${s.concept}"',
    ].join('\n');

    final userPrompt = StringBuffer()
      ..writeln('Assigned question slots (${slots.length} total):')
      ..writeln(slotLines);
    if (syllabusFocus.trim().isNotEmpty) {
      userPrompt.writeln('Overall paper scope: ${syllabusFocus.trim()}');
    }
    userPrompt.writeln(
      'Return the JSON array with "number" matching each assigned Q# above.',
    );

    final estimatedTokens = slots.length == 1
        ? (deepVerification ? 4096 : 900)
        : (deepVerification ? 9000 : (slots.length * 420).clamp(2000, 4800));

    final payload = <String, dynamic>{
      'model': config.model,
      'max_tokens': estimatedTokens,
      'temperature': 0.25,
      'reasoning': deepVerification
          ? {'effort': 'low'}
          : {'enabled': false},
      'messages': [
        {'role': 'system', 'content': systemPrompt.trim()},
        {'role': 'user', 'content': userPrompt.toString().trim()},
      ],
    };

    final jsonBody = await _postWithRetry(
      config: config,
      payload: payload,
      timeout: Duration(seconds: deepVerification ? 150 : 90),
    );
    final rawText = _extractAssistantText(jsonBody);
    final parsed = parsePlannedSlotsResponse(
      rawText: rawText,
      assignedSlots: slots,
    );
    if (parsed.isEmpty) {
      throw OpenRouterException(
        'AI worker returned no valid MCQs for Q${slots.first.number}–Q${slots.last.number}.',
      );
    }
    return parsed;
  }

  /// Legacy sequential helper kept compatible while supporting planned batches.
  Future<List<McqQuestionItem>> generateMcqBatch({
    required OpenRouterConfig config,
    required String sectionName,
    required int count,
    required int startNumber,
    required String difficulty,
    String syllabusFocus = '',
    List<String> avoidQuestionStems = const [],
    bool deepVerification = false,
  }) async {
    if (count <= 0) return const [];
    final syntheticSlots = [
      for (var i = 0; i < count; i++)
        PlannedQuestionSlot(
          number: startNumber + i,
          section: sectionName,
          chapter: sectionName,
          concept: syllabusFocus.trim().isEmpty
              ? '$sectionName core EAMCET concept #${startNumber + i}'
              : syllabusFocus.trim(),
          difficulty: difficulty,
          archetype: i.isEven ? 'Numerical' : 'Conceptual',
        ),
    ];

    final avoidNote = avoidQuestionStems.isEmpty
        ? syllabusFocus
        : '$syllabusFocus (Avoid repeating: ${avoidQuestionStems.take(8).join("; ")})';
    return generateForPlannedSlots(
      config: config,
      slots: syntheticSlots,
      syllabusFocus: avoidNote,
      deepVerification: deepVerification,
    );
  }

  /// Generates 1 fresh replacement question in the same section/topic.
  Future<McqQuestionItem> regenerateSingleQuestion({
    required OpenRouterConfig config,
    required McqQuestionItem existing,
    required String difficulty,
    PlannedQuestionSlot? plannedSlot,
    String customInstruction = '',
    bool deepVerification = false,
  }) async {
    final slot = plannedSlot ??
        PlannedQuestionSlot(
          number: existing.number,
          section: existing.section,
          chapter: existing.topic,
          concept: existing.topic,
          difficulty: difficulty,
          archetype: existing.archetype.isEmpty ? 'Analytical' : existing.archetype,
        );

    final batch = await generateForPlannedSlots(
      config: config,
      slots: [slot],
      syllabusFocus: [
        if (customInstruction.trim().isNotEmpty) customInstruction.trim(),
        'Do NOT reuse this old stem: ${existing.question}',
      ].join(' — '),
      deepVerification: deepVerification,
    );
    return batch.first.copyWith(number: existing.number);
  }

  Future<Map<String, dynamic>> _postWithRetry({
    required OpenRouterConfig config,
    required Map<String, dynamic> payload,
    Duration timeout = const Duration(seconds: 90),
  }) async {
    if (!config.isConfigured) {
      throw OpenRouterException(
        'OpenRouter API key and model must be configured in Settings.',
      );
    }
    final headers = <String, String>{
      'Authorization': 'Bearer ${config.apiKey.trim()}',
      'Content-Type': 'application/json',
      'HTTP-Referer': 'https://valance-omr.local',
      'X-Title': 'NRI OMR Question Paper Swarm',
    };
    final bodyStr = jsonEncode(payload);
    final uri = Uri.parse(OpenRouterSettingsService.endpointUrl);

    OpenRouterHttpResponse? lastResp;
    for (var attempt = 0; attempt < 3; attempt++) {
      lastResp = await _postFn(
        url: uri,
        headers: headers,
        body: bodyStr,
        timeout: timeout,
      );
      if (lastResp.statusCode >= 200 && lastResp.statusCode < 300) {
        final decoded = jsonDecode(lastResp.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
        throw OpenRouterException('Unexpected OpenRouter response format.');
      }

      final transient = lastResp.statusCode == 429 ||
          lastResp.statusCode == 502 ||
          lastResp.statusCode == 503;
      if (transient && attempt < 2) {
        await Future<void>.delayed(
          Duration(milliseconds: 1200 * (attempt + 1)),
        );
        continue;
      }
      break;
    }

    throw OpenRouterException(
      _extractErrorMessage(lastResp!),
      statusCode: lastResp.statusCode,
    );
  }

  static String _extractErrorMessage(OpenRouterHttpResponse resp) {
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic> && err['message'] is String) {
          final msg = (err['message'] as String).trim();
          if (msg.contains('decisions model')) {
            return 'Selected model only supports Decisions classification, not MCQ text generation. Switch to nvidia/nemotron-3.5-lightning:free in Settings.';
          }
          if (resp.statusCode == 401) {
            return 'Invalid OpenRouter API key (401). Update your API key in Settings.';
          }
          if (resp.statusCode == 429) {
            return 'OpenRouter rate limit reached (429): $msg. Completed questions are saved — retry remaining slots.';
          }
          return 'OpenRouter error (${resp.statusCode}): $msg';
        }
      }
    } catch (_) {}
    if (resp.statusCode == 401) {
      return 'Invalid OpenRouter API key (401). Check your key in Settings.';
    }
    if (resp.statusCode == 429) {
      return 'OpenRouter rate limit reached (429). Completed questions are saved — tap Resume / Retry Failed.';
    }
    return 'OpenRouter request failed with HTTP ${resp.statusCode}.';
  }

  static String _extractAssistantText(Map<String, dynamic> responseJson) {
    final choices = responseJson['choices'];
    if (choices is List && choices.isNotEmpty) {
      final first = choices.first;
      if (first is Map<String, dynamic>) {
        final msg = first['message'];
        if (msg is Map<String, dynamic>) {
          final content = msg['content'];
          if (content is String && content.trim().isNotEmpty) {
            return content;
          }
          final finish = first['finish_reason'];
          if (finish == 'length') {
            throw OpenRouterException(
              'Model hit token limit before finishing output. Lower chunk size or disable Deep check.',
            );
          }
        }
      }
    }
    throw OpenRouterException('OpenRouter returned no assistant content.');
  }

  /// Parses raw AI JSON output matching it onto [assignedSlots] in order or by `number`.
  static List<McqQuestionItem> parsePlannedSlotsResponse({
    required String rawText,
    required List<PlannedQuestionSlot> assignedSlots,
  }) {
    final items = parseMcqBatchResponse(
      rawText: rawText,
      sectionName: assignedSlots.isNotEmpty ? assignedSlots.first.section : 'EAMCET',
      startNumber: assignedSlots.isNotEmpty ? assignedSlots.first.number : 1,
      preserveExplicitNumber: true,
    );
    if (items.isEmpty) return const [];

    final slotByNum = {for (final s in assignedSlots) s.number: s};
    final out = <McqQuestionItem>[];
    final usedNums = <int>{};

    for (var i = 0; i < items.length; i++) {
      final raw = items[i];
      PlannedQuestionSlot? slot = slotByNum[raw.number];
      if (slot == null && i < assignedSlots.length) {
        slot = assignedSlots[i];
      }
      if (slot == null || usedNums.contains(slot.number)) {
        final fallback = assignedSlots
            .where((s) => !usedNums.contains(s.number))
            .firstOrNull;
        if (fallback == null) continue;
        slot = fallback;
      }
      usedNums.add(slot.number);
      out.add(
        raw.copyWith(
          number: slot.number,
          section: slot.section,
          topic: raw.topic.isEmpty || raw.topic == slot.section
              ? slot.chapter
              : raw.topic,
          archetype: raw.archetype.isEmpty ? slot.archetype : raw.archetype,
        ),
      );
    }
    return out;
  }

  /// Parses raw AI JSON output into validated [McqQuestionItem] objects.
  static List<McqQuestionItem> parseMcqBatchResponse({
    required String rawText,
    required String sectionName,
    required int startNumber,
    bool preserveExplicitNumber = false,
  }) {
    final cleanedJson = _extractJsonPayload(rawText);
    if (cleanedJson == null) return const [];

    dynamic decoded;
    try {
      decoded = jsonDecode(cleanedJson);
    } catch (_) {
      return const [];
    }

    List<dynamic> rawItems;
    if (decoded is List) {
      rawItems = decoded;
    } else if (decoded is Map<String, dynamic>) {
      final nested = decoded['questions'] ??
          decoded['items'] ??
          decoded['mcqs'] ??
          decoded['data'];
      if (nested is List) {
        rawItems = nested;
      } else {
        rawItems = [decoded];
      }
    } else {
      return const [];
    }

    final result = <McqQuestionItem>[];
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final qText = _cleanInlineString(
        (map['question'] ?? map['stem'] ?? map['prompt'] ?? '').toString(),
      );
      if (qText.isEmpty) continue;

      final rawOpts = map['options'];
      final options = <String>[];
      if (rawOpts is List) {
        for (final opt in rawOpts) {
          options.add(_stripOptionPrefix(opt.toString()));
        }
      } else if (rawOpts is Map) {
        for (final key in SheetLayout.optionLabels) {
          final v = rawOpts[key] ?? rawOpts[key.toLowerCase()];
          if (v != null) options.add(_stripOptionPrefix(v.toString()));
        }
      }

      if (options.length < 2) continue;
      while (options.length < 4) {
        options.add('None of the above');
      }
      final fixedOptions = options.take(4).toList();

      final rawAnswerText = (map['correctAnswerText'] ??
              map['correct_answer'] ??
              map['answerText'] ??
              '')
          .toString();
      final rawLetter =
          (map['correctLetter'] ?? map['answerLetter'] ?? map['answer'] ?? '')
              .toString()
              .trim()
              .toUpperCase();
      final rawIdx = map['correctIndex'] ?? map['correct_index'];

      final resolution = _resolveCorrectIndex(
        options: fixedOptions,
        correctAnswerText: rawAnswerText,
        correctLetter: rawLetter,
        rawCorrectIndex: rawIdx is num ? rawIdx.toInt() : null,
      );

      final topic = _cleanInlineString(
        (map['topic'] ?? map['chapter'] ?? sectionName).toString(),
      );
      final diff = _normalizeDifficulty(
        (map['difficulty'] ?? 'Medium').toString(),
      );
      final explanation = _cleanInlineString(
        (map['explanation'] ?? map['solution'] ?? '').toString(),
      );
      final archetype = _cleanInlineString(
        (map['archetype'] ?? '').toString(),
      );
      final explicitNum = (map['number'] as num?)?.toInt();

      result.add(
        McqQuestionItem(
          number: (preserveExplicitNumber && explicitNum != null)
              ? explicitNum
              : (startNumber + result.length),
          section: sectionName,
          topic: topic.isEmpty ? sectionName : topic,
          difficulty: diff,
          question: qText,
          options: fixedOptions,
          correctIndex: resolution.index,
          explanation: explanation,
          archetype: archetype,
          needsReview: resolution.needsReview,
        ),
      );
    }
    return result;
  }

  static ({int index, bool needsReview}) _resolveCorrectIndex({
    required List<String> options,
    required String correctAnswerText,
    required String correctLetter,
    required int? rawCorrectIndex,
  }) {
    final cleanAns = _normalizeCompare(_stripOptionPrefix(correctAnswerText));
    if (cleanAns.isNotEmpty) {
      for (var i = 0; i < options.length; i++) {
        if (_normalizeCompare(options[i]) == cleanAns) {
          return (index: i, needsReview: false);
        }
      }
      final compactAns = cleanAns.replaceAll(' ', '');
      for (var i = 0; i < options.length; i++) {
        if (_normalizeCompare(options[i]).replaceAll(' ', '') == compactAns) {
          return (index: i, needsReview: false);
        }
      }
    }

    int? fallbackIdx;
    final cleanLetter = correctLetter.replaceAll(RegExp(r'[^A-D]'), '');
    if (cleanLetter.isNotEmpty) {
      final idx = SheetLayout.optionLabels.indexOf(cleanLetter[0]);
      if (idx >= 0 && idx < options.length) {
        fallbackIdx = idx;
      }
    }
    if (fallbackIdx == null && rawCorrectIndex != null) {
      if (rawCorrectIndex >= 0 && rawCorrectIndex < options.length) {
        fallbackIdx = rawCorrectIndex;
      } else if (rawCorrectIndex >= 1 && rawCorrectIndex <= options.length) {
        fallbackIdx = rawCorrectIndex - 1;
      }
    }

    final chosen = fallbackIdx ?? 0;
    return (index: chosen, needsReview: cleanAns.isNotEmpty || fallbackIdx == null);
  }

  static String? _extractJsonPayload(String raw) {
    var text = raw.trim();
    if (text.isEmpty) return null;

    final fenceMatch =
        RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```', caseSensitive: false)
            .firstMatch(text);
    if (fenceMatch != null) {
      text = fenceMatch.group(1)!.trim();
    }

    final firstBracket = text.indexOf('[');
    final firstBrace = text.indexOf('{');

    int start;
    String openChar;
    String closeChar;
    if (firstBracket >= 0 && (firstBrace < 0 || firstBracket < firstBrace)) {
      start = firstBracket;
      openChar = '[';
      closeChar = ']';
    } else if (firstBrace >= 0) {
      start = firstBrace;
      openChar = '{';
      closeChar = '}';
    } else {
      return null;
    }

    final lastClose = text.lastIndexOf(closeChar);
    if (lastClose <= start) return null;
    final candidate = text.substring(start, lastClose + 1);
    if (!candidate.startsWith(openChar)) return null;
    return candidate;
  }

  static String _stripOptionPrefix(String raw) {
    return raw
        .trim()
        .replaceFirst(RegExp(r'^\(?[A-Da-d1-4]\)?[\.\):\-\s]+'), '')
        .trim();
  }

  static String _cleanInlineString(String raw) {
    return raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _normalizeCompare(String s) {
    return s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }

  static String _normalizeDifficulty(String raw) {
    final l = raw.trim().toLowerCase();
    if (l.contains('easy') || l.contains('found')) return 'Easy';
    if (l.contains('hard') || l.contains('rank') || l.contains('tough')) {
      return 'Hard';
    }
    return 'Medium';
  }
}
