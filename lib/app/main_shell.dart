import 'dart:ui';

import 'package:flutter/cupertino.dart';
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
              indicatorColor: AppTheme.primary.withValues(alpha: 0.12),
              labelType: NavigationRailLabelType.all,
              selectedIconTheme: const IconThemeData(color: AppTheme.primary),
              unselectedIconTheme:
                  const IconThemeData(color: AppTheme.textSecondary),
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
                  icon: Icon(CupertinoIcons.house),
                  selectedIcon: Icon(CupertinoIcons.house_fill),
                  label: Text('Home'),
                ),
                NavigationRailDestination(
                  icon: Icon(CupertinoIcons.person_2),
                  selectedIcon: Icon(CupertinoIcons.person_2_fill),
                  label: Text('Students'),
                ),
                NavigationRailDestination(
                  icon: Icon(CupertinoIcons.qrcode_viewfinder),
                  selectedIcon: Icon(CupertinoIcons.qrcode_viewfinder),
                  label: Text('Scan'),
                ),
                NavigationRailDestination(
                  icon: Icon(CupertinoIcons.settings),
                  selectedIcon: Icon(CupertinoIcons.settings_solid),
                  label: Text('Settings'),
                ),
              ],
            ),
            const VerticalDivider(width: 1, thickness: 1, color: AppTheme.border),
            Expanded(child: navigationShell),
          ],
        ),
      );
    }

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.surface.withValues(alpha: 0.92),
              border: const Border(
                top: BorderSide(color: AppTheme.border, width: 0.8),
              ),
            ),
            child: NavigationBar(
              selectedIndex: currentIndex,
              onDestinationSelected: _onTap,
              height: 64,
              backgroundColor: Colors.transparent,
              elevation: 0,
              surfaceTintColor: Colors.transparent,
              indicatorColor: AppTheme.primary.withValues(alpha: 0.12),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: const [
                NavigationDestination(
                  icon: Icon(CupertinoIcons.house, color: AppTheme.textSecondary),
                  selectedIcon:
                      Icon(CupertinoIcons.house_fill, color: AppTheme.primary),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon:
                      Icon(CupertinoIcons.person_2, color: AppTheme.textSecondary),
                  selectedIcon:
                      Icon(CupertinoIcons.person_2_fill, color: AppTheme.primary),
                  label: 'Students',
                ),
                NavigationDestination(
                  icon: Icon(
                    CupertinoIcons.qrcode_viewfinder,
                    color: AppTheme.textSecondary,
                  ),
                  selectedIcon: Icon(
                    CupertinoIcons.qrcode_viewfinder,
                    color: AppTheme.primary,
                  ),
                  label: 'Scan',
                ),
                NavigationDestination(
                  icon:
                      Icon(CupertinoIcons.settings, color: AppTheme.textSecondary),
                  selectedIcon: Icon(
                    CupertinoIcons.settings_solid,
                    color: AppTheme.primary,
                  ),
                  label: 'Settings',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
