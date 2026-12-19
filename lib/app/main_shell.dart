import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_theme.dart';

class MainShell extends StatelessWidget {
  const MainShell({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  void _onTap(int index) {
    HapticFeedback.selectionClick();
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = navigationShell.currentIndex;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 768;

        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: currentIndex,
                  onDestinationSelected: _onTap,
                  backgroundColor: AppTheme.surface,
                  indicatorColor: AppTheme.primarySoft,
                  indicatorShape: const StadiumBorder(),
                  labelType: NavigationRailLabelType.all,
                  selectedIconTheme:
                      const IconThemeData(color: AppTheme.primary, size: 20),
                  unselectedIconTheme:
                      const IconThemeData(color: AppTheme.textMuted, size: 20),
                  selectedLabelTextStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                  unselectedLabelTextStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textSecondary,
                  ),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(LucideIcons.house),
                      selectedIcon: Icon(LucideIcons.house),
                      label: Text('Home'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(LucideIcons.users),
                      selectedIcon: Icon(LucideIcons.users),
                      label: Text('Students'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(LucideIcons.scanLine),
                      selectedIcon: Icon(LucideIcons.scanLine),
                      label: Text('Scan'),
                    ),
                  ],
                ),
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppTheme.border,
                ),
                Expanded(child: navigationShell),
              ],
            ),
          );
        }

        return Scaffold(
          body: navigationShell,
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: AppTheme.surface,
              border: Border(
                top: BorderSide(color: AppTheme.border, width: 1),
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x0A0F172A),
                  blurRadius: 16,
                  offset: Offset(0, -4),
                ),
              ],
            ),
            child: NavigationBar(
              selectedIndex: currentIndex,
              onDestinationSelected: _onTap,
              height: 68,
              backgroundColor: AppTheme.surface,
              elevation: 0,
              surfaceTintColor: Colors.transparent,
              indicatorColor: AppTheme.primarySoft,
              indicatorShape: const StadiumBorder(),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: const [
                NavigationDestination(
                  icon: Icon(
                    LucideIcons.house,
                    size: 20,
                    color: AppTheme.textMuted,
                  ),
                  selectedIcon: Icon(
                    LucideIcons.house,
                    size: 20,
                    color: AppTheme.primary,
                  ),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(
                    LucideIcons.users,
                    size: 20,
                    color: AppTheme.textMuted,
                  ),
                  selectedIcon: Icon(
                    LucideIcons.users,
                    size: 20,
                    color: AppTheme.primary,
                  ),
                  label: 'Students',
                ),
                NavigationDestination(
                  icon: Icon(
                    LucideIcons.scanLine,
                    size: 20,
                    color: AppTheme.textMuted,
                  ),
                  selectedIcon: Icon(
                    LucideIcons.scanLine,
                    size: 20,
                    color: AppTheme.primary,
                  ),
                  label: 'Scan',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
