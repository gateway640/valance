import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

import '../../../core/widgets/local_image.dart';
import '../presentation/college_controller.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key, this.isEditing = false});

  final bool isEditing;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  String? _logoPath;
  Uint8List? _logoPreviewBytes;
  bool _initialized = false;
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLogo() async {
    try {
      Uint8List? bytes;
      String fileName = 'logo.png';

      if (kIsWeb ||
          !(defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        final picked = await FilePicker.pickFile(
          type: FileType.image,
          dialogTitle: 'Select College Logo',
        );
        if (picked == null) return;
        fileName = picked.name;
        bytes = await picked.readAsBytes();
      } else {
        final picked = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 800,
          maxHeight: 800,
        );
        if (picked == null) return;
        fileName = picked.name;
        bytes = await picked.readAsBytes();
      }

      if (!await isDecodableImageBytes(bytes)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unsupported image format. Please choose PNG, JPG, or WebP.'),
          ),
        );
        return;
      }

      final ext = p.extension(fileName).replaceFirst('.', '').toLowerCase();
      final savedPath = await ref.read(collegeControllerProvider.notifier).saveLogoBytes(
            bytes,
            ext: ext.isEmpty ? 'png' : ext,
          );
      if (!mounted) return;
      setState(() {
        _logoPath = savedPath;
        _logoPreviewBytes = bytes;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load logo: $e')),
      );
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(collegeControllerProvider.notifier).saveCollege(
            name: _nameCtrl.text,
            address: _addressCtrl.text,
            logoPath: _logoPath,
          );
      if (!mounted) return;
      if (widget.isEditing) {
        context.pop();
      } else {
        context.go('/');
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save college: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final collegeAsync = ref.watch(collegeStreamProvider);
    final existing = collegeAsync.value;
    if (!_initialized && existing != null) {
      _initialized = true;
      _nameCtrl.text = existing.name;
      _addressCtrl.text = existing.address;
      _logoPath = existing.logoPath;
    }

    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'College Details' : 'Set Up Your College'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            StoredMediaAvatar(
                              path: _logoPath,
                              previewBytes: _logoPreviewBytes,
                              radius: 44,
                              backgroundColor: cs.primaryContainer,
                              fallback: Icon(
                                Icons.school,
                                size: 42,
                                color: cs.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 12,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: _saving ? null : _pickLogo,
                                  icon: const Icon(Icons.image_outlined),
                                  label: Text(
                                    _logoPath == null ? 'Choose Logo' : 'Change Logo',
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : () async {
                                          final messenger = ScaffoldMessenger.of(context);
                                          try {
                                            final data = await rootBundle.load(
                                              'assets/images/nri_logo.png',
                                            );
                                            final bytes = data.buffer.asUint8List();
                                            final savedPath = await ref
                                                .read(collegeControllerProvider.notifier)
                                                .saveLogoBytes(bytes, ext: 'png');
                                            if (!mounted) return;
                                            setState(() {
                                              _logoPath = savedPath;
                                              _logoPreviewBytes = bytes;
                                              if (_nameCtrl.text.trim().isEmpty) {
                                                _nameCtrl.text = 'NRI JUNIOR COLLEGES';
                                              }
                                            });
                                          } catch (e) {
                                            if (!mounted) return;
                                            messenger.showSnackBar(
                                              SnackBar(content: Text('Could not load preset logo: $e')),
                                            );
                                          }
                                        },
                                  icon: const Icon(Icons.auto_fix_high_outlined),
                                  label: const Text('Use NRI Logo'),
                                ),
                                if (_logoPath != null)
                                  TextButton.icon(
                                    onPressed: _saving
                                        ? null
                                        : () => setState(() {
                                              _logoPath = null;
                                              _logoPreviewBytes = null;
                                            }),
                                    icon: const Icon(Icons.delete_outline),
                                    label: const Text('Remove'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Printed at the top of every OMR sheet and result PDF.',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: cs.onSurfaceVariant),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'College Name *',
                        hintText: 'e.g. Sri Venkateswara Engineering College',
                        prefixIcon: Icon(Icons.account_balance_outlined),
                        border: OutlineInputBorder(),
                      ),
                      textCapitalization: TextCapitalization.words,
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) {
                          return 'Please enter your college name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _addressCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Address (Optional)',
                        hintText: 'City, State, Pin Code',
                        prefixIcon: Icon(Icons.location_on_outlined),
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _save,
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.check_circle_outline),
                        label: Text(
                          widget.isEditing ? 'Save Changes' : 'Save & Continue',
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
