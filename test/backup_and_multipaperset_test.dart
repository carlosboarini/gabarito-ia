import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/db/web_storage_repository.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/core/state/app_store.dart';
import 'package:gabarito_ia/core/storage/scan_image_store_web.dart';
import 'package:gabarito_ia/core/utils/item_analysis.dart';
import 'package:gabarito_ia/core/utils/score_calculator.dart';
import 'package:gabarito_ia/features/reports/export/student_report_pdf_generator.dart';
import 'package:gabarito_ia/features/scanner/engine/synthetic_sheet_renderer.dart';
import 'package:gabarito_ia/features/scanner/engine/vision_omr_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Multi-caderno: ScoreCalculator e ItemAnalysis corrigem Caderno B contra o gabarito B', () {
    final spec = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final keys = [
      for (var q = 1; q <= 10; q++)
        AnswerKeyItem(
          examId: 'e1',
          paperSet: 'A',
          questionNumber: q,
          sectionId: 'sec_obj',
          correctOptions: ['A'],
          weightCorrect: 1.0,
        ),
      for (var q = 1; q <= 10; q++)
        AnswerKeyItem(
          examId: 'e1',
          paperSet: 'B',
          questionNumber: q,
          sectionId: 'sec_obj',
          correctOptions: ['E'],
          weightCorrect: 1.0,
        ),
    ];
    final answersB = {
      for (var q = 1; q <= 10; q++)
        q: const QuestionReadResult(
          state: BubbleReadState.marked,
          selected: ['E'],
          confidence: 0.99,
        ),
    };

    final scoreB = ScoreCalculator.calculate(
      answers: answersB,
      answerKey: keys,
      paperSet: 'B',
      discursiveScore: 0.0,
      gradingDefaults: spec.gradingDefaults,
    );
    expect(scoreB.correctCount, 10);
    expect(scoreB.wrongCount, 0);
    expect(scoreB.totalScore, 10.0);

    final scoreIfA = ScoreCalculator.calculate(
      answers: answersB,
      answerKey: keys,
      paperSet: 'A',
      discursiveScore: 0.0,
      gradingDefaults: spec.gradingDefaults,
    );
    expect(scoreIfA.correctCount, 0);
    expect(scoreIfA.wrongCount, 10);

    final subB = Submission(
      id: 'subB1',
      examId: 'e1',
      studentId: 's1',
      paperSet: 'B',
      answers: answersB,
      objectiveScore: 10.0,
      totalScore: 10.0,
      correctCount: 10,
      wrongCount: 0,
      blankCount: 0,
      annulledCount: 0,
      status: SubmissionStatus.ok,
      scannedAt: DateTime(2026, 12, 29),
    );
    final itemsB = ItemAnalysisCalculator.computeItems(
      template: spec,
      answerKey: keys,
      submissions: [subB],
      paperSet: 'B',
    );
    expect(itemsB.length, 10);
    expect(itemsB.every((r) => r.correctLabel == 'E'), isTrue);
    expect(itemsB.every((r) => r.accuracyRatio == 1.0), isTrue);
  });

  test('generateClassPack gera PDF único válido (%PDF-) para 3 alunos com foto retificada', () async {
    final spec = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final exam = Exam(
      id: 'e1',
      examCode8: '12345678',
      classId: 'c1',
      tplHash6: 'abcdef',
      templateSnapshotJson: spec.toJsonString(),
      title: 'Simulado Integrado',
      examDate: DateTime(2026, 12, 29),
      status: ExamStatus.completed,
      maxScore: 10.0,
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 29),
    );
    final students = [
      for (var i = 1; i <= 3; i++)
        Student(
          id: 's$i',
          classId: 'c1',
          rollNumber: i,
          studentRef: i.toString().padLeft(3, '0'),
          name: 'Aluno Exemplo $i',
        ),
    ];
    final keys = [
      for (var q = 1; q <= 10; q++)
        AnswerKeyItem(
          examId: 'e1',
          paperSet: 'A',
          questionNumber: q,
          sectionId: 'sec_obj',
          correctOptions: ['A'],
          weightCorrect: 1.0,
        ),
    ];
    final subs = [
      for (var i = 1; i <= 3; i++)
        Submission(
          id: 'sub$i',
          examId: 'e1',
          studentId: 's$i',
          answers: {
            1: const QuestionReadResult(
              state: BubbleReadState.marked,
              selected: ['A'],
              confidence: 0.98,
            ),
          },
          objectiveScore: 1.0,
          totalScore: 1.0,
          correctCount: 1,
          wrongCount: 0,
          blankCount: 9,
          annulledCount: 0,
          status: SubmissionStatus.ok,
          scannedAt: DateTime(2026, 12, 29),
        ),
    ];

    final synthetic = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: const {1: ['A']},
    );
    final scanRes = const VisionOmrEngine().processImage(
      image: synthetic,
      spec: spec,
    );
    expect(scanRes.rectifiedImageJpeg, isNotNull);

    final bytes = await StudentReportPdfGenerator.generateClassPack(
      exam: exam,
      spec: spec,
      schoolName: 'E.E. Monteiro Lobato',
      className: '9º Ano B',
      students: students,
      submissions: subs,
      answerKey: keys,
      rectifiedBySubmissionId: {'sub1': scanRes.rectifiedImageJpeg!},
    );

    expect(bytes.length, greaterThan(2000));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
  });

  test('Backup JSON offline faz export/restore completo e rejeita schema inválido', () async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        localStorageRepositoryProvider.overrideWithValue(
          WebStorageRepository(),
        ),
        scanImageStoreProvider.overrideWithValue(
          MemoryScanImageStore(),
        ),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(appStoreProvider.notifier);
    await notifier.initialize();

    final created = await notifier.createClass(
      name: 'Turma Backup 2027',
      academicYear: 2027,
      subject: 'Física',
      initialStudentNames: const ['Lucas Pereira', 'Marina Alves'],
    );

    final exportedJson = notifier.exportBackupJson();
    expect(exportedJson, contains('gabarito_ia_backup_v1'));
    expect(exportedJson, contains('Turma Backup 2027'));

    await notifier.resetDemoData();
    expect(
      container.read(appStoreProvider).classes.any((c) => c.id == created.id),
      isFalse,
    );

    await notifier.importBackupJson(exportedJson);
    final restored = container.read(appStoreProvider);
    expect(restored.classes.any((c) => c.id == created.id), isTrue);
    expect(restored.classById(created.id)?.students.length, 2);

    await expectLater(
      () => notifier.importBackupJson('{"schema": "outro_app", "data": {}}'),
      throwsA(isA<FormatException>()),
    );
    await expectLater(
      () => notifier.importBackupJson('nao e json'),
      throwsA(isA<FormatException>()),
    );
  });
}
