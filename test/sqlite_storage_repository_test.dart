import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/db/sqlite_storage_repository.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/core/state/app_store.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late SqliteStorageRepository repo;
  late TemplateSpec preset;

  setUp(() {
    repo = SqliteStorageRepository.inMemory();
    preset = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
  });

  tearDown(() async {
    await repo.close();
  });

  AppState sampleState() {
    const student = Student(
      id: 'st_1',
      classId: 'cls_1',
      rollNumber: 1,
      studentRef: '001',
      name: 'Alice Ferreira',
      email: 'alice@escola.edu.br',
    );
    const cls = SchoolClass(
      id: 'cls_1',
      name: '9º Ano B',
      academicYear: 2026,
      subject: 'Matemática',
      students: [student],
    );
    final exam = Exam(
      id: 'exam_1',
      examCode8: '12345678',
      classId: 'cls_1',
      templateId: preset.templateId,
      tplHash6: 'abcdef',
      templateSnapshotJson: preset.toJsonString(),
      title: 'Quiz de frações',
      subject: 'Matemática',
      examDate: DateTime(2026, 12, 29),
      status: ExamStatus.grading,
      maxScore: 10.0,
      createdAt: DateTime(2026, 12, 29),
      updatedAt: DateTime(2026, 12, 29),
    );
    const key = AnswerKeyItem(
      examId: 'exam_1',
      questionNumber: 1,
      sectionId: 'sec_quiz',
      correctOptions: ['A'],
      weightCorrect: 1.0,
    );
    final sub = Submission(
      id: 'sub_1',
      examId: 'exam_1',
      studentId: 'st_1',
      answers: const {
        1: QuestionReadResult(
          state: BubbleReadState.marked,
          selected: ['A'],
          confidence: 0.96,
        ),
      },
      objectiveScore: 1.0,
      totalScore: 1.0,
      correctCount: 1,
      wrongCount: 0,
      blankCount: 0,
      annulledCount: 0,
      status: SubmissionStatus.ok,
      scannedAt: DateTime(2026, 12, 29, 10, 0),
    );
    final export = SheetExportState(
      examId: 'exam_1',
      googleSheetId: 'sheet_1',
      googleSheetUrl: 'https://docs.google.com/spreadsheets/d/sheet_1/edit',
      lastSyncedAt: DateTime(2026, 12, 29, 10, 5),
      lastSyncStatus: SheetSyncStatus.synced,
      syncedSubmissionCount: 1,
    );
    return AppState(
      initialized: true,
      templates: [preset],
      classes: const [cls],
      exams: [exam],
      answerKeys: const [key],
      submissions: [sub],
      sheetExports: {'exam_1': export},
      profile: const TeacherProfile(
        teacherName: 'Prof. Marina',
        schoolName: 'E.E. Teste',
      ),
    );
  }

  test('cria 7 tabelas + app_settings com foreign_keys ON e user_version = 1', () {
    final db = repo.rawDatabase;
    final fk = db.select('PRAGMA foreign_keys;').first.columnAt(0);
    final ver = db.select('PRAGMA user_version;').first.columnAt(0);
    expect(fk, 1);
    expect(ver, 1);

    final tables = db
        .select("SELECT name FROM sqlite_master WHERE type='table'")
        .map((r) => r['name'] as String)
        .toSet();
    expect(
      tables,
      containsAll([
        'templates',
        'classes',
        'students',
        'exams',
        'answer_keys',
        'submissions',
        'sheet_exports',
        'app_settings',
      ]),
    );
  });

  test('faz round-trip completo de saveFullState -> loadState', () async {
    final original = sampleState();
    await repo.saveFullState(original);

    final loaded = await repo.loadState([preset]);
    expect(loaded, isNotNull);
    expect(loaded!.templates.length, 1);
    expect(loaded.classes.single.students.single.name, 'Alice Ferreira');
    expect(loaded.exams.single.title, 'Quiz de frações');
    expect(loaded.answerKeys.single.correctOptions, ['A']);
    expect(loaded.submissions.single.totalScore, 1.0);
    expect(loaded.sheetExports['exam_1']?.googleSheetId, 'sheet_1');
    expect(loaded.profile.teacherName, 'Prof. Marina');
  });

  test('aplica ON DELETE CASCADE ao excluir prova e preserva turma/alunos', () async {
    await repo.saveFullState(sampleState());
    await repo.deleteExam('exam_1');

    final db = repo.rawDatabase;
    expect(db.select('SELECT COUNT(*) FROM exams').first.columnAt(0), 0);
    expect(db.select('SELECT COUNT(*) FROM answer_keys').first.columnAt(0), 0);
    expect(db.select('SELECT COUNT(*) FROM submissions').first.columnAt(0), 0);
    expect(db.select('SELECT COUNT(*) FROM sheet_exports').first.columnAt(0), 0);
    expect(db.select('SELECT COUNT(*) FROM classes').first.columnAt(0), 1);
    expect(db.select('SELECT COUNT(*) FROM students').first.columnAt(0), 1);
  });

  test('rejeita submissão duplicada para o mesmo aluno na mesma prova (UNIQUE)', () async {
    await repo.saveFullState(sampleState());
    final db = repo.rawDatabase;
    expect(
      () => db.execute('''
        INSERT INTO submissions
          (id, exam_id, student_id, paper_set, answers_json, objective_score, discursive_score, total_score, correct_count, wrong_count, blank_count, annulled_count, status, manually_edited, scanned_at)
        VALUES ('sub_dup', 'exam_1', 'st_1', 'A', '{}', 0, 0, 0, 0, 0, 0, 0, 'ok', 0, 0)
      '''),
      throwsA(isA<SqliteException>()),
    );
  });
}
