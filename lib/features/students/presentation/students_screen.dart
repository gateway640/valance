import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/media_store.dart';
import '../../../core/utils/money_marks.dart';
import '../../../core/utils/phone_normalizer.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/local_image.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../results/data/results_repository.dart';
import '../../results/domain/results_exporter.dart';
import '../data/student_repository.dart';
import 'student_import_dialog.dart';
import 'students_controller.dart';

class StudentsScreen extends ConsumerStatefulWidget {
  const StudentsScreen({super.key});

  @override
  ConsumerState<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends ConsumerState<StudentsScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _filterYear;
  String? _filterBranch;
  String? _filterSection;
  bool _loadingSample = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _openImportDialog() async {
    final summary = await showDialog<StudentImportSummary>(
      context: context,
      builder: (_) => const StudentImportDialog(),
    );
    if (summary != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${summary.inserted} new, updated ${summary.updated} existing (${summary.photosMatched} photos matched)',
          ),
        ),
      );
    }
  }

  Future<void> _openStudentAnalyticsSheet(Student s) async {
    final historyFuture = ref.read(resultsRepositoryProvider).getStudentHistory(
          studentId: s.id,
          pin: s.pin,
        );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        expand: false,
        builder: (_, scrollCtrl) => SafeArea(
          child: FutureBuilder<List<StudentHistoryEntry>>(
            future: historyFuture,
            builder: (_, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.all(AppSpace.xl),
                  child: SmoothLoadingView(label: 'Loading student analytics'),
                );
              }
              final entries = snap.data ?? const [];
              final avgPct = entries.isEmpty
                  ? 0.0
                  : entries.map((e) => e.percent).reduce((a, b) => a + b) /
                      entries.length;
              final bestRank = entries.isEmpty
                  ? 0
                  : entries
                      .map((e) => e.rank)
                      .reduce((a, b) => a < b ? a : b);

              var bestIdx = 0;
              for (var i = 1; i < entries.length; i++) {
                if (entries[i].percent > entries[bestIdx].percent) bestIdx = i;
              }

              return ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.md,
                  0,
                  AppSpace.md,
                  AppSpace.lg,
                ),
                children: [
                  Text(
                    s.name,
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  Text(
                    '${s.pin} • Y${s.year} ${s.branch} ${s.classSection}',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpace.md),
                  if (entries.isEmpty)
                    const AppCard(
                      radius: AppRadius.lg,
                      child: EmptyStateView(
                        icon: LucideIcons.chartColumn,
                        title: 'No exam records yet',
                        subtitle:
                            'Scan this student in an exam to see marks trend, rankings, and CSV history.',
                      ),
                    )
                  else ...[
                    AppCard(
                      radius: AppRadius.lg,
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Column(
                        children: [
                          SemiCircularGauge(
                            progress: (avgPct / 100.0).clamp(0.0, 1.0),
                            valueText: '${avgPct.toStringAsFixed(0)}%',
                            label: 'Average across ${entries.length} exam(s)',
                            size: 142,
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Wrap(
                            spacing: AppSpace.xs,
                            runSpacing: AppSpace.xs,
                            children: [
                              AppStatusTag(
                                label: 'Exams: ${entries.length}',
                                foreground: AppTheme.indigo,
                                background: AppTheme.indigoSoft,
                              ),
                              AppStatusTag(
                                label: 'Best Rank: #$bestRank',
                                foreground: const Color(0xFF365314),
                                background: AppTheme.limeSoft,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    AppCard(
                      radius: AppRadius.lg,
                      padding: const EdgeInsets.all(AppSpace.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Score progression',
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpace.sm),
                          CapsuleBarChart(
                            height: 118,
                            items: [
                              for (var i = 0; i < entries.length; i++)
                                (
                                  label: entries[i].examName.length > 8
                                      ? entries[i].examName.substring(0, 8)
                                      : entries[i].examName,
                                  fraction:
                                      (entries[i].percent / 100.0).clamp(0.0, 1.0),
                                  tooltip:
                                      '${entries[i].percent.toStringAsFixed(0)}%',
                                  highlight: i == bestIdx,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final csv = ResultsExporter.toStudentHistoryCsv(
                                pin: s.pin,
                                studentName: s.name,
                                entries: entries,
                              );
                              final safePin = s.pin
                                  .replaceAll(RegExp(r'[^A-Za-z0-9_\-]+'), '_');
                              final fileName = '${safePin}_marks_history.csv';
                              final bytes = Uint8List.fromList(utf8.encode(csv));
                              final path = await FilePicker.saveFile(
                                fileName: fileName,
                                bytes: bytes,
                                mimeType: 'text/csv',
                              );
                              if (path == null) {
                                await SharePlus.instance.share(
                                  ShareParams(
                                    files: [
                                      XFile.fromData(
                                        bytes,
                                        mimeType: 'text/csv',
                                        name: fileName,
                                      ),
                                    ],
                                    subject: fileName,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(LucideIcons.download, size: 16),
                            label: const Text('Download History CSV'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm),
                    for (final entry in entries.reversed)
                      AppCard(
                        margin: const EdgeInsets.only(bottom: AppSpace.xs),
                        child: ListTile(
                          onTap: () {
                            Navigator.of(ctx).pop();
                            context.push('/sheet-viewer/${entry.examStudentId}');
                          },
                          title: Text(
                            entry.examName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${DateFormat('dd MMM yyyy').format(entry.examDate)} • Rank #${entry.rank}/${entry.totalAppeared}',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                          trailing: Text(
                            '${MarksUtils.formatHundredths(entry.scoreHundredths)}/${MarksUtils.formatHundredths(entry.maxScoreHundredths)} (${entry.percent.toStringAsFixed(0)}%)',
                            style: AppTheme.tabular(
                              const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _loadSampleStudents() async {
    if (_loadingSample) return;
    setState(() => _loadingSample = true);
    try {
      final summary = await ref
          .read(studentsControllerProvider.notifier)
          .loadSampleStudents();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sample data ready: ${summary.inserted} added, ${summary.updated} updated',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load sample students: $e')),
      );
    } finally {
      if (mounted) setState(() => _loadingSample = false);
    }
  }

  Future<void> _openEditStudent([Student? student]) async {
    await showDialog<void>(
      context: context,
      builder: (_) => _EditStudentDialog(student: student),
    );
  }

  @override
  Widget build(BuildContext context) {
    final studentsAsync = ref.watch(studentsStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Students'),
        actions: [
          AppActionMenu<String>(
            tooltip: 'Student roster tools',
            icon: LucideIcons.download,
            onSelected: (value) async {
              if (value == 'csv') {
                await downloadSampleStudentFile(context, xlsx: false);
              } else if (value == 'xlsx') {
                await downloadSampleStudentFile(context, xlsx: true);
              } else if (value == 'seed') {
                await _loadSampleStudents();
              }
            },
            entries: const [
              AppMenuEntry(
                value: 'csv',
                label: 'Download sample CSV',
                icon: LucideIcons.fileText,
              ),
              AppMenuEntry(
                value: 'xlsx',
                label: 'Download sample Excel',
                icon: LucideIcons.fileSpreadsheet,
              ),
              AppMenuEntry(
                value: 'seed',
                label: 'Load 12 sample students',
                icon: LucideIcons.userPlus,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.md),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              onPressed: _openImportDialog,
              icon: const Icon(LucideIcons.upload, size: 16),
              label: const Text('Import'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditStudent(),
        icon: const Icon(LucideIcons.userPlus, size: 19),
        label: const Text('Add Student'),
      ),
      body: ResponsiveBody(
        child: Column(
          children: [
            AnimatedSwitcher(
              duration: AppTheme.midDuration,
              child: _loadingSample
                  ? Container(
                      key: const ValueKey('sample-loading'),
                      margin: const EdgeInsets.fromLTRB(
                        AppSpace.md,
                        AppSpace.xs,
                        AppSpace.md,
                        AppSpace.xs,
                      ),
                      padding: const EdgeInsets.all(AppSpace.sm),
                      decoration: BoxDecoration(
                        color: AppTheme.limeSoft,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: AppTheme.lime.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppTheme.lime,
                            ),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Text(
                            'Loading sample students',
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppTheme.textPrimary,
                                      fontWeight: FontWeight.w500,
                                    ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Expanded(
              child: AsyncBody<List<Student>>(
                value: studentsAsync,
                loadingLabel: 'Loading students',
                onRetry: () => ref.invalidate(studentsStreamProvider),
                builder: (allStudents) {
                  if (allStudents.isEmpty) {
                    return SingleChildScrollView(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpace.xl),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const EmptyStateView(
                                  icon: LucideIcons.users,
                                  title: 'No students added yet',
                                  subtitle:
                                      'Download the sample CSV or Excel file to see the format, edit it, and upload it back — or load 12 sample students in one tap.',
                                  actionLabel: null,
                                  onAction: null,
                                ),
                                const SizedBox(height: AppSpace.xs),
                                Wrap(
                                  spacing: AppSpace.xs,
                                  runSpacing: AppSpace.xs,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    FilledButton.icon(
                                      onPressed: _openImportDialog,
                                      icon: const Icon(
                                        LucideIcons.upload,
                                        size: 17,
                                      ),
                                      label: const Text('Import CSV / Excel'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: _loadSampleStudents,
                                      icon: const Icon(
                                        LucideIcons.userPlus,
                                        size: 17,
                                      ),
                                      label: const Text('Load Sample 12'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () =>
                                          downloadSampleStudentFile(
                                        context,
                                        xlsx: false,
                                      ),
                                      icon: const Icon(
                                        LucideIcons.download,
                                        size: 17,
                                      ),
                                      label: const Text('Sample CSV'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  final years = allStudents
                      .map((s) => s.year)
                      .where((y) => y.isNotEmpty)
                      .toSet()
                      .toList()
                    ..sort();
                  final branches = allStudents
                      .map((s) => s.branch)
                      .where((b) => b.isNotEmpty)
                      .toSet()
                      .toList()
                    ..sort();
                  final sections = allStudents
                      .map((s) => s.classSection)
                      .where((sec) => sec.isNotEmpty)
                      .toSet()
                      .toList()
                    ..sort();

                  final filtered = allStudents.where((s) {
                    if (_filterYear != null && s.year != _filterYear) {
                      return false;
                    }
                    if (_filterBranch != null && s.branch != _filterBranch) {
                      return false;
                    }
                    if (_filterSection != null &&
                        s.classSection != _filterSection) {
                      return false;
                    }
                    if (_searchQuery.isNotEmpty) {
                      final q = _searchQuery.toLowerCase();
                      return s.pin.toLowerCase().contains(q) ||
                          s.name.toLowerCase().contains(q);
                    }
                    return true;
                  }).toList();

                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpace.md,
                          AppSpace.sm,
                          AppSpace.md,
                          AppSpace.xs,
                        ),
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            hintText: 'Search by PIN or name',
                            prefixIcon:
                                const Icon(LucideIcons.search, size: 18),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(
                                      LucideIcons.x,
                                      size: 18,
                                    ),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                          ),
                          onChanged: (v) =>
                              setState(() => _searchQuery = v.trim()),
                        ),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.md,
                        ),
                        child: Row(
                          children: [
                            _FilterDropdown(
                              label: 'Year',
                              value: _filterYear,
                              options: years,
                              onChanged: (v) => setState(() => _filterYear = v),
                            ),
                            const SizedBox(width: AppSpace.xs),
                            _FilterDropdown(
                              label: 'Branch',
                              value: _filterBranch,
                              options: branches,
                              onChanged: (v) =>
                                  setState(() => _filterBranch = v),
                            ),
                            const SizedBox(width: AppSpace.xs),
                            _FilterDropdown(
                              label: 'Section',
                              value: _filterSection,
                              options: sections,
                              onChanged: (v) =>
                                  setState(() => _filterSection = v),
                            ),
                            if (_filterYear != null ||
                                _filterBranch != null ||
                                _filterSection != null) ...[
                              const SizedBox(width: AppSpace.xs),
                              TextButton(
                                onPressed: () => setState(() {
                                  _filterYear = null;
                                  _filterBranch = null;
                                  _filterSection = null;
                                }),
                                child: const Text('Clear'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.md,
                          vertical: AppSpace.xs,
                        ),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Showing ${filtered.length} of ${allStudents.length} students',
                            style: AppTheme.tabular(
                              Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  'No matching students',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpace.md,
                                  AppSpace.xxs,
                                  AppSpace.md,
                                  88,
                                ),
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: AppSpace.xs),
                                itemBuilder: (context, index) {
                                  final s = filtered[index];
                                  return AppCard(
                                    child: ListTile(
                                      onTap: () => _openEditStudent(s),
                                      leading: StoredMediaAvatar(
                                        path: s.photoPath,
                                        radius: 20,
                                        backgroundColor: AppTheme.indigoSoft,
                                        fallback: Text(
                                          s.name.isEmpty
                                              ? '?'
                                              : s.name[0].toUpperCase(),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                            color: AppTheme.indigo,
                                          ),
                                        ),
                                      ),
                                      title: Text(
                                        '${s.pin} — ${s.name}',
                                        style: AppTheme.tabular(
                                          Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                      ),
                                      subtitle: Text(
                                        'Y${s.year} • ${s.branch} • Sec ${s.classSection}  |  ${s.parentPhone.isEmpty ? "No WhatsApp" : s.parentPhone}',
                                        style: AppTheme.tabular(
                                          Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ),
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          AppIconBadge(
                                            icon: s.consent
                                                ? LucideIcons.shieldCheck
                                                : LucideIcons.bellOff,
                                            color: s.consent
                                                ? const Color(0xFF365314)
                                                : AppTheme.textMuted,
                                            background: s.consent
                                                ? AppTheme.limeSoft
                                                : AppTheme.surfaceMuted,
                                            size: 28,
                                            iconSize: 14,
                                          ),
                                          const SizedBox(width: 2),
                                          IconButton(
                                            tooltip: 'Student analytics',
                                            padding: EdgeInsets.zero,
                                            constraints:
                                                const BoxConstraints.tightFor(
                                              width: 30,
                                              height: 30,
                                            ),
                                            icon: const Icon(
                                              LucideIcons.chartColumn,
                                              size: 16,
                                              color: AppTheme.indigo,
                                            ),
                                            onPressed: () =>
                                                _openStudentAnalyticsSheet(s),
                                          ),
                                          const Icon(
                                            LucideIcons.pencil,
                                            size: 15,
                                            color: AppTheme.textMuted,
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 124,
      child: AppSelectField<String?>(
        label: label,
        value: value,
        compact: true,
        options: [
          const AppSelectOption<String?>(value: null, label: 'All'),
          ...options.map((o) => AppSelectOption<String?>(value: o, label: o)),
        ],
        onChanged: onChanged,
      ),
    );
  }
}

class _EditStudentDialog extends ConsumerStatefulWidget {
  const _EditStudentDialog({this.student});
  final Student? student;

  @override
  ConsumerState<_EditStudentDialog> createState() => _EditStudentDialogState();
}

class _EditStudentDialogState extends ConsumerState<_EditStudentDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _pinCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _yearCtrl;
  late final TextEditingController _branchCtrl;
  late final TextEditingController _sectionCtrl;
  late final TextEditingController _phoneCtrl;
  late bool _consent;
  String? _photoPath;
  Uint8List? _photoPreviewBytes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final s = widget.student;
    _pinCtrl = TextEditingController(text: s?.pin ?? '');
    _nameCtrl = TextEditingController(text: s?.name ?? '');
    _yearCtrl = TextEditingController(text: s?.year ?? '');
    _branchCtrl = TextEditingController(text: s?.branch ?? '');
    _sectionCtrl = TextEditingController(text: s?.classSection ?? '');
    _phoneCtrl = TextEditingController(text: s?.parentPhone ?? '');
    _consent = s?.consent ?? false;
    _photoPath = s?.photoPath;
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _nameCtrl.dispose();
    _yearCtrl.dispose();
    _branchCtrl.dispose();
    _sectionCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      Uint8List bytes;
      String name = 'photo.jpg';
      if (kIsWeb ||
          !(defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final picked = await FilePicker.pickFile(type: FileType.image);
        if (picked == null) return;
        name = picked.name;
        bytes = await picked.readAsBytes();
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 600,
          maxHeight: 800,
        );
        if (picked == null) return;
        name = picked.name;
        bytes = await picked.readAsBytes();
      }
      if (!await isDecodableImageBytes(bytes)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unsupported image format. Choose PNG or JPG.'),
          ),
        );
        return;
      }
      final ext = p.extension(name).isEmpty ? '.jpg' : p.extension(name);
      final savedPath = await MediaStore.saveBytes(
        category: 'photos',
        filename: 'student_${DateTime.now().millisecondsSinceEpoch}$ext',
        bytes: bytes,
      );
      if (mounted) {
        setState(() {
          _photoPath = savedPath;
          _photoPreviewBytes = bytes;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick photo: $e')),
        );
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    var normPhone = '';
    if (_phoneCtrl.text.trim().isNotEmpty) {
      final norm = PhoneNormalizer.normalizeIndianMobile(_phoneCtrl.text);
      if (norm == null) return;
      normPhone = norm;
    }

    setState(() => _saving = true);
    try {
      await ref.read(studentsControllerProvider.notifier).saveStudent(
            id: widget.student?.id,
            pin: _pinCtrl.text,
            name: _nameCtrl.text,
            year: _yearCtrl.text,
            branch: _branchCtrl.text,
            classSection: _sectionCtrl.text,
            parentPhone: normPhone,
            consent: _consent,
            photoPath: _photoPath,
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save student: $e')),
      );
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: widget.student == null ? 'Add student' : 'Edit student',
      maxWidth: 440,
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                StoredMediaAvatar(
                  path: _photoPath,
                  previewBytes: _photoPreviewBytes,
                  radius: 24,
                  fallback: const Icon(LucideIcons.user),
                ),
                const SizedBox(width: AppSpace.sm),
                OutlinedButton.icon(
                  onPressed: _pickPhoto,
                  icon: const Icon(LucideIcons.camera, size: 17),
                  label: const Text('Optional photo'),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.sm),
            TextFormField(
              controller: _pinCtrl,
              decoration: const InputDecoration(
                labelText: 'PIN / Roll number',
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'PIN is required' : null,
            ),
            const SizedBox(height: AppSpace.xs),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Full name',
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Name is required' : null,
            ),
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _yearCtrl,
                    decoration: const InputDecoration(labelText: 'Year'),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: TextFormField(
                    controller: _branchCtrl,
                    decoration: const InputDecoration(labelText: 'Branch'),
                  ),
                ),
                const SizedBox(width: AppSpace.xs),
                Expanded(
                  child: TextFormField(
                    controller: _sectionCtrl,
                    decoration: const InputDecoration(labelText: 'Section'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.xs),
            TextFormField(
              controller: _phoneCtrl,
              decoration: const InputDecoration(
                labelText: 'Parent WhatsApp (10 digits)',
                hintText: '9000000001',
              ),
              keyboardType: TextInputType.phone,
              validator: (v) {
                final raw = v?.trim() ?? '';
                if (raw.isEmpty) {
                  return _consent
                      ? 'WhatsApp number required when consent is on'
                      : null;
                }
                if (PhoneNormalizer.normalizeIndianMobile(raw) == null) {
                  return 'Enter valid 10-digit Indian mobile (starts 6-9)';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpace.xxs),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Parent WhatsApp consent',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
              ),
              value: _consent,
              onChanged: (v) => setState(() => _consent = v),
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
