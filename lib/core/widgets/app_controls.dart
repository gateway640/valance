import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';

class AppSelectOption<T> {
  const AppSelectOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.icon,
  });

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
}

/// Custom clean select trigger opening a hairline-framed option sheet/picker
/// instead of Flutter's bulky native dropdown menu.
class AppSelectField<T> extends StatelessWidget {
  const AppSelectField({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.sheetTitle,
    this.searchable = false,
    this.enabled = true,
    this.compact = false,
    this.prefixIcon,
  });

  final String label;
  final T value;
  final List<AppSelectOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? sheetTitle;
  final bool searchable;
  final bool enabled;
  final bool compact;
  final IconData? prefixIcon;

  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.value == value).firstOrNull;
    final displayText = current?.label ?? '';

    return InkWell(
      onTap: enabled ? () => _openPicker(context) : null,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: InputDecorator(
        isEmpty: displayText.isEmpty,
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          enabled: enabled,
          filled: true,
          fillColor: enabled ? AppTheme.surface : AppTheme.surfaceMuted,
          contentPadding: EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: compact ? AppSpace.xs : AppSpace.sm,
          ),
          prefixIcon: prefixIcon != null
              ? Icon(prefixIcon, size: 17, color: AppTheme.textSecondary)
              : null,
          suffixIcon: Icon(
            LucideIcons.chevronDown,
            size: 18,
            color: enabled ? AppTheme.textSecondary : AppTheme.textMuted,
          ),
        ),
        child: Text(
          displayText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compact ? 13 : 14,
            fontWeight: FontWeight.w500,
            color: enabled ? AppTheme.textPrimary : AppTheme.textMuted,
          ),
        ),
      ),
    );
  }

  Future<void> _openPicker(BuildContext context) async {
    final picked = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _AppSelectPickerSheet<T>(
        title: sheetTitle ?? label,
        currentValue: value,
        options: options,
        searchable: searchable || options.length > 7,
      ),
    );
    if (picked != null) {
      onChanged(picked);
    }
  }
}

class _AppSelectPickerSheet<T> extends StatefulWidget {
  const _AppSelectPickerSheet({
    required this.title,
    required this.currentValue,
    required this.options,
    required this.searchable,
  });

  final String title;
  final T currentValue;
  final List<AppSelectOption<T>> options;
  final bool searchable;

  @override
  State<_AppSelectPickerSheet<T>> createState() =>
      _AppSelectPickerSheetState<T>();
}

class _AppSelectPickerSheetState<T> extends State<_AppSelectPickerSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final filtered = widget.options.where((o) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return o.label.toLowerCase().contains(q) ||
          (o.subtitle?.toLowerCase().contains(q) ?? false);
    }).toList();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.65,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                0,
                AppSpace.xs,
                AppSpace.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            if (widget.searchable)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.md,
                  AppSpace.sm,
                  AppSpace.md,
                  AppSpace.xs,
                ),
                child: TextField(
                  autofocus: false,
                  decoration: const InputDecoration(
                    hintText: 'Filter options',
                    prefixIcon: Icon(LucideIcons.search, size: 18),
                  ),
                  onChanged: (v) => setState(() => _query = v.trim()),
                ),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.sm,
                  vertical: AppSpace.xs,
                ),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: AppSpace.xxs),
                itemBuilder: (ctx, i) {
                  final opt = filtered[i];
                  final selected = opt.value == widget.currentValue;
                  return InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    onTap: () => Navigator.of(ctx).pop(opt.value),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.sm,
                        vertical: AppSpace.sm,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppTheme.primarySoft
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: selected
                            ? Border.all(
                                color: AppTheme.primary.withValues(alpha: 0.25),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          if (opt.icon != null) ...[
                            Icon(
                              opt.icon,
                              size: 18,
                              color: selected
                                  ? AppTheme.primary
                                  : AppTheme.textSecondary,
                            ),
                            const SizedBox(width: AppSpace.sm),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  opt.label,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: selected
                                        ? AppTheme.primary
                                        : AppTheme.textPrimary,
                                  ),
                                ),
                                if (opt.subtitle != null &&
                                    opt.subtitle!.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    opt.subtitle!,
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (selected)
                            const Icon(
                              LucideIcons.check,
                              size: 18,
                              color: AppTheme.primary,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: AppSpace.xs),
          ],
        ),
      ),
    );
  }
}

class AppMenuEntry<T> {
  const AppMenuEntry({
    required this.value,
    required this.label,
    required this.icon,
    this.subtitle,
    this.destructive = false,
  });

  final T value;
  final String label;
  final IconData icon;
  final String? subtitle;
  final bool destructive;
}

/// Custom hairline-framed popover action menu button.
class AppActionMenu<T> extends StatelessWidget {
  const AppActionMenu({
    super.key,
    required this.entries,
    required this.onSelected,
    this.icon = LucideIcons.ellipsisVertical,
    this.tooltip = 'Options',
    this.iconColor,
    this.child,
  });

  final List<AppMenuEntry<T>> entries;
  final ValueChanged<T> onSelected;
  final IconData icon;
  final String tooltip;
  final Color? iconColor;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<T>(
      tooltip: tooltip,
      offset: const Offset(0, 40),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: AppTheme.border),
      ),
      color: AppTheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final entry in entries)
          PopupMenuItem<T>(
            value: entry.value,
            height: entry.subtitle != null ? 52 : 42,
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Icon(
                    entry.icon,
                    size: 18,
                    color: entry.destructive
                        ? AppTheme.danger
                        : AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: entry.destructive
                              ? AppTheme.danger
                              : AppTheme.textPrimary,
                        ),
                      ),
                      if (entry.subtitle != null)
                        Text(
                          entry.subtitle!,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppTheme.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
      child: child ??
          Padding(
            padding: const EdgeInsets.all(AppSpace.xs),
            child: Icon(icon, size: 20, color: iconColor ?? AppTheme.textPrimary),
          ),
    );
  }
}

/// Consistent custom modal dialog shell with clean header divider and action bar.
class AppDialog extends StatelessWidget {
  const AppDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.content,
    this.actions = const [],
    this.maxWidth = 440,
  });

  final String title;
  final String? subtitle;
  final Widget content;
  final List<Widget> actions;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.lg,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpace.md,
                AppSpace.md,
                AppSpace.xs,
                AppSpace.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpace.md),
                child: content,
              ),
            ),
            if (actions.isNotEmpty) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: AppSpace.sm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: AppSpace.xs),
                      actions[i],
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<bool> showAppConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
  bool barrierDismissible = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (ctx) => AppDialog(
      title: title,
      content: Text(
        message,
        style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
              color: AppTheme.textSecondary,
            ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(
                  backgroundColor: AppTheme.danger,
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}

/// Clean fully rounded semantic status pill with subtle hairline border.
class AppStatusTag extends StatelessWidget {
  const AppStatusTag({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.borderColor,
  });

  final String label;
  final Color foreground;
  final Color background;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: borderColor ?? foreground.withValues(alpha: 0.2),
        ),
      ),
      child: Text(
        label,
        style: AppTheme.tabular(
          TextStyle(
            color: foreground,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Clean fully rounded pill segmented control.
class AppSegmentSwitch<T> extends StatelessWidget {
  const AppSegmentSwitch({
    super.key,
    required this.selected,
    required this.options,
    required this.onChanged,
  });

  final T selected;
  final List<({T value, String label})> options;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final opt in options)
            GestureDetector(
              onTap: () => onChanged(opt.value),
              child: AnimatedContainer(
                duration: AppTheme.fastDuration,
                curve: AppTheme.easeCurve,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: opt.value == selected
                      ? AppTheme.surface
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  border: opt.value == selected
                      ? Border.all(color: AppTheme.border)
                      : null,
                  boxShadow: opt.value == selected
                      ? const [
                          BoxShadow(
                            color: Color(0x0A0F172A),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  opt.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: opt.value == selected
                        ? FontWeight.w600
                        : FontWeight.w500,
                    color: opt.value == selected
                        ? AppTheme.textPrimary
                        : AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
