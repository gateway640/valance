import 'package:device_preview/device_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants/app_constants.dart';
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

    final theme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF1A56DB),
        brightness: Brightness.light,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
    );

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      locale: DevicePreview.locale(context),
      theme: theme,
      routerConfig: router,
      builder: (context, child) {
        final cfg = lockConfigAsync.value;
        final content = (cfg != null && cfg.enabled && !_unlocked)
            ? _AppLockGate(
                biometricEnabled: cfg.biometricEnabled,
                onUnlocked: () => setState(() => _unlocked = true),
              )
            : (child ?? const SizedBox.shrink());
        return DevicePreview.appBuilder(context, content);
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
    final ok = await ref
        .read(appLockServiceProvider)
        .authenticateWithBiometrics();
    if (ok && mounted) {
      widget.onUnlocked();
    }
  }

  Future<void> _verifyPin() async {
    final ok =
        await ref.read(appLockServiceProvider).verifyPin(_pinCtrl.text);
    if (!mounted) return;
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Incorrect PIN');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.lock_outline, size: 56),
                const SizedBox(height: 12),
                Text(
                  'Unlock Valance OMR',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Enter PIN',
                    errorText: _error,
                  ),
                  onSubmitted: (_) => _verifyPin(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    onPressed: _verifyPin,
                    child: const Text('Unlock'),
                  ),
                ),
                if (widget.biometricEnabled) ...[
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: _tryBiometric,
                    icon: const Icon(Icons.fingerprint),
                    label: const Text('Use Biometrics'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
