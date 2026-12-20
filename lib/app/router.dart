import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/exams/presentation/create_exam_screen.dart';
import '../features/exams/presentation/exam_dashboard_screen.dart';
import '../features/exams/presentation/home_screen.dart';
import '../features/messaging/presentation/send_screen.dart';
import '../features/question_papers/presentation/create_question_paper_screen.dart';
import '../features/question_papers/presentation/question_paper_detail_screen.dart';
import '../features/question_papers/presentation/question_papers_screen.dart';
import '../features/results/presentation/results_screen.dart';
import '../features/results/presentation/sheet_answer_viewer_screen.dart';
import '../features/scanner/presentation/answer_key_screen.dart';
import '../features/scanner/presentation/review_screen.dart';
import '../features/scanner/presentation/scan_hub_screen.dart';
import '../features/scanner/presentation/scanner_proof_screen.dart';
import '../features/scanner/presentation/scanner_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/sheets/presentation/sheet_preview_screen.dart';
import '../features/students/presentation/students_screen.dart';
import 'main_shell.dart';

// All navigator keys are file-level constants so they are created exactly once
// for the lifetime of the app.  Putting them inside a Provider body would
// create a new GlobalKey on every rebuild, triggering the
// "!keyReservation.contains(key)" navigator assertion.
final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _homeShellKey = GlobalKey<NavigatorState>(debugLabel: 'shell-home');
final _studentsShellKey =
    GlobalKey<NavigatorState>(debugLabel: 'shell-students');
final _scanShellKey = GlobalKey<NavigatorState>(debugLabel: 'shell-scan');

// keepAlive: true ensures Riverpod never disposes and recreates the GoRouter
// (which would also trigger the duplicate-key assertion).
final appRouterProvider = Provider<GoRouter>((ref) {
  ref.keepAlive();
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
            navigatorKey: _homeShellKey,
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _studentsShellKey,
            routes: [
              GoRoute(
                path: '/students',
                builder: (context, state) => const StudentsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            navigatorKey: _scanShellKey,
            routes: [
              GoRoute(
                path: '/scan-tab',
                builder: (context, state) => const ScanHubScreen(),
              ),
            ],
          ),
        ],
      ),
      // Settings is reachable via the gear icon in HomeScreen's AppBar,
      // not from the bottom nav bar.
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        redirect: (context, state) => '/',
      ),
      GoRoute(
        path: '/exams/create',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => CreateExamScreen(
          initialPaperId: state.uri.queryParameters['paperId'],
        ),
      ),
      GoRoute(
        path: '/question-papers',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final examId =
              int.tryParse(state.uri.queryParameters['examId'] ?? '');
          return QuestionPapersScreen(examId: examId);
        },
      ),
      GoRoute(
        path: '/question-papers/new',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final examId =
              int.tryParse(state.uri.queryParameters['examId'] ?? '');
          return CreateQuestionPaperScreen(examId: examId);
        },
      ),
      GoRoute(
        path: '/question-papers/:paperId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id = state.pathParameters['paperId'] ?? '';
          final initialTab = state.uri.queryParameters['tab'] == 'blueprint' ? 1 : 0;
          return QuestionPaperDetailScreen(
            paperId: id,
            initialTabIndex: initialTab,
          );
        },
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
      GoRoute(
        path: '/sheet-viewer/:examStudentId',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) {
          final id =
              int.tryParse(state.pathParameters['examStudentId'] ?? '');
          if (id == null) return const ScannerProofScreen();
          return SheetAnswerViewerScreen(examStudentId: id);
        },
      ),
    ],
  );
});
