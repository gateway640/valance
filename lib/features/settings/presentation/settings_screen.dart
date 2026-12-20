import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../app/providers.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_controls.dart';
import '../../../core/widgets/smooth_ui.dart';
import '../../exams/presentation/exam_share_dialogs.dart';
import '../../question_papers/data/openrouter_service.dart';
import '../../question_papers/presentation/question_papers_controller.dart';
import 'settings_controller.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _templateCtrl = TextEditingController();
  final _apiKeyCtrl = TextEditingController();
  final _modelCtrl = TextEditingController();
  bool _templateLoaded = false;
  bool _aiLoaded = false;
  bool _obscureKey = true;
  bool _testingAi = false;

  @override
  void dispose() {
    _templateCtrl.dispose();
    _apiKeyCtrl.dispose();
    _modelCtrl.dispose();
    super.dispose();
  }

  Future<String?> _askPassphrase({required String title, required String hint}) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        title: title,
        content: TextField(
          controller: ctrl,
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'Passphrase (min 4 chars)',
            hintText: hint,
          ),
        ),
        actions: [
          OutlinedButton(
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
      title: 'Encrypt backup',
      hint: 'Enter a passphrase to remember',
    );
    if (pass == null || pass.length < 4) {
      if (pass != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Passphrase must be at least 4 characters'),
          ),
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
          const SnackBar(content: Text('Encrypted backup exported')),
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
      final picked = await FilePicker.pickFile(type: FileType.any);
      if (picked == null) return;
      final bytes = await picked.readAsBytes();

      final pass = await _askPassphrase(
        title: 'Decrypt & restore backup',
        hint: 'Enter the backup passphrase',
      );
      if (pass == null || pass.isEmpty) return;

      await ref
          .read(settingsControllerProvider.notifier)
          .restoreEncryptedBackup(bytes: bytes, passphrase: pass);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Backup restored cleanly')),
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
        builder: (ctx, setLocal) => AppDialog(
          title: 'Set app lock PIN',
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
                ),
              ),
              if (canBio)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Allow fingerprint or device unlock',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                  ),
                  value: bio,
                  onChanged: (v) => setLocal(() => bio = v),
                ),
            ],
          ),
          actions: [
            OutlinedButton(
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
            const SnackBar(content: Text('App lock enabled')),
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
    final confirm = await showAppConfirmDialog(
      context: context,
      title: 'Delete all app data',
      message:
          'This permanently deletes college info, students, exams, scanned sheet images, results, and settings from this device.',
      confirmLabel: 'Delete everything',
      destructive: true,
    );
    if (confirm) {
      try {
        await deleteAllAppData(ref);
        ref.invalidate(appLockConfigProvider);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('All data deleted')),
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
    final aiConfigAsync = ref.watch(openRouterConfigProvider);
    final lockAsync = ref.watch(appLockConfigProvider);
    final settingsState = ref.watch(settingsControllerProvider);

    if (!_templateLoaded && templateAsync.value != null) {
      _templateLoaded = true;
      _templateCtrl.text = templateAsync.value!;
    }
    if (!_aiLoaded && aiConfigAsync.value != null) {
      _aiLoaded = true;
      _apiKeyCtrl.text = aiConfigAsync.value!.apiKey;
      _modelCtrl.text = aiConfigAsync.value!.model;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ResponsiveBody(
        child: ListView(
          padding: const EdgeInsets.all(AppSpace.md),
          children: [
            if (settingsState.isLoading)
              const Padding(
                padding: EdgeInsets.only(bottom: AppSpace.sm),
                child: LinearProgressIndicator(minHeight: 3),
              ),

            const CollegeBrandHeader(compact: true),
            const SizedBox(height: AppSpace.sm),

            // Shared exam package import
            Container(
              decoration: AppTheme.cardDecoration(radius: AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const AppIconBadge(
                          icon: LucideIcons.packagePlus,
                          color: Color(0xFF365314),
                          background: AppTheme.limeSoft,
                          size: 36,
                          iconSize: 17,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'Import shared exam (.valance)',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Import a complete exam package shared by another lecturer, including keys, students, and scanned answer scripts.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpace.sm),
                    FilledButton.tonalIcon(
                      onPressed: () => showImportExamPackageFlow(
                        context: context,
                        ref: ref,
                      ),
                      icon: const Icon(LucideIcons.download, size: 17),
                      label: const Text('Import .valance exam'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // OpenRouter AI Question Paper Generator config
            AppCard(
              radius: AppRadius.md,
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const AppIconBadge(
                        icon: LucideIcons.sparkles,
                        color: Color(0xFF365314),
                        background: AppTheme.limeSoft,
                        size: 36,
                        iconSize: 17,
                      ),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                        child: Text(
                          'OpenRouter AI (Question Papers)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                    'Used by EAMCET MCQ Question Paper generation. Compatible with OpenRouter chat/completions models.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Consumer(
                    builder: (context, ref, _) {
                      final hasKey =
                          aiConfigAsync.value?.apiKey.trim().isNotEmpty ??
                              false;
                      final quotaAsync = ref.watch(openRouterQuotaProvider);
                      return Padding(
                        padding: const EdgeInsets.only(top: AppSpace.xs),
                        child: Row(
                          children: [
                            Expanded(
                              child: AppStatusTag(
                                label: !hasKey
                                    ? 'No API key set — add your OpenRouter key'
                                    : quotaAsync.when(
                                        data: (q) =>
                                            q?.summaryLabel ??
                                            'OpenRouter key configured',
                                        loading: () => 'Checking key quota…',
                                        error: (_, _) => 'Key configured',
                                      ),
                                foreground: !hasKey
                                    ? AppTheme.warning
                                    : const Color(0xFF365314),
                                background: !hasKey
                                    ? AppTheme.warningSoft
                                    : AppTheme.limeSoft,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Refresh quota',
                              icon: const Icon(LucideIcons.refreshCw, size: 16),
                              onPressed: hasKey
                                  ? () => ref.invalidate(openRouterQuotaProvider)
                                  : null,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextField(
                    controller: _apiKeyCtrl,
                    obscureText: _obscureKey,
                    decoration: InputDecoration(
                      labelText: 'OpenRouter API key',
                      suffixIcon: IconButton(
                        tooltip: _obscureKey ? 'Show key' : 'Hide key',
                        icon: Icon(
                          _obscureKey ? LucideIcons.info : LucideIcons.check,
                          size: 17,
                        ),
                        onPressed: () =>
                            setState(() => _obscureKey = !_obscureKey),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  TextField(
                    controller: _modelCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Model slug',
                      hintText: OpenRouterSettingsService.defaultModel,
                    ),
                  ),
                  const SizedBox(height: AppSpace.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset
                          in OpenRouterSettingsService.recommendedFreeModels)
                        ActionChip(
                          label: Text(preset.id),
                          onPressed: () =>
                              setState(() => _modelCtrl.text = preset.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(
                    spacing: AppSpace.xs,
                    runSpacing: AppSpace.xs,
                    children: [
                      FilledButton.icon(
                        onPressed: () async {
                          await OpenRouterSettingsService.save(
                            apiKey: _apiKeyCtrl.text,
                            model: _modelCtrl.text,
                          );
                          ref.invalidate(openRouterConfigProvider);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('OpenRouter AI settings saved'),
                            ),
                          );
                        },
                        icon: const Icon(LucideIcons.save, size: 17),
                        label: const Text('Save AI config'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _testingAi
                            ? null
                            : () async {
                                setState(() => _testingAi = true);
                                try {
                                  final reply = await ref
                                      .read(openRouterServiceProvider)
                                      .testConnection(
                                        config: OpenRouterConfig(
                                          apiKey: _apiKeyCtrl.text.trim(),
                                          model: _modelCtrl.text.trim(),
                                        ),
                                      );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Connected cleanly: $reply'),
                                    ),
                                  );
                                } catch (e) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('$e')),
                                  );
                                } finally {
                                  if (mounted) setState(() => _testingAi = false);
                                }
                              },
                        icon: _testingAi
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(LucideIcons.zap, size: 16),
                        label: const Text('Test connection'),
                      ),
                      OutlinedButton(
                        onPressed: () async {
                          await OpenRouterSettingsService.resetDefaults();
                          _apiKeyCtrl.text =
                              OpenRouterSettingsService.defaultApiKey;
                          _modelCtrl.text =
                              OpenRouterSettingsService.defaultModel;
                          ref.invalidate(openRouterConfigProvider);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Reset to default OpenRouter config'),
                            ),
                          );
                        },
                        child: const Text('Reset default'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // WhatsApp Template
            Container(
              decoration: AppTheme.cardDecoration(radius: AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const AppIconBadge(
                          icon: LucideIcons.messageCircle,
                          color: AppTheme.indigo,
                          background: AppTheme.indigoSoft,
                          size: 36,
                          iconSize: 17,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'WhatsApp message template',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    TextField(
                      controller: _templateCtrl,
                      maxLines: 3,
                    ),
                    const SizedBox(height: AppSpace.xs),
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
                    const SizedBox(height: AppSpace.sm),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilledButton.icon(
                          onPressed: () async {
                            await ref
                                .read(whatsAppTemplateProvider.notifier)
                                .saveTemplate(_templateCtrl.text);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('WhatsApp template saved'),
                                ),
                              );
                            }
                          },
                          icon: const Icon(LucideIcons.save, size: 17),
                          label: const Text('Save template'),
                        ),
                        TextButton(
                          onPressed: () async {
                            _templateCtrl.text =
                                AppConstants.defaultWhatsAppTemplate;
                            await ref
                                .read(whatsAppTemplateProvider.notifier)
                                .resetDefault();
                          },
                          child: const Text('Reset default'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // App Lock
            Container(
              decoration: AppTheme.cardDecoration(radius: AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const AppIconBadge(
                          icon: LucideIcons.lock,
                          color: AppTheme.textPrimary,
                          background: AppTheme.surfaceMuted,
                          size: 36,
                          iconSize: 17,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'App lock & privacy',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    lockAsync.when(
                      data: (cfg) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            cfg.enabled
                                ? 'App lock is active${cfg.biometricEnabled ? " (PIN + biometrics)" : " (PIN)"}'
                                : 'App lock is currently off',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Wrap(
                            spacing: AppSpace.xs,
                            children: [
                              OutlinedButton.icon(
                                onPressed: _configurePin,
                                icon: const Icon(LucideIcons.lock, size: 17),
                                label: Text(
                                  cfg.enabled ? 'Change PIN' : 'Enable app lock',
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
                      loading: () => const SmoothLoadingView(),
                      error: (e, _) => Text('Lock error: $e'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // Encrypted Backup & Restore
            Container(
              decoration: AppTheme.cardDecoration(radius: AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const AppIconBadge(
                          icon: LucideIcons.shieldCheck,
                          color: Color(0xFF365314),
                          background: AppTheme.limeSoft,
                          size: 36,
                          iconSize: 17,
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            'Encrypted device backup',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Exports an AES-GCM encrypted snapshot of the entire local database, student photos, and scanned sheet PNGs.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: AppSpace.sm),
                    Wrap(
                      spacing: AppSpace.xs,
                      runSpacing: AppSpace.xs,
                      children: [
                        FilledButton.icon(
                          onPressed:
                              settingsState.isLoading ? null : _exportBackup,
                          icon: const Icon(
                            LucideIcons.shieldCheck,
                            size: 17,
                          ),
                          label: const Text('Export backup'),
                        ),
                        OutlinedButton.icon(
                          onPressed:
                              settingsState.isLoading ? null : _restoreBackup,
                          icon: const Icon(LucideIcons.rotateCcw, size: 17),
                          label: const Text('Restore backup'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.sm),

            // Delete All Data
            AppCard(
              color: AppTheme.dangerSoft,
              borderColor: AppTheme.danger.withValues(alpha: 0.25),
              elevated: false,
              child: ListTile(
                leading: AppIconBadge(
                  icon: LucideIcons.trash2,
                  color: AppTheme.danger,
                  background: Colors.white,
                  size: 38,
                  iconSize: 18,
                ),
                title: const Text(
                  'Delete all data',
                  style: TextStyle(
                    color: AppTheme.danger,
                    fontWeight: FontWeight.w600,
                  ),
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
