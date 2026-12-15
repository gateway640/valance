import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../../core/database/app_database.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/media_store.dart';
import '../../../core/utils/phone_normalizer.dart';
import '../../../core/widgets/common_states.dart';
import '../../../core/widgets/local_image.dart';
import '../../../core/widgets/smooth_ui.dart';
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
            'Imported ${summary.inserted} new, updated ${summary.updated} existing (${summary.photosMatched} photos matched).',
          ),
        ),
      );
    }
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
            'Sample data ready: ${summary.inserted} added, ${summary.updated} updated.',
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
          PopupMenuButton<String>(
            tooltip: 'Sample student tools',
            icon: const Icon(CupertinoIcons.arrow_down_doc),
            onSelected: (value) async {
              if (value == 'csv') {
                await downloadSampleStudentFile(context, xlsx: false);
              } else if (value == 'xlsx') {
                await downloadSampleStudentFile(context, xlsx: true);
              } else if (value == 'seed') {
                await _loadSampleStudents();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'csv',
                child: ListTile(
                  leading: Icon(CupertinoIcons.arrow_down_doc),
                  title: Text('Download Sample CSV'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'xlsx',
                child: ListTile(
                  leading: Icon(CupertinoIcons.table),
                  title: Text('Download Sample Excel'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'seed',
                child: ListTile(
                  leading: Icon(CupertinoIcons.person_badge_plus),
                  title: Text('Load 12 Sample Students'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: FilledButton.tonalIcon(
              onPressed: _openImportDialog,
              icon: const Icon(CupertinoIcons.cloud_upload, size: 18),
              label: const Text('Import'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditStudent(),
        icon: const Icon(CupertinoIcons.person_add),
        label: const Text('Add Student'),
      ),
      body: ResponsiveBody(
        child: Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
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
                        color: AppTheme.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(
                        children: [
                          const CupertinoActivityIndicator(radius: 9),
                          const SizedBox(width: AppSpace.sm),
                          Text(
                            'Loading sample students...',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w600,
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
        loadingLabel: 'Loading students...',
        onRetry: () => ref.invalidate(studentsStreamProvider),
        builder: (allStudents) {
          if (allStudents.isEmpty) {
            return SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const EmptyStateView(
                          icon: Icons.people_outline,
                          title: 'No students added yet',
                          subtitle:
                              'Download the sample CSV/Excel file to see the format, edit it, and upload it back — or load the 12 sample students in one tap.',
                          actionLabel: 'Import CSV / Excel',
                          onAction: null,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          alignment: WrapAlignment.center,
                          children: [
                            FilledButton.icon(
                              onPressed: _openImportDialog,
                              icon: const Icon(Icons.upload_file),
                              label: const Text('Import CSV / Excel'),
                            ),
                            FilledButton.tonalIcon(
                              onPressed: _loadSampleStudents,
                              icon: const Icon(Icons.group_add_outlined),
                              label: const Text('Load 12 Sample Students'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => downloadSampleStudentFile(
                                context,
                                xlsx: false,
                              ),
                              icon: const Icon(Icons.download),
                              label: const Text('Sample CSV'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => downloadSampleStudentFile(
                                context,
                                xlsx: true,
                              ),
                              icon: const Icon(Icons.table_view_outlined),
                              label: const Text('Sample Excel'),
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
            if (_filterYear != null && s.year != _filterYear) return false;
            if (_filterBranch != null && s.branch != _filterBranch) return false;
            if (_filterSection != null && s.classSection != _filterSection) {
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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Search by PIN or Name',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (v) => setState(() => _searchQuery = v.trim()),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    _FilterDropdown(
                      label: 'Year',
                      value: _filterYear,
                      options: years,
                      onChanged: (v) => setState(() => _filterYear = v),
                    ),
                    const SizedBox(width: 8),
                    _FilterDropdown(
                      label: 'Branch',
                      value: _filterBranch,
                      options: branches,
                      onChanged: (v) => setState(() => _filterBranch = v),
                    ),
                    const SizedBox(width: 8),
                    _FilterDropdown(
                      label: 'Section',
                      value: _filterSection,
                      options: sections,
                      onChanged: (v) => setState(() => _filterSection = v),
                    ),
                    if (_filterYear != null ||
                        _filterBranch != null ||
                        _filterSection != null) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () => setState(() {
                          _filterYear = null;
                          _filterBranch = null;
                          _filterSection = null;
                        }),
                        child: const Text('Clear Filters'),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Showing ${filtered.length} of ${allStudents.length} students',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(child: Text('No matching students'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final s = filtered[index];
                          return Card(
                            child: ListTile(
                              onTap: () => _openEditStudent(s),
                              leading: StoredMediaAvatar(
                                path: s.photoPath,
                                radius: 20,
                                fallback: Text(
                                  s.name.isEmpty
                                      ? '?'
                                      : s.name[0].toUpperCase(),
                                ),
                              ),
                              title: Text(
                                '${s.pin} — ${s.name}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                'Y${s.year} • ${s.branch} • Sec ${s.classSection}  |  ${s.parentPhone.isEmpty ? "No WhatsApp" : s.parentPhone}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    s.consent
                                        ? Icons.verified_user_outlined
                                        : Icons.notifications_off_outlined,
                                    size: 18,
                                    color: s.consent
                                        ? Colors.green
                                        : Colors.grey,
                                  ),
                                  const SizedBox(width: 6),
                                  const Icon(Icons.edit_outlined, size: 18),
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
      width: 130,
      child: DropdownButtonFormField<String?>(
        initialValue: value,
        isDense: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('All')),
          ...options.map(
            (o) => DropdownMenuItem<String?>(value: o, child: Text(o)),
          ),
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
          const SnackBar(content: Text('Unsupported image format. Please choose PNG or JPG.')),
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
    return AlertDialog(
      title: Text(widget.student == null ? 'Add Student' : 'Edit Student'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    StoredMediaAvatar(
                      path: _photoPath,
                      previewBytes: _photoPreviewBytes,
                      radius: 26,
                      fallback: const Icon(Icons.person_outline),
                    ),
                    const SizedBox(width: 12),
                    TextButton.icon(
                      onPressed: _pickPhoto,
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text('Optional Photo'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _pinCtrl,
                  decoration: const InputDecoration(
                    labelText: 'PIN / Roll Number *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'PIN is required' : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Full Name *',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? 'Name is required' : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _yearCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Year',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _branchCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Branch',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _sectionCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Section',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _phoneCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Parent WhatsApp (10 digits)',
                    hintText: '9000000001',
                    border: OutlineInputBorder(),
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
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Parent WhatsApp Consent'),
                  value: _consent,
                  onChanged: (v) => setState(() => _consent = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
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
