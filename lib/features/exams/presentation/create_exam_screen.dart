import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../students/presentation/students_controller.dart';
import '../data/exam_repository.dart';
import 'exams_controller.dart';

/// Focused EAMCET exam creator (`160 questions × 4 options A–D`) with direct
/// student selection and single-tap sheet creation.
class CreateExamScreen extends ConsumerStatefulWidget {
  const CreateExamScreen({super.key});

  @override
  ConsumerState<CreateExamScreen> createState() => _CreateExamScreenState();
}

class _CreateExamScreenState extends ConsumerState<CreateExamScreen> {
  static const int _eamcetQuestions = 160;
  static const int _eamcetOptions = 4;
  static const String _eamcetType = 'EAMCET';
  static const _subjectSuggestions = ['MPC', 'BiPC', 'Mathematics', 'Physics', 'Chemistry'];

  final _nameCtrl = TextEditingController();
  final _subjectCtrl = TextEditingController(text: 'MPC');
  final _posMarksCtrl = TextEditingController(text: '1');
  final _negMarksCtrl = TextEditingController(text: '0');
  final _roomCtrl = TextEditingController();
  final _studentSearchCtrl = TextEditingController();

  DateTime _examDate = DateTime.now();
  int _setCount = 0; // 0 = None, 2 = A-B, 3 = A-C, 4 = A-D
  SheetCodeType _codeType = SheetCodeType.qr;
  bool _includePhoto = false;

  String _studentSearch = '';
  String? _filterYear;
  String? _filterBranch;
  String? _filterSection;
  final Set<int> _selectedStudentIds = {};
  bool _initializedStudents = false;
  bool _submitting = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _subjectCtrl.dispose();
    _posMarksCtrl.dispose();
    _negMarksCtrl.dispose();
    _roomCtrl.dispose();
    _studentSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _createExam(List<Student> allStudents) async {
    if (_nameCtrl.text.trim().isEmpty || _subjectCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Exam name and subject are required')),
      );
      return;
    }

    final pos = MarksUtils.parseToHundredths(_posMarksCtrl.text);
    final neg = MarksUtils.parseToHundredths(_negMarksCtrl.text);
    if (pos == null || pos <= 0 || neg == null || neg < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Check positive and negative marks values')),
      );
      return;
    }

    final selected =
        allStudents.where((s) => _selectedStudentIds.contains(s.id)).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one student')),
      );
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
        type: _eamcetType,
        subject: _subjectCtrl.text,
        examDate: _examDate,
        questionCount: _eamcetQuestions,
        optionCount: _eamcetOptions,
        setCount: _setCount,
        codeType: _codeType,
        includePhoto: _includePhoto,
        sections: [
          ExamSectionInput(
            name: 'EAMCET',
            fromQ: 1,
            toQ: _eamcetQuestions,
            marksCorrectHundredths: pos,
            marksNegativeHundredths: neg,
          ),
        ],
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

    final dateStr = DateFormat('dd MMM yyyy').format(_examDate);

    return Scaffold(
      appBar: AppBar(title: const Text('Create EAMCET exam')),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.sm,
            AppSpace.md,
            AppSpace.sm,
          ),
          decoration: const BoxDecoration(
            color: AppTheme.surface,
            border: Border(top: BorderSide(color: AppTheme.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_selectedStudentIds.length} students',
                      style: AppTheme.tabular(
                        Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      'EAMCET · 160Q × 4 opts',
                      style: AppTheme.tabular(
                        Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                onPressed: _submitting ? null : () => _createExam(allStudents),
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded, size: 18),
                label: const Text('Create & preview sheets'),
              ),
            ],
          ),
        ),
      ),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.md,
            AppSpace.xs,
            AppSpace.md,
            AppSpace.xl,
          ),
          children: [
            // 1. Exam details & EAMCET settings
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Exam details',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const AppStatusTag(
                          label: 'EAMCET · 160Q · A–D',
                          foreground: AppTheme.primary,
                          background: AppTheme.primarySoft,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    TextField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Exam name',
                        hintText: 'EAMCET Mock Test 1',
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    TextField(
                      controller: _subjectCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Subject / Stream',
                        hintText: 'MPC / BiPC',
                      ),
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _subjectSuggestions.map((s) {
                        return ActionChip(
                          label: Text(s),
                          onPressed: () => setState(() => _subjectCtrl.text = s),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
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
                      icon: const Icon(Icons.calendar_today_outlined, size: 17),
                      label: Text('Exam date: $dateStr'),
                    ),
                    const SizedBox(height: AppSpace.md),
                    const Divider(height: 1),
                    const SizedBox(height: AppSpace.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _posMarksCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: '+Marks per correct',
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: TextField(
                            controller: _negMarksCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: '-Negative marks',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        Expanded(
                          child: AppSelectField<int>(
                            label: 'Paper sets',
                            value: _setCount,
                            options: const [
                              AppSelectOption(value: 0, label: 'None (Single)'),
                              AppSelectOption(value: 2, label: '2 Sets (A–B)'),
                              AppSelectOption(value: 3, label: '3 Sets (A–C)'),
                              AppSelectOption(value: 4, label: '4 Sets (A–D)'),
                            ],
                            onChanged: (v) => setState(() => _setCount = v),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: AppSelectField<SheetCodeType>(
                            label: 'Sheet code',
                            value: _codeType,
                            options: const [
                              AppSelectOption(
                                value: SheetCodeType.qr,
                                label: 'QR Code',
                              ),
                              AppSelectOption(
                                value: SheetCodeType.code128,
                                label: 'Code 128',
                              ),
                            ],
                            onChanged: (v) {
                              setState(() {
                                _codeType = v;
                                if (_codeType == SheetCodeType.code128) {
                                  _includePhoto = false;
                                }
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Print student photos',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        _codeType == SheetCodeType.code128
                            ? 'Available with QR Code sheets'
                            : 'Optional ID photo box on sheets',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      value: _includePhoto,
                      onChanged: _codeType == SheetCodeType.code128
                          ? null
                          : (v) => setState(() => _includePhoto = v),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // 2. Assigned students roster
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Students (${_selectedStudentIds.length}/${allStudents.length})',
                            style: AppTheme.tabular(
                              Theme.of(context).textTheme.titleMedium,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: AppSpace.xs),
                        TextButton(
                          onPressed: () => context.go('/students'),
                          child: const Text('Manage roster'),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    _buildStudentsBody(studentsAsync),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStudentsBody(AsyncValue<List<Student>> studentsAsync) {
    if (studentsAsync.isLoading) {
      return const Padding(
        padding: EdgeInsets.all(AppSpace.lg),
        child: SmoothLoadingView(label: 'Loading students'),
      );
    }
    if (studentsAsync.hasError) {
      return ErrorStateView(message: '${studentsAsync.error}');
    }

    final allStudents = studentsAsync.value ?? const <Student>[];
    if (allStudents.isEmpty) {
      return EmptyStateView(
        icon: Icons.groups_outlined,
        title: 'No students yet',
        subtitle: 'Import or add students before creating sheets.',
        actionLabel: 'Go to Students',
        onAction: () => context.go('/students'),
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
      children: [
        TextField(
          controller: _roomCtrl,
          decoration: const InputDecoration(
            labelText: 'Room / Hall (optional)',
            hintText: 'Block B - 204',
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        TextField(
          controller: _studentSearchCtrl,
          decoration: const InputDecoration(
            hintText: 'Filter students by PIN or name',
            prefixIcon: Icon(Icons.search_rounded, size: 18),
          ),
          onChanged: (v) => setState(() => _studentSearch = v.trim()),
        ),
        const SizedBox(height: AppSpace.xs),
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
              const SizedBox(width: AppSpace.xs),
              _MiniFilter(
                label: 'Branch',
                value: _filterBranch,
                items: branches,
                onChanged: (v) => setState(() => _filterBranch = v),
              ),
              const SizedBox(width: AppSpace.xs),
              _MiniFilter(
                label: 'Section',
                value: _filterSection,
                items: sections,
                onChanged: (v) => setState(() => _filterSection = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Row(
          children: [
            TextButton(
              onPressed: () => setState(() {
                _selectedStudentIds.addAll(filtered.map((s) => s.id));
              }),
              child: Text('Select filtered (${filtered.length})'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _selectedStudentIds.removeAll(filtered.map((s) => s.id));
              }),
              child: const Text('Clear filtered'),
            ),
          ],
        ),
        SizedBox(
          height: 260,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: AppTheme.border),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: ListView.separated(
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final st = filtered[i];
                  final checked = _selectedStudentIds.contains(st.id);
                  return CheckboxListTile(
                    dense: true,
                    value: checked,
                    title: Text(
                      '${st.pin} • ${st.name}',
                      style: AppTheme.tabular(
                        const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    subtitle: Text(
                      'Y${st.year} ${st.branch} ${st.classSection}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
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
      width: 118,
      child: AppSelectField<String?>(
        label: label,
        value: value,
        compact: true,
        options: [
          const AppSelectOption<String?>(value: null, label: 'All'),
          ...items.map((e) => AppSelectOption<String?>(value: e, label: e)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}
