import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/college/presentation/onboarding_screen.dart';
import '../features/exams/presentation/create_exam_screen.dart';
import '../features/exams/presentation/exam_dashboard_screen.dart';
import '../features/exams/presentation/home_screen.dart';
import '../features/messaging/presentation/send_screen.dart';
import '../features/results/presentation/results_screen.dart';
import '../features/scanner/presentation/answer_key_screen.dart';
import '../features/scanner/presentation/review_screen.dart';
import '../features/scanner/presentation/scanner_proof_screen.dart';
import '../features/scanner/presentation/scanner_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/sheets/presentation/sheet_preview_screen.dart';
import '../features/students/presentation/students_screen.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) {
          final isEditing = state.uri.queryParameters['edit'] == 'true';
          return OnboardingScreen(isEditing: isEditing);
        },
      ),
      GoRoute(
        path: '/students',
        builder: (context, state) => const StudentsScreen(),
      ),
      GoRoute(
        path: '/exams/create',
        builder: (context, state) => const CreateExamScreen(),
      ),
      GoRoute(
        path: '/exams/:examId',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['examId']!);
          return ExamDashboardScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/sheets',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['examId']!);
          return SheetPreviewScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/key',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['examId']!);
          return AnswerKeyScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/scan',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['examId']!);
          return ScannerScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/review',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['examId']!);
          return ReviewScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/results',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['examId']!);
          return ResultsScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/exams/:examId/send',
        builder: (context, state) {
          final id = int.parse(state.pathParameters['examId']!);
          return SendScreen(examId: id);
        },
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: '/cv-proof',
        builder: (context, state) => const ScannerProofScreen(),
      ),
    ],
  );
});
