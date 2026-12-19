import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../constants/app_constants.dart';
import '../theme/app_theme.dart';
import 'app_controls.dart';
import 'smooth_ui.dart';

class AsyncBody<T> extends StatelessWidget {
  const AsyncBody({
    super.key,
    required this.value,
    required this.builder,
    this.onRetry,
    this.loadingLabel,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  final String? loadingLabel;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppTheme.midDuration,
      switchInCurve: AppTheme.easeCurve,
      child: switch (value) {
        AsyncData(:final value) => builder(value),
        AsyncError(:final error) => ErrorStateView(
            message: error.toString(),
            onRetry: onRetry,
          ),
        _ => SmoothLoadingView(label: loadingLabel),
      },
    );
  }
}

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: AppTheme.primarySoft,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppTheme.primary.withValues(alpha: 0.16),
                ),
              ),
              child: Icon(icon, size: 28, color: AppTheme.primary),
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              title,
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpace.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpace.lg),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(LucideIcons.plus, size: 18),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    this.onRetry,
  });

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: AppTheme.dangerSoft,
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.danger.withValues(alpha: 0.25)),
              ),
              child: const Icon(
                LucideIcons.triangleAlert,
                size: 24,
                color: AppTheme.danger,
              ),
            ),
            const SizedBox(height: AppSpace.sm),
            Text(
              'Something went wrong',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpace.xs),
            Text(
              message,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpace.md),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(LucideIcons.refreshCw, size: 17),
                label: const Text('Try Again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ExamStatusBadge extends StatelessWidget {
  const ExamStatusBadge({super.key, required this.status});

  final ExamStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (status) {
      ExamStatus.draft => (AppTheme.surfaceMuted, AppTheme.textSecondary),
      ExamStatus.sheetsGenerated => (AppTheme.primarySoft, AppTheme.primary),
      ExamStatus.scanning => (AppTheme.warningSoft, AppTheme.warning),
      ExamStatus.approved => (AppTheme.emeraldSoft, const Color(0xFF15803D)),
    };
    return AppStatusTag(
      label: status.label,
      foreground: fg,
      background: bg,
    );
  }
}
