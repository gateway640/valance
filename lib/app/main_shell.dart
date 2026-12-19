import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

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
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 768;
    final currentIndex = navigationShell.currentIndex;

    if (useRail) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: currentIndex,
              onDestinationSelected: _onTap,
              backgroundColor: AppTheme.surface,
              indicatorColor: AppTheme.primarySoft,
              indicatorShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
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
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: Text('Home'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.groups_outlined),
                  selectedIcon: Icon(Icons.groups_rounded),
                  label: Text('Students'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.document_scanner_outlined),
                  selectedIcon: Icon(Icons.document_scanner_rounded),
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
        ),
        child: NavigationBar(
          selectedIndex: currentIndex,
          onDestinationSelected: _onTap,
          height: 62,
          backgroundColor: AppTheme.surface,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppTheme.primarySoft,
          indicatorShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined, size: 20, color: AppTheme.textMuted),
              selectedIcon: Icon(
                Icons.home_rounded,
                size: 20,
                color: AppTheme.primary,
              ),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(
                Icons.groups_outlined,
                size: 20,
                color: AppTheme.textMuted,
              ),
              selectedIcon: Icon(
                Icons.groups_rounded,
                size: 20,
                color: AppTheme.primary,
              ),
              label: 'Students',
            ),
            NavigationDestination(
              icon: Icon(
                Icons.document_scanner_outlined,
                size: 20,
                color: AppTheme.textMuted,
              ),
              selectedIcon: Icon(
                Icons.document_scanner_rounded,
                size: 20,
                color: AppTheme.primary,
              ),
              label: 'Scan',
            ),
          ],
        ),
      ),
    );
  }
}
