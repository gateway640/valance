import 'dart:convert';
import 'dart:math';

import '../../../core/layout/sheet_layout.dart';

enum EamcetStreamPattern {
  mpc('MPC', 'EAMCET MPC (160Q)', 'Maths 80 • Physics 40 • Chemistry 40'),
  bipc('BiPC', 'EAMCET BiPC (160Q)', 'Botany 40 • Zoology 40 • Physics 40 • Chemistry 40'),
  custom('Custom', 'Custom Topic / Quiz', 'Choose subject, chapter focus, and count');

  const EamcetStreamPattern(this.dbValue, this.label, this.description);

  final String dbValue;
  final String label;
  final String description;

  static EamcetStreamPattern fromValue(String value) {
    return EamcetStreamPattern.values.firstWhere(
      (e) => e.dbValue.toLowerCase() == value.toLowerCase(),
      orElse: () => EamcetStreamPattern.custom,
    );
  }
}

enum QuestionDifficultyLevel {
  mixed('Mixed EAMCET', 'Balanced Easy, Medium & Challenging mix'),
  easy('Foundation (Easy)', 'Concept & direct formula application'),
  medium('Standard EAMCET', 'Two-step analytical & numerical MCQs'),
  hard('Ranker (Hard)', 'Multi-concept EAMCET / JEE-bridge MCQs');

  const QuestionDifficultyLevel(this.label, this.hint);

  final String label;
  final String hint;

  static QuestionDifficultyLevel fromLabel(String value) {
    return QuestionDifficultyLevel.values.firstWhere(
      (e) => e.label.toLowerCase() == value.toLowerCase(),
      orElse: () => QuestionDifficultyLevel.mixed,
    );
  }
}

/// How parallel OpenRouter agents divide the planned question slots.
enum QuestionSwarmMode {
  parallelPods(
    'parallel_pods',
    'Turbo Swarm',
    'Runs 6 parallel sub-agents (up to 8 planned MCQs/agent) — fastest & free-tier safe',
  ),
  oneAgentPerQuestion(
    'one_per_question',
    '1 Agent / Question',
    'Assigns every single Q# its own dedicated sub-agent (160 agents for 160Q)',
  );

  const QuestionSwarmMode(this.dbValue, this.label, this.description);

  final String dbValue;
  final String label;
  final String description;

  static QuestionSwarmMode fromValue(String? value) {
    return QuestionSwarmMode.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => QuestionSwarmMode.parallelPods,
    );
  }
}

enum BlueprintSlotStatus {
  pending('pending'),
  running('running'),
  done('done'),
  failed('failed');

  const BlueprintSlotStatus(this.dbValue);
  final String dbValue;

  static BlueprintSlotStatus fromValue(String? raw) {
    return BlueprintSlotStatus.values.firstWhere(
      (e) => e.dbValue == raw,
      orElse: () => BlueprintSlotStatus.pending,
    );
  }
}

/// Exact blueprint plan for a single question slot `Q#` produced before parallel
/// sub-agent execution so no two workers ever duplicate concepts.
class PlannedQuestionSlot {
  const PlannedQuestionSlot({
    required this.number,
    required this.section,
    required this.chapter,
    required this.concept,
    required this.difficulty,
    required this.archetype,
    this.status = BlueprintSlotStatus.pending,
  });

  final int number;
  final String section;
  final String chapter;
  final String concept;
  final String difficulty;
  final String archetype;
  final BlueprintSlotStatus status;

  PlannedQuestionSlot copyWith({
    int? number,
    String? section,
    String? chapter,
    String? concept,
    String? difficulty,
    String? archetype,
    BlueprintSlotStatus? status,
  }) {
    return PlannedQuestionSlot(
      number: number ?? this.number,
      section: section ?? this.section,
      chapter: chapter ?? this.chapter,
      concept: concept ?? this.concept,
      difficulty: difficulty ?? this.difficulty,
      archetype: archetype ?? this.archetype,
      status: status ?? this.status,
    );
  }

  Map<String, dynamic> toJson() => {
        'number': number,
        'section': section,
        'chapter': chapter,
        'concept': concept,
        'difficulty': difficulty,
        'archetype': archetype,
        'status': status.dbValue,
      };

  factory PlannedQuestionSlot.fromJson(Map<String, dynamic> json) {
    return PlannedQuestionSlot(
      number: (json['number'] as num?)?.toInt() ?? 1,
      section: (json['section'] as String?) ?? 'EAMCET',
      chapter: (json['chapter'] as String?) ?? 'General',
      concept: (json['concept'] as String?) ?? 'Core Concept',
      difficulty: (json['difficulty'] as String?) ?? 'Medium',
      archetype: (json['archetype'] as String?) ?? 'Conceptual',
      status: BlueprintSlotStatus.fromValue(json['status'] as String?),
    );
  }
}

class SectionAllocation {
  const SectionAllocation({
    required this.name,
    required this.targetCount,
    this.topicFocus = '',
  });

  final String name;
  final int targetCount;
  final String topicFocus;

  SectionAllocation copyWith({
    String? name,
    int? targetCount,
    String? topicFocus,
  }) {
    return SectionAllocation(
      name: name ?? this.name,
      targetCount: targetCount ?? this.targetCount,
      topicFocus: topicFocus ?? this.topicFocus,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'targetCount': targetCount,
        'topicFocus': topicFocus,
      };

  factory SectionAllocation.fromJson(Map<String, dynamic> json) {
    return SectionAllocation(
      name: (json['name'] as String?) ?? 'EAMCET',
      targetCount: (json['targetCount'] as num?)?.toInt() ?? 10,
      topicFocus: (json['topicFocus'] as String?) ?? '',
    );
  }

  static List<SectionAllocation> presetFor(EamcetStreamPattern pattern) {
    return switch (pattern) {
      EamcetStreamPattern.mpc => const [
          SectionAllocation(name: 'Mathematics', targetCount: 80),
          SectionAllocation(name: 'Physics', targetCount: 40),
          SectionAllocation(name: 'Chemistry', targetCount: 40),
        ],
      EamcetStreamPattern.bipc => const [
          SectionAllocation(name: 'Botany', targetCount: 40),
          SectionAllocation(name: 'Zoology', targetCount: 40),
          SectionAllocation(name: 'Physics', targetCount: 40),
          SectionAllocation(name: 'Chemistry', targetCount: 40),
        ],
      EamcetStreamPattern.custom => const [
          SectionAllocation(name: 'Physics', targetCount: 20),
        ],
    };
  }
}

class McqQuestionItem {
  const McqQuestionItem({
    required this.number,
    required this.section,
    required this.topic,
    required this.difficulty,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    this.archetype = '',
    this.needsReview = false,
  });

  final int number;
  final String section;
  final String topic;
  final String difficulty;
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
  final String archetype;
  final bool needsReview;

  String get correctLetter {
    final idx = correctIndex.clamp(0, SheetLayout.optionLabels.length - 1);
    return SheetLayout.optionLabels[idx];
  }

  /// Returns a fresh item with the 4 options permuted deterministically/randomly
  /// while remapping [correctIndex] accurately.
  McqQuestionItem withShuffledOptions(Random rng) {
    if (options.length < 4) return this;
    final indices = [0, 1, 2, 3]..shuffle(rng);
    final newOptions = [for (final oldIdx in indices) options[oldIdx]];
    final newCorrectIndex = indices.indexOf(correctIndex.clamp(0, 3));
    return copyWith(
      options: newOptions,
      correctIndex: newCorrectIndex < 0 ? 0 : newCorrectIndex,
    );
  }

  McqQuestionItem copyWith({
    int? number,
    String? section,
    String? topic,
    String? difficulty,
    String? question,
    List<String>? options,
    int? correctIndex,
    String? explanation,
    String? archetype,
    bool? needsReview,
  }) {
    return McqQuestionItem(
      number: number ?? this.number,
      section: section ?? this.section,
      topic: topic ?? this.topic,
      difficulty: difficulty ?? this.difficulty,
      question: question ?? this.question,
      options: options ?? this.options,
      correctIndex: correctIndex ?? this.correctIndex,
      explanation: explanation ?? this.explanation,
      archetype: archetype ?? this.archetype,
      needsReview: needsReview ?? this.needsReview,
    );
  }

  Map<String, dynamic> toJson() => {
        'number': number,
        'section': section,
        'topic': topic,
        'difficulty': difficulty,
        'question': question,
        'options': options,
        'correctIndex': correctIndex,
        'explanation': explanation,
        'archetype': archetype,
        'needsReview': needsReview,
      };

  factory McqQuestionItem.fromJson(Map<String, dynamic> json) {
    final rawOpts = (json['options'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    while (rawOpts.length < 4) {
      rawOpts.add('Option ${SheetLayout.optionLabels[rawOpts.length]}');
    }
    return McqQuestionItem(
      number: (json['number'] as num?)?.toInt() ?? 1,
      section: (json['section'] as String?) ?? 'EAMCET',
      topic: (json['topic'] as String?) ?? 'General',
      difficulty: (json['difficulty'] as String?) ?? 'Medium',
      question: (json['question'] as String?) ?? '',
      options: rawOpts.take(4).toList(),
      correctIndex: ((json['correctIndex'] as num?)?.toInt() ?? 0).clamp(0, 3),
      explanation: (json['explanation'] as String?) ?? '',
      archetype: (json['archetype'] as String?) ?? '',
      needsReview: (json['needsReview'] as bool?) ?? false,
    );
  }
}

class EamcetQuestionPaper {
  const EamcetQuestionPaper({
    required this.id,
    required this.title,
    required this.stream,
    required this.difficulty,
    required this.syllabusFocus,
    required this.sectionPlan,
    required this.questions,
    required this.createdAt,
    required this.updatedAt,
    this.blueprint = const [],
    this.swarmMode = QuestionSwarmMode.parallelPods,
    this.concurrency = 6,
    this.linkedExamId,
    this.linkedExamName,
  });

  final String id;
  final String title;
  final String stream;
  final String difficulty;
  final String syllabusFocus;
  final List<SectionAllocation> sectionPlan;
  final List<McqQuestionItem> questions;
  final List<PlannedQuestionSlot> blueprint;
  final QuestionSwarmMode swarmMode;
  final int concurrency;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int? linkedExamId;
  final String? linkedExamName;

  int get targetQuestionCount =>
      sectionPlan.fold<int>(0, (sum, s) => sum + s.targetCount);

  bool get isComplete =>
      targetQuestionCount > 0 && questions.length >= targetQuestionCount;

  int get reviewFlagCount => questions.where((q) => q.needsReview).length;

  int get failedSlotsCount =>
      blueprint.where((s) => s.status == BlueprintSlotStatus.failed).length;

  List<PlannedQuestionSlot> get remainingSlots {
    final existingNums = questions.map((q) => q.number).toSet();
    return blueprint.where((s) => !existingNums.contains(s.number)).toList();
  }

  Map<String, List<McqQuestionItem>> get groupedBySection {
    final map = <String, List<McqQuestionItem>>{};
    for (final q in questions) {
      final sec = q.section.trim().isEmpty ? 'General' : q.section.trim();
      map.putIfAbsent(sec, () => []).add(q);
    }
    return map;
  }

  int generatedCountForSection(String sectionName) {
    final key = sectionName.trim().toLowerCase();
    return questions
        .where((q) => q.section.trim().toLowerCase() == key)
        .length;
  }

  /// Creates a shuffled paper variant preserving section grouping and updating
  /// `correctIndex` accurately for every permuted MCQ.
  EamcetQuestionPaper createShuffledVariant({
    required String newId,
    required String newTitle,
    bool shuffleQuestionsWithinSection = true,
    bool shuffleOptions = true,
    int? seed,
  }) {
    final rng = Random(seed ?? DateTime.now().microsecondsSinceEpoch);
    final grouped = groupedBySection;
    final nextQuestions = <McqQuestionItem>[];
    for (final entry in grouped.entries) {
      final secItems = List<McqQuestionItem>.from(entry.value);
      if (shuffleQuestionsWithinSection) {
        secItems.shuffle(rng);
      }
      for (final q in secItems) {
        nextQuestions.add(shuffleOptions ? q.withShuffledOptions(rng) : q);
      }
    }
    final now = DateTime.now();
    return EamcetQuestionPaper(
      id: newId,
      title: newTitle,
      stream: stream,
      difficulty: difficulty,
      syllabusFocus: syllabusFocus,
      sectionPlan: sectionPlan,
      questions: nextQuestions,
      blueprint: blueprint,
      swarmMode: swarmMode,
      concurrency: concurrency,
      createdAt: now,
      updatedAt: now,
    ).renumbered();
  }

  /// Computes normalized 1..N numbering while preserving order.
  EamcetQuestionPaper renumbered() {
    final updated = [
      for (var i = 0; i < questions.length; i++)
        questions[i].copyWith(number: i + 1),
    ];
    return copyWith(questions: updated);
  }

  /// Sorts questions by their assigned blueprint slot number cleanly (1..N) without
  /// losing gaps when parallel sub-agents finish out of order.
  EamcetQuestionPaper orderedBySlot() {
    final sorted = List<McqQuestionItem>.from(questions)
      ..sort((a, b) => a.number.compareTo(b.number));
    return copyWith(questions: sorted);
  }

  EamcetQuestionPaper copyWith({
    String? id,
    String? title,
    String? stream,
    String? difficulty,
    String? syllabusFocus,
    List<SectionAllocation>? sectionPlan,
    List<McqQuestionItem>? questions,
    List<PlannedQuestionSlot>? blueprint,
    QuestionSwarmMode? swarmMode,
    int? concurrency,
    DateTime? createdAt,
    DateTime? updatedAt,
    int? linkedExamId,
    String? linkedExamName,
    bool clearLinkedExam = false,
  }) {
    return EamcetQuestionPaper(
      id: id ?? this.id,
      title: title ?? this.title,
      stream: stream ?? this.stream,
      difficulty: difficulty ?? this.difficulty,
      syllabusFocus: syllabusFocus ?? this.syllabusFocus,
      sectionPlan: sectionPlan ?? this.sectionPlan,
      questions: questions ?? this.questions,
      blueprint: blueprint ?? this.blueprint,
      swarmMode: swarmMode ?? this.swarmMode,
      concurrency: concurrency ?? this.concurrency,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      linkedExamId:
          clearLinkedExam ? null : (linkedExamId ?? this.linkedExamId),
      linkedExamName:
          clearLinkedExam ? null : (linkedExamName ?? this.linkedExamName),
    );
  }

  String toJsonString() => const JsonEncoder.withIndent('  ').convert(toJson());

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'stream': stream,
        'difficulty': difficulty,
        'syllabusFocus': syllabusFocus,
        'sectionPlan': sectionPlan.map((e) => e.toJson()).toList(),
        'questions': questions.map((e) => e.toJson()).toList(),
        'blueprint': blueprint.map((e) => e.toJson()).toList(),
        'swarmMode': swarmMode.dbValue,
        'concurrency': concurrency,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'linkedExamId': linkedExamId,
        'linkedExamName': linkedExamName,
      };

  factory EamcetQuestionPaper.fromJsonString(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return EamcetQuestionPaper.fromJson(map);
  }

  factory EamcetQuestionPaper.fromJson(Map<String, dynamic> json) {
    return EamcetQuestionPaper(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? 'EAMCET Question Paper',
      stream: (json['stream'] as String?) ?? 'MPC',
      difficulty:
          (json['difficulty'] as String?) ?? QuestionDifficultyLevel.mixed.label,
      syllabusFocus: (json['syllabusFocus'] as String?) ?? '',
      sectionPlan: (json['sectionPlan'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(SectionAllocation.fromJson)
          .toList(),
      questions: (json['questions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(McqQuestionItem.fromJson)
          .toList(),
      blueprint: (json['blueprint'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PlannedQuestionSlot.fromJson)
          .toList(),
      swarmMode: QuestionSwarmMode.fromValue(json['swarmMode'] as String?),
      concurrency: ((json['concurrency'] as num?)?.toInt() ?? 6).clamp(1, 20),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ??
          DateTime.now(),
      linkedExamId: (json['linkedExamId'] as num?)?.toInt(),
      linkedExamName: json['linkedExamName'] as String?,
    );
  }
}
