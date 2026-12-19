import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_theme.dart';
import '../features/settings/presentation/settings_controller.dart';
import 'providers.dart';
import 'router.dart';

class ValanceOmrApp extends ConsumerStatefulWidget {
  const ValanceOmrApp({super.key});

  @override
  ConsumerState<ValanceOmrApp> createState() => _ValanceOmrAppState();
}

class _ValanceOmrAppState extends ConsumerState<ValanceOmrApp> {
  bool _unlocked = false;

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final lockConfigAsync = ref.watch(appLockConfigProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) {
        final cfg = lockConfigAsync.value;
        if (cfg != null && cfg.enabled && !_unlocked) {
          return _AppLockGate(
            biometricEnabled: cfg.biometricEnabled,
            onUnlocked: () => setState(() => _unlocked = true),
          );
        }
        return child ?? const SizedBox.shrink();
      },
    );
  }
}

class _AppLockGate extends ConsumerStatefulWidget {
  const _AppLockGate({
    required this.biometricEnabled,
    required this.onUnlocked,
  });

  final bool biometricEnabled;
  final VoidCallback onUnlocked;

  @override
  ConsumerState<_AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<_AppLockGate> {
  final _pinCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.biometricEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _tryBiometric() async {
    try {
      final ok = await ref
          .read(appLockServiceProvider)
          .authenticateWithBiometrics();
      if (ok && mounted) {
        widget.onUnlocked();
      }
    } catch (_) {
      // Fall back to PIN entry cleanly if biometric prompt is unavailable.
    }
  }

  Future<void> _verifyPin() async {
    try {
      final ok =
          await ref.read(appLockServiceProvider).verifyPin(_pinCtrl.text);
      if (!mounted) return;
      if (ok) {
        widget.onUnlocked();
      } else {
        setState(() => _error = 'Incorrect PIN');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not verify PIN: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppTheme.primarySoft,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: const Icon(
                      LucideIcons.lock,
                      size: 26,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  Text(
                    'Unlock ${AppConstants.appName}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: AppSpace.xxs),
                  Text(
                    AppConstants.collegeName,
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpace.lg),
                  TextField(
                    controller: _pinCtrl,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(
                      labelText: 'PIN',
                      errorText: _error,
                      prefixIcon: const Icon(LucideIcons.hash, size: 18),
                    ),
                    onSubmitted: (_) => _verifyPin(),
                  ),
                  const SizedBox(height: AppSpace.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _verifyPin,
                      child: const Text('Unlock'),
                    ),
                  ),
                  if (widget.biometricEnabled) ...[
                    const SizedBox(height: AppSpace.sm),
                    TextButton.icon(
                      onPressed: _tryBiometric,
                      icon: const Icon(LucideIcons.fingerprint, size: 18),
                      label: const Text('Use biometrics'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
