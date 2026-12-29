import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/models/template_spec.dart';
import '../features/classes/presentation/class_detail_screen.dart';
import '../features/classes/presentation/classes_screen.dart';
import '../features/exams/presentation/answer_key_screen.dart';
import '../features/exams/presentation/exam_detail_screen.dart';
import '../features/exams/presentation/exams_screen.dart';
import '../features/reports/presentation/exam_report_screen.dart';
import '../features/scanner/presentation/scan_review_screen.dart';
import '../features/scanner/presentation/scanner_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/templates/presentation/template_editor_screen.dart';
import '../features/templates/presentation/templates_screen.dart';
import 'theme/app_colors.dart';

final appRouter = GoRouter(
  initialLocation: '/provas',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return _MainShell(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/provas',
              builder: (_, _) => const ExamsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/modelos',
              builder: (_, _) => const TemplatesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/turmas',
              builder: (_, _) => const ClassesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/configuracoes',
              builder: (_, _) => const SettingsScreen(),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/provas/:id',
      builder: (_, state) =>
          ExamDetailScreen(examId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/provas/:id/gabarito',
      builder: (_, state) =>
          AnswerKeyScreen(examId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/provas/:id/scanner',
      builder: (_, state) =>
          ScannerScreen(examId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/provas/:id/revisao/:subId',
      builder: (_, state) => ScanReviewScreen(
        examId: state.pathParameters['id']!,
        submissionId: state.pathParameters['subId']!,
      ),
    ),
    GoRoute(
      path: '/provas/:id/relatorio',
      builder: (_, state) =>
          ExamReportScreen(examId: state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/modelos/editor',
      builder: (_, state) {
        final spec = state.extra as TemplateSpec;
        return TemplateEditorScreen(initialSpec: spec);
      },
    ),
    GoRoute(
      path: '/turmas/:id',
      builder: (_, state) =>
          ClassDetailScreen(classId: state.pathParameters['id']!),
    ),
  ],
);

class _MainShell extends StatelessWidget {
  const _MainShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.borda, width: 1)),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (index) => navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          ),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.assignment_outlined),
              selectedIcon: Icon(Icons.assignment_rounded),
              label: 'Provas',
            ),
            NavigationDestination(
              icon: Icon(Icons.grid_view_outlined),
              selectedIcon: Icon(Icons.grid_view_rounded),
              label: 'Modelos',
            ),
            NavigationDestination(
              icon: Icon(Icons.groups_outlined),
              selectedIcon: Icon(Icons.groups_rounded),
              label: 'Turmas',
            ),
            NavigationDestination(
              icon: Icon(Icons.tune_rounded),
              selectedIcon: Icon(Icons.tune_rounded),
              label: 'Ajustes',
            ),
          ],
        ),
      ),
    );
  }
}
