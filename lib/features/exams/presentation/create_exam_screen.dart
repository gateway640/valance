import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/layout/sheet_layout.dart';
import '../../../core/utils/money_marks.dart';
import '../../students/presentation/students_controller.dart';
import '../data/exam_repository.dart';
import 'exams_controller.dart';

class _EditableSection {
  _EditableSection({
    required this.name,
    required this.fromQ,
    required this.toQ,
    required this.marksCorrectStr,
    required this.marksNegativeStr,
  });

  String name;
  int fromQ;
  int toQ;
  String marksCorrectStr;
  String marksNegativeStr;
}

class CreateExamScreen extends ConsumerStatefulWidget {
  const CreateExamScreen({super.key});

  @override
  ConsumerState<CreateExamScreen> createState() => _CreateExamScreenState();
}

class _CreateExamScreenState extends ConsumerState<CreateExamScreen> {
  int _step = 0;
  final _nameCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController();
  final _roomCtrl = TextEditingController();
  String _examType = 'Internal';
  DateTime _examDate = DateTime.now();

  int _questionCount = 50;
  int _optionCount = 4;
  int _setCount = 0; // 0 = None, 2..4 = A..D
  SheetCodeType _codeType = SheetCodeType.qr;
  bool _includePhoto = false;

  late List<_EditableSection> _sections;

  final _studentSearchCtrl = TextEditingController();
  String _studentSearch = '';
  String? _filterYear;
  String? _filterBranch;
  String? _filterSection;
  final Set<int> _selectedStudentIds = {};
  bool _initializedStudents = false;
  bool _submitting = false;

  static const _questionPresets = <({
    String label,
    int questions,
    int options,
    String? examType,
    String posMarks,
    String negMarks,
  })>[
    (
      label: 'EAPCET (160)',
      questions: 160,
      options: 4,
      examType: 'EAPCET',
      posMarks: '1',
      negMarks: '0',
    ),
    (
      label: 'JEE Main (75)',
      questions: 75,
      options: 4,
      examType: 'JEE Main',
      posMarks: '4',
      negMarks: '1',
    ),
    (
      label: 'JEE Advanced (54)',
      questions: 54,
      options: 4,
      examType: 'JEE Advanced',
      posMarks: '4',
      negMarks: '1',
    ),
    (
      label: 'NEET (180)',
      questions: 180,
      options: 4,
      examType: 'NEET',
      posMarks: '4',
      negMarks: '1',
    ),
    (
      label: '50 Q',
      questions: 50,
      options: 4,
      examType: null,
      posMarks: '1',
      negMarks: '0',
    ),
    (
      label: '60 Q',
      questions: 60,
      options: 4,
      examType: null,
      posMarks: '1',
      negMarks: '0',
    ),
    (
      label: '90 Q',
      questions: 90,
      options: 4,
      examType: null,
      posMarks: '1',
      negMarks: '0',
    ),
    (
      label: '100 Q',
      questions: 100,
      options: 4,
      examType: null,
      posMarks: '1',
      negMarks: '0',
    ),
    (
      label: '120 Q',
      questions: 120,
      options: 4,
      examType: null,
      posMarks: '1',
      negMarks: '0',
    ),
    (
      label: '150 Q',
      questions: 150,
      options: 4,
      examType: null,
      posMarks: '1',
      negMarks: '0',
    ),
    (
      label: '200 Q',
      questions: 200,
      options: 4,
      examType: null,
      posMarks: '1',
      negMarks: '0',
    ),
  ];

  static const _examTypes = [
    'Internal',
    'Mid-Term',
    'Unit Test',
    'Model Exam',
    'EAPCET',
    'JEE Main',
    'JEE Advanced',
    'NEET',
    'Lab / Quiz',
    'Final',
  ];

  @override
  void initState() {
    super.initState();
    _sections = [
      _EditableSection(
        name: 'Section A',
        fromQ: 1,
        toQ: _questionCount,
        marksCorrectStr: '1',
        marksNegativeStr: '0',
      ),
    ];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _subjectCtrl.dispose();
    _roomCtrl.dispose();
    _studentSearchCtrl.dispose();
    super.dispose();
  }

  void _syncSingleSectionEnd() {
    if (_sections.length == 1) {
      _sections.first.toQ = _questionCount;
    }
  }

  List<ExamSectionInput>? _validateSections() {
    if (_sections.isEmpty) return null;
    final parsed = <ExamSectionInput>[];
    final sorted = List<_EditableSection>.from(_sections)
      ..sort((a, b) => a.fromQ.compareTo(b.fromQ));

    var expectedStart = 1;
    for (final s in sorted) {
      if (s.fromQ != expectedStart || s.toQ < s.fromQ) {
        return null;
      }
      final pos = MarksUtils.parseToHundredths(s.marksCorrectStr);
      final neg = MarksUtils.parseToHundredths(s.marksNegativeStr);
      if (pos == null || pos <= 0 || neg == null || neg < 0) {
        return null;
      }
      parsed.add(
        ExamSectionInput(
          name: s.name.trim().isEmpty ? 'Section' : s.name.trim(),
          fromQ: s.fromQ,
          toQ: s.toQ,
          marksCorrectHundredths: pos,
          marksNegativeHundredths: neg,
        ),
      );
      expectedStart = s.toQ + 1;
    }
    if (expectedStart - 1 != _questionCount) {
      return null;
    }
    return parsed;
  }

  int _computeMaxMarksHundredths(List<ExamSectionInput> sections) {
    var total = 0;
    for (final s in sections) {
      total += (s.toQ - s.fromQ + 1) * s.marksCorrectHundredths;
    }
    return total;
  }

  Future<void> _createExam(List<Student> allStudents) async {
    final sections = _validateSections();
    if (sections == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sections must cover questions 1 to $_questionCount without gaps or overlaps.',
          ),
        ),
      );
      return;
    }
    if (_nameCtrl.text.trim().isEmpty || _subjectCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Exam name and subject are required.')),
      );
      setState(() => _step = 0);
      return;
    }

    final selected =
        allStudents.where((s) => _selectedStudentIds.contains(s.id)).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one student.')),
      );
      setState(() => _step = 2);
      return;
    }

    final room = _roomCtrl.text.trim();
    final roomMap = room.isEmpty
        ? const <int, String>{}
        : {for (final s in selected) s.id: room};

    setState(() => _submitting = true);
    try {
      final examId = await ref.read(examsControllerProvider.notifier).createExam(
            name: _nameCtrl.text,
            type: _examType,
            subject: _subjectCtrl.text,
            examDate: _examDate,
            questionCount: _questionCount,
            optionCount: _optionCount,
            setCount: _setCount,
            codeType: _codeType,
            includePhoto: _includePhoto,
            sections: sections,
            students: selected,
            roomByStudentId: roomMap,
          );
      if (!mounted) return;
      context.go('/exams/$examId/sheets');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to create exam: $e')),
      );
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentsAsync = ref.watch(studentsStreamProvider);
    final allStudents = studentsAsync.value ?? const <Student>[];
    if (!_initializedStudents && allStudents.isNotEmpty) {
      _initializedStudents = true;
      _selectedStudentIds.addAll(allStudents.map((s) => s.id));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Create Exam')),
      body: Stepper(
        type: StepperType.vertical,
        currentStep: _step,
        onStepTapped: (idx) => setState(() => _step = idx),
        controlsBuilder: (context, details) {
          final isLast = _step == 3;
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Row(
              children: [
                FilledButton.icon(
                  onPressed: _submitting
                      ? null
                      : () {
                          if (_step == 0 &&
                              (_nameCtrl.text.trim().isEmpty ||
                                  _subjectCtrl.text.trim().isEmpty)) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Enter exam name and subject.'),
                              ),
                            );
                            return;
                          }
                          if (_step == 1 && _validateSections() == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Sections must contiguously cover Q1–Q$_questionCount.',
                                ),
                              ),
                            );
                            return;
                          }
                          if (isLast) {
                            _createExam(allStudents);
                          } else {
                            setState(() => _step += 1);
                          }
                        },
                  icon: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(isLast ? Icons.check : Icons.arrow_forward),
                  label: Text(
                    isLast ? 'Create & Preview Sheets' : 'Next',
                  ),
                ),
                if (_step > 0) ...[
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _submitting
                        ? null
                        : () => setState(() => _step -= 1),
                    child: const Text('Back'),
                  ),
                ],
              ],
            ),
          );
        },
        steps: [
          Step(
            title: const Text('Details'),
            isActive: _step >= 0,
            state: _step > 0 ? StepState.complete : StepState.indexed,
            content: _buildDetailsStep(),
          ),
          Step(
            title: const Text('Questions & Marking'),
            isActive: _step >= 1,
            state: _step > 1 ? StepState.complete : StepState.indexed,
            content: _buildQuestionsStep(),
          ),
          Step(
            title: Text('Students (${_selectedStudentIds.length} selected)'),
            isActive: _step >= 2,
            state: _step > 2 ? StepState.complete : StepState.indexed,
            content: _buildStudentsStep(studentsAsync),
          ),
          Step(
            title: const Text('Preview'),
            isActive: _step >= 3,
            content: _buildPreviewStep(allStudents),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsStep() {
    final dateStr = DateFormat('dd MMM yyyy').format(_examDate);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Exam Name *',
            hintText: 'e.g. Mid-Term 1',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _examType,
          decoration: const InputDecoration(
            labelText: 'Exam Type',
            border: OutlineInputBorder(),
          ),
          items: _examTypes
              .map((t) => DropdownMenuItem(value: t, child: Text(t)))
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _examType = v);
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _subjectCtrl,
          decoration: const InputDecoration(
            labelText: 'Subject *',
            hintText: 'e.g. Data Structures',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
          ),
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _examDate,
              firstDate: DateTime(2020),
              lastDate: DateTime(2035),
            );
            if (picked != null) setState(() => _examDate = picked);
          },
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text('Exam Date: $dateStr'),
        ),
      ],
    );
  }

  Widget _buildQuestionsStep() {
    final parsedSections = _validateSections();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Exam Question Presets',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _questionPresets.map((preset) {
            final selected = _questionCount == preset.questions;
            return ChoiceChip(
              label: Text(preset.label),
              selected: selected,
              onSelected: (_) {
                setState(() {
                  _questionCount = preset.questions;
                  _optionCount = preset.options;
                  if (preset.examType != null) {
                    _examType = preset.examType!;
                  }
                  if (_sections.length == 1) {
                    _sections.first.toQ = _questionCount;
                    if (preset.examType != null) {
                      _sections.first.marksCorrectStr = preset.posMarks;
                      _sections.first.marksNegativeStr = preset.negMarks;
                    }
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Questions: $_questionCount (1 page A4)',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            SizedBox(
              width: 90,
              child: TextFormField(
                key: ValueKey('q_$_questionCount'),
                initialValue: '$_questionCount',
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '1–200',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) {
                  final n = int.tryParse(v);
                  if (n != null && n >= 1 && n <= 200) {
                    setState(() {
                      _questionCount = n;
                      _syncSingleSectionEnd();
                    });
                  }
                },
              ),
            ),
          ],
        ),
        Slider(
          value: _questionCount.toDouble(),
          min: 1,
          max: 200,
          divisions: 199,
          label: '$_questionCount',
          onChanged: (v) {
            setState(() {
              _questionCount = v.round();
              _syncSingleSectionEnd();
            });
          },
        ),
        const SizedBox(height: 8),
        const Text('Options per question (2–5)',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 2, label: Text('2')),
            ButtonSegment(value: 3, label: Text('3')),
            ButtonSegment(value: 4, label: Text('4')),
            ButtonSegment(value: 5, label: Text('5')),
          ],
          selected: {_optionCount},
          onSelectionChanged: (s) => setState(() => _optionCount = s.first),
        ),
        const SizedBox(height: 12),
        const Text('Question Paper Sets',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('None')),
            ButtonSegment(value: 2, label: Text('A–B')),
            ButtonSegment(value: 3, label: Text('A–C')),
            ButtonSegment(value: 4, label: Text('A–D')),
          ],
          selected: {_setCount},
          onSelectionChanged: (s) => setState(() => _setCount = s.first),
        ),
        const SizedBox(height: 12),
        const Text('Sheet Code Type',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        SegmentedButton<SheetCodeType>(
          segments: const [
            ButtonSegment(value: SheetCodeType.qr, label: Text('QR Code (Default)')),
            ButtonSegment(value: SheetCodeType.code128, label: Text('Code 128')),
          ],
          selected: {_codeType},
          onSelectionChanged: (s) {
            setState(() {
              _codeType = s.first;
              if (_codeType == SheetCodeType.code128) {
                _includePhoto = false;
              }
            });
          },
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Print Student Photos'),
          subtitle: Text(
            _codeType == SheetCodeType.code128
                ? 'Disabled when using Code 128'
                : 'Off by default. Missing photos never block sheet creation.',
          ),
          value: _includePhoto,
          onChanged: _codeType == SheetCodeType.code128
              ? null
              : (v) => setState(() => _includePhoto = v),
        ),
        const Divider(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Sections & Marking',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            TextButton.icon(
              onPressed: () {
                setState(() {
                  final lastTo =
                      _sections.isEmpty ? 0 : _sections.last.toQ;
                  final nextFrom = (lastTo + 1).clamp(1, _questionCount);
                  _sections.add(
                    _EditableSection(
                      name:
                          'Section ${String.fromCharCode(65 + _sections.length)}',
                      fromQ: nextFrom,
                      toQ: _questionCount,
                      marksCorrectStr: '1',
                      marksNegativeStr: '0',
                    ),
                  );
                });
              },
              icon: const Icon(Icons.add),
              label: const Text('Add Section'),
            ),
          ],
        ),
        if (parsedSections == null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Make sure sections cover 1 to $_questionCount with no gaps or overlaps.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12.5,
              ),
            ),
          ),
        ...List.generate(_sections.length, (i) {
          final sec = _sections[i];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: sec.name,
                          decoration: const InputDecoration(
                            labelText: 'Section Name',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) => sec.name = v,
                        ),
                      ),
                      if (_sections.length > 1)
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () =>
                              setState(() => _sections.removeAt(i)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('from_${i}_${sec.fromQ}'),
                          initialValue: '${sec.fromQ}',
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'From Q',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) =>
                              setState(() => sec.fromQ = int.tryParse(v) ?? 1),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          key: ValueKey('to_${i}_${sec.toQ}'),
                          initialValue: '${sec.toQ}',
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'To Q',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) =>
                              setState(() => sec.toQ = int.tryParse(v) ?? _questionCount),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          initialValue: sec.marksCorrectStr,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '+Marks',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) =>
                              setState(() => sec.marksCorrectStr = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          initialValue: sec.marksNegativeStr,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: '-Negative',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (v) =>
                              setState(() => sec.marksNegativeStr = v),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildStudentsStep(AsyncValue<List<Student>> studentsAsync) {
    // Loading state
    if (studentsAsync.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    // Error state
    if (studentsAsync.hasError) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 36),
            const SizedBox(height: 8),
            Text(
              'Could not load students: ${studentsAsync.error}',
              style: const TextStyle(color: Colors.red),
            ),
          ],
        ),
      );
    }

    final allStudents = studentsAsync.value ?? const <Student>[];

    if (allStudents.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('No students in the database yet.'),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.go('/students'),
            icon: const Icon(Icons.people_outline),
            label: const Text('Go to Students & Import'),
          ),
        ],
      );
    }

    final years = allStudents
        .map((s) => s.year)
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final branches = allStudents
        .map((s) => s.branch)
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final sections = allStudents
        .map((s) => s.classSection)
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final filtered = allStudents.where((s) {
      if (_filterYear != null && s.year != _filterYear) return false;
      if (_filterBranch != null && s.branch != _filterBranch) return false;
      if (_filterSection != null && s.classSection != _filterSection) {
        return false;
      }
      if (_studentSearch.isNotEmpty) {
        final q = _studentSearch.toLowerCase();
        return s.pin.toLowerCase().contains(q) ||
            s.name.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _roomCtrl,
          decoration: const InputDecoration(
            labelText: 'Room / Hall (Optional)',
            hintText: 'e.g. Block B - 204',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _studentSearchCtrl,
          decoration: const InputDecoration(
            hintText: 'Filter students by PIN or name',
            prefixIcon: Icon(Icons.search),
            border: OutlineInputBorder(),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _studentSearch = v.trim()),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _MiniFilter(
                label: 'Year',
                value: _filterYear,
                items: years,
                onChanged: (v) => setState(() => _filterYear = v),
              ),
              const SizedBox(width: 8),
              _MiniFilter(
                label: 'Branch',
                value: _filterBranch,
                items: branches,
                onChanged: (v) => setState(() => _filterBranch = v),
              ),
              const SizedBox(width: 8),
              _MiniFilter(
                label: 'Sec',
                value: _filterSection,
                items: sections,
                onChanged: (v) => setState(() => _filterSection = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() {
                _selectedStudentIds.addAll(filtered.map((s) => s.id));
              }),
              child: Text('Select Filtered (${filtered.length})'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _selectedStudentIds.removeAll(filtered.map((s) => s.id));
              }),
              child: const Text('Clear Filtered'),
            ),
          ],
        ),
        // Use a fixed-height box so the Stepper's unbounded vertical
        // constraint doesn't cause a layout overflow red-screen.
        SizedBox(
          height: 280,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: ListView.builder(
                itemCount: filtered.length,
                itemBuilder: (_, i) {
                  final st = filtered[i];
                  final checked = _selectedStudentIds.contains(st.id);
                  return CheckboxListTile(
                    dense: true,
                    value: checked,
                    title: Text('${st.pin} • ${st.name}'),
                    subtitle:
                        Text('Y${st.year} ${st.branch} ${st.classSection}'),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        _selectedStudentIds.add(st.id);
                      } else {
                        _selectedStudentIds.remove(st.id);
                      }
                    }),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPreviewStep(List<Student> allStudents) {
    final layout = SheetLayout(
      questionCount: _questionCount,
      optionCount: _optionCount,
      setCount: _setCount,
      codeType: _codeType,
      includePhoto: _includePhoto,
    );
    final sections = _validateSections();
    final maxMarks = sections == null
        ? 'Invalid sections'
        : MarksUtils.formatHundredths(_computeMaxMarksHundredths(sections));

    final selected =
        allStudents.where((s) => _selectedStudentIds.contains(s.id)).toList();
    final missingPhotos = _includePhoto
        ? selected.where((s) => s.photoPath == null).length
        : 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_nameCtrl.text.trim()} (${_subjectCtrl.text.trim()})',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text('Type: $_examType • Date: ${DateFormat('dd MMM yyyy').format(_examDate)}'),
            Text('Questions: $_questionCount • Options: $_optionCount • Pages/student: ${layout.pageCount}'),
            Text('Sets: ${_setCount == 0 ? "None" : "A–${SheetLayout.setLabels[_setCount - 1]}"} • Code: ${_codeType.label}'),
            Text('Max Marks: $maxMarks'),
            Text('Assigned Students: ${selected.length} (${selected.length * layout.pageCount} pages before spares)'),
            if (missingPhotos > 0) ...[
              const SizedBox(height: 8),
              Text(
                'Note: $missingPhotos selected students do not have photos. Blank photo boxes will be printed.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.tertiary,
                  fontSize: 12.5,
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'Reminder: Print generated PDFs at 100% scale. Once sheets are exported, layout/questions/options are locked while marking & keys stay editable.',
              style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniFilter extends StatelessWidget {
  const _MiniFilter({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      child: DropdownButtonFormField<String?>(
        initialValue: value,
        isDense: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        ),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('All')),
          ...items.map((e) => DropdownMenuItem<String?>(value: e, child: Text(e))),
        ],
        onChanged: onChanged,
      ),
    );
  }
}
