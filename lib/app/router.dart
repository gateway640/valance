import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/exams/presentation/create_exam_screen.dart';
import '../features/exams/presentation/exam_dashboard_screen.dart';
import '../features/exams/presentation/home_screen.dart';
import '../features/messaging/presentation/send_screen.dart';
import '../features/results/presentation/results_screen.dart';
import '../features/scanner/presentation/answer_key_screen.dart';
import '../features/scanner/presentation/review_screen.dart';
import '../features/scanner/presentation/scan_hub_screen.dart';
import '../features/scanner/presentation/scanner_proof_screen.dart';
import '../features/scanner/presentation/scanner_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/sheets/presentation/sheet_preview_screen.dart';
import '../features/students/presentation/students_screen.dart';
import 'main_shell.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/students',
                builder: (context, state) => const StudentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/scan-tab',
                builder: (context, state) => const ScanHubScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/onboarding',
        redirect: (context, state) => '/',
      ),
      GoRoute(
        path: '/exams/create',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CreateExamScreen(),
      ),
      GoRoute(
        path: '/exams/:examId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['examId'] ?? '');
          if (id == null) return const HomeScreen();
          return ExamDashboardScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/sheets',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['examId'] ?? '');
          if (id == null) return const HomeScreen();
          return SheetPreviewScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/key',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['examId'] ?? '');
          if (id == null) return const HomeScreen();
          return AnswerKeyScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/scan',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['examId'] ?? '');
          if (id == null) return const HomeScreen();
          return ScannerScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/review',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['examId'] ?? '');
          if (id == null) return const HomeScreen();
          return ReviewScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/results',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['examId'] ?? '');
          if (id == null) return const HomeScreen();
          return ResultsScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/send',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = int.tryParse(state.pathParameters['examId'] ?? '');
          if (id == null) return const HomeScreen();
          return SendScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/cv-proof',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ScannerProofScreen(),
      ),
    ],
  );
});
