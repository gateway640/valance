import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/smooth_ui.dart';
import 'settings_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _templateCtrl = TextEditingController();
  bool _templateLoaded = false;

  @override
  void dispose() {
    _templateCtrl.dispose();
    super.dispose();
  }

  Future<String?> _askPassphrase({required String title, required String hint}) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'Passphrase (min 4 chars)',
            hintText: hint,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportBackup() async {
    final pass = await _askPassphrase(
      title: 'Encrypt Backup',
      hint: 'Enter a strong passphrase to remember',
    );
    if (pass == null || pass.length < 4) {
      if (pass != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Passphrase must be at least 4 characters.')),
        );
      }
      return;
    }

    try {
      final bytes = await ref
          .read(settingsControllerProvider.notifier)
          .exportEncryptedBackup(pass);
      final name =
          'valance_omr_${DateTime.now().millisecondsSinceEpoch}.omrbackup';
      await FilePicker.saveFile(
        fileName: name,
        bytes: bytes,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Encrypted backup exported.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup export failed: $e')),
        );
      }
    }
  }

  Future<void> _restoreBackup() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.any,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();

      final pass = await _askPassphrase(
        title: 'Decrypt & Restore Backup',
        hint: 'Enter the backup passphrase',
      );
      if (pass == null || pass.isEmpty) return;

      await ref
          .read(settingsControllerProvider.notifier)
          .restoreEncryptedBackup(bytes: bytes, passphrase: pass);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup restored cleanly.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restore failed: $e')),
        );
      }
    }
  }

  Future<void> _configurePin() async {
    final pinCtrl = TextEditingController();
    bool bio = false;
    final canBio = await ref.read(appLockServiceProvider).canUseBiometrics();
    if (!mounted) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Set App Lock PIN'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: '4–8 digit PIN',
                  border: OutlineInputBorder(),
                ),
              ),
              if (canBio)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Also allow fingerprint / device unlock'),
                  value: bio,
                  onChanged: (v) => setLocal(() => bio = v),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Enable'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(appLockServiceProvider).enableWithPin(
              pin: pinCtrl.text,
              biometricEnabled: bio,
            );
        ref.invalidate(appLockConfigProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('App lock enabled.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Invalid PIN: $e')),
          );
        }
      }
    }
  }

  Future<void> _confirmDeleteAllData() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete All App Data?'),
        content: const Text(
          'This permanently deletes college info, all students, exams, scanned sheet images, results, and settings from this device. Export a backup first if needed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await deleteAllAppData(ref);
        ref.invalidate(appLockConfigProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('All data deleted.')),
          );
          context.go('/');
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not delete data: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final templateAsync = ref.watch(whatsAppTemplateProvider);
    final lockAsync = ref.watch(appLockConfigProvider);
    final settingsState = ref.watch(settingsControllerProvider);

    if (!_templateLoaded && templateAsync.value != null) {
      _templateLoaded = true;
      _templateCtrl.text = templateAsync.value!;
    }

    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.md),
          children: [
            if (settingsState.isLoading)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.sm),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: const LinearProgressIndicator(minHeight: 5),
                ),
              ),

            // Fixed College Info (Non-editable)
            const CollegeBrandHeader(compact: true),
            const SizedBox(height: AppSpace.sm),

          // WhatsApp Template
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'WhatsApp Message Template',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _templateCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final token in const [
                        '{student}',
                        '{pin}',
                        '{score}',
                        '{max}',
                        '{exam}',
                        '{date}',
                        '{college}',
                      ])
                        ActionChip(
                          label: Text(token),
                          onPressed: () {
                            _templateCtrl.text =
                                '${_templateCtrl.text} $token'.trim();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: () async {
                          await ref
                              .read(whatsAppTemplateProvider.notifier)
                              .saveTemplate(_templateCtrl.text);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('WhatsApp template saved.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.save),
                        label: const Text('Save Template'),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          _templateCtrl.text =
                              AppConstants.defaultWhatsAppTemplate;
                          await ref
                              .read(whatsAppTemplateProvider.notifier)
                              .resetDefault();
                        },
                        child: const Text('Reset Default'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // App Lock
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'App Lock & Privacy',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  lockAsync.when(
                    data: (cfg) => Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cfg.enabled
                              ? 'App lock is ENABLED${cfg.biometricEnabled ? " (PIN + Biometrics)" : " (PIN)"}'
                              : 'App lock is currently OFF',
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: _configurePin,
                              icon: const Icon(Icons.lock_outline),
                              label: Text(
                                cfg.enabled ? 'Change PIN' : 'Enable App Lock',
                              ),
                            ),
                            if (cfg.enabled)
                              OutlinedButton(
                                onPressed: () async {
                                  await ref
                                      .read(appLockServiceProvider)
                                      .disableLock();
                                  ref.invalidate(appLockConfigProvider);
                                },
                                child: const Text('Disable'),
                              ),
                          ],
                        ),
                      ],
                    ),
                    loading: () => const CircularProgressIndicator(),
                    error: (e, _) => Text('Lock error: $e'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Encrypted Backup & Restore
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Encrypted Backup & Restore',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Exports AES-GCM encrypted database, student photos, and scanned sheet images.',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed:
                            settingsState.isLoading ? null : _exportBackup,
                        icon: const Icon(Icons.enhanced_encryption_outlined),
                        label: const Text('Export Encrypted Backup'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            settingsState.isLoading ? null : _restoreBackup,
                        icon: const Icon(Icons.restore_page_outlined),
                        label: const Text('Restore Backup'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Delete All Data
          Card(
            color: cs.errorContainer.withValues(alpha: 0.4),
            child: ListTile(
              leading: Icon(Icons.delete_forever_outlined, color: cs.error),
              title: Text(
                'Delete All Data',
                style: TextStyle(color: cs.error, fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'Permanently erase all exams, students, scans, and files.',
              ),
              onTap: _confirmDeleteAllData,
            ),
          ),
        ],
        ),
      ),
    );
  }
}
