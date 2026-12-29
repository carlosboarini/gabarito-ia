import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../models/classroom_models.dart';
import '../models/template_spec.dart';
import '../state/app_store.dart';
import 'local_storage_repository.dart';
import 'schema_sql.dart';

/// Persistência relacional real em **SQLite** (Android, iOS e testes VM)
/// com `PRAGMA foreign_keys = ON`, migração versionada (`PRAGMA user_version`)
/// e todas as 7 tabelas de `docs/01-arquitetura-e-dados.md`.
class SqliteStorageRepository implements LocalStorageRepository {
  SqliteStorageRepository({this.dbFileName = 'gabarito_ia.db'})
      : _inMemory = false;

  SqliteStorageRepository.inMemory()
      : dbFileName = ':memory:',
        _inMemory = true;

  final String dbFileName;
  final bool _inMemory;
  Database? _db;

  @override
  String get engineLabel => 'SQLite local (gabarito_ia.db)';

  /// Exposto apenas para inspeção em testes automatizados (PRAGMAs, cascatas, índices).
  Database get rawDatabase {
    final existing = _db;
    if (existing != null) return existing;
    if (_inMemory) {
      final db = sqlite3.openInMemory();
      _configureAndMigrate(db);
      _db = db;
      return db;
    }
    throw StateError('Banco em arquivo ainda não foi aberto; chame ensureOpen().');
  }

  Future<Database> _ensureOpen() async {
    final existing = _db;
    if (existing != null) return existing;

    final Database db;
    if (_inMemory) {
      db = sqlite3.openInMemory();
    } else {
      final docsDir = await getApplicationDocumentsDirectory();
      final dbPath = p.join(docsDir.path, dbFileName);
      final parent = Directory(p.dirname(dbPath));
      if (!parent.existsSync()) parent.createSync(recursive: true);
      db = sqlite3.open(dbPath);
    }
    _configureAndMigrate(db);
    _db = db;
    return db;
  }

  void _configureAndMigrate(Database db) {
    db.execute('PRAGMA foreign_keys = ON;');
    final versionRow = db.select('PRAGMA user_version;');
    final currentVersion = (versionRow.first.columnAt(0) as int?) ?? 0;
    if (currentVersion < GabaritoSchemaSql.schemaVersion) {
      db.execute('BEGIN IMMEDIATE;');
      try {
        for (final stmt in GabaritoSchemaSql.statements) {
          db.execute(stmt);
        }
        db.execute('PRAGMA user_version = ${GabaritoSchemaSql.schemaVersion};');
        db.execute('COMMIT;');
      } catch (_) {
        db.execute('ROLLBACK;');
        rethrow;
      }
    }
  }

  @override
  Future<AppState?> loadState(List<TemplateSpec> fallbackPresets) async {
    final db = await _ensureOpen();

    final tplRows = db.select('SELECT spec_json FROM templates ORDER BY is_preset DESC, updated_at DESC');
    final clsRows = db.select('SELECT * FROM classes ORDER BY created_at DESC');
    if (tplRows.isEmpty && clsRows.isEmpty) {
      return null;
    }

    final templates = tplRows.isEmpty
        ? fallbackPresets
        : tplRows
            .map((r) => TemplateSpec.fromJsonString(r['spec_json'] as String))
            .toList();

    final stRows = db.select('SELECT * FROM students ORDER BY roll_number ASC');
    final studentsByClass = <String, List<Student>>{};
    for (final r in stRows) {
      final cid = r['class_id'] as String;
      studentsByClass.putIfAbsent(cid, () => []).add(
            Student(
              id: r['id'] as String,
              classId: cid,
              rollNumber: r['roll_number'] as int,
              studentRef: r['student_ref'] as String,
              name: r['name'] as String,
              email: r['email'] as String?,
              active: (r['active'] as int) == 1,
            ),
          );
    }

    final classes = clsRows
        .map(
          (r) => SchoolClass(
            id: r['id'] as String,
            name: r['name'] as String,
            academicYear: r['academic_year'] as int,
            subject: r['subject'] as String?,
            sourceSheetId: r['source_sheet_id'] as String?,
            sourceSheetTab: r['source_sheet_tab'] as String?,
            students: studentsByClass[r['id'] as String] ?? const [],
          ),
        )
        .toList();

    final examRows = db.select('SELECT * FROM exams ORDER BY created_at DESC');
    final exams = examRows
        .map(
          (r) => Exam(
            id: r['id'] as String,
            examCode8: r['exam_code8'] as String,
            classId: r['class_id'] as String,
            templateId: r['template_id'] as String?,
            tplHash6: r['tpl_hash6'] as String,
            templateSnapshotJson: r['template_snapshot_json'] as String,
            title: r['title'] as String,
            subject: r['subject'] as String?,
            examDate: DateTime.fromMillisecondsSinceEpoch(r['exam_date'] as int),
            paperSets: (jsonDecode(r['paper_sets_json'] as String) as List<dynamic>)
                .map((e) => e as String)
                .toList(),
            status: ExamStatus.fromWire(r['status'] as String),
            maxScore: (r['max_score'] as num).toDouble(),
            createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
            updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
          ),
        )
        .toList();

    final keyRows = db.select(
      'SELECT * FROM answer_keys ORDER BY exam_id, paper_set, question_number ASC',
    );
    final answerKeys = keyRows
        .map(
          (r) => AnswerKeyItem(
            examId: r['exam_id'] as String,
            paperSet: r['paper_set'] as String,
            questionNumber: r['question_number'] as int,
            sectionId: r['section_id'] as String,
            correctOptions:
                (jsonDecode(r['correct_options_json'] as String) as List<dynamic>)
                    .map((e) => e as String)
                    .toList(),
            weightCorrect: (r['weight_correct'] as num).toDouble(),
            weightWrong: (r['weight_wrong'] as num).toDouble(),
            weightBlank: (r['weight_blank'] as num).toDouble(),
            isAnnulled: (r['is_annulled'] as int) == 1,
          ),
        )
        .toList();

    final subRows = db.select('SELECT * FROM submissions ORDER BY scanned_at DESC');
    final submissions = subRows.map((r) {
      final rawAnswers =
          jsonDecode(r['answers_json'] as String) as Map<String, dynamic>;
      return Submission(
        id: r['id'] as String,
        examId: r['exam_id'] as String,
        studentId: r['student_id'] as String?,
        detectedRoll: r['detected_roll'] as String?,
        detectedStudentRef: r['detected_student_ref'] as String?,
        paperSet: r['paper_set'] as String,
        answers: rawAnswers.map(
          (k, v) => MapEntry(
            int.parse(k),
            QuestionReadResult.fromJson(v as Map<String, dynamic>),
          ),
        ),
        objectiveScore: (r['objective_score'] as num).toDouble(),
        discursiveScore: (r['discursive_score'] as num).toDouble(),
        totalScore: (r['total_score'] as num).toDouble(),
        correctCount: r['correct_count'] as int,
        wrongCount: r['wrong_count'] as int,
        blankCount: r['blank_count'] as int,
        annulledCount: r['annulled_count'] as int,
        status: SubmissionStatus.fromWire(r['status'] as String),
        warpedImagePath: r['warped_image_path'] as String?,
        manuallyEdited: (r['manually_edited'] as int) == 1,
        scannedAt: DateTime.fromMillisecondsSinceEpoch(r['scanned_at'] as int),
      );
    }).toList();

    final expRows = db.select('SELECT * FROM sheet_exports');
    final sheetExports = <String, SheetExportState>{
      for (final r in expRows)
        r['exam_id'] as String: SheetExportState(
          examId: r['exam_id'] as String,
          googleSheetId: r['google_sheet_id'] as String,
          googleSheetUrl: r['google_sheet_url'] as String,
          lastSyncedAt:
              DateTime.fromMillisecondsSinceEpoch(r['last_synced_at'] as int),
          lastSyncStatus:
              SheetSyncStatus.fromWire(r['last_sync_status'] as String),
          lastErrorMessage: r['last_error_message'] as String?,
          syncedSubmissionCount: r['synced_submission_count'] as int,
        ),
    };

    final profileRow = db.select(
      "SELECT value FROM app_settings WHERE key = 'teacher_profile'",
    );
    final profile = profileRow.isEmpty
        ? const TeacherProfile()
        : TeacherProfile.fromJson(
            jsonDecode(profileRow.first['value'] as String)
                as Map<String, dynamic>,
          );

    return AppState(
      initialized: true,
      templates: templates,
      classes: classes,
      exams: exams,
      answerKeys: answerKeys,
      submissions: submissions,
      sheetExports: sheetExports,
      profile: profile,
    );
  }

  @override
  Future<void> saveFullState(AppState state) async {
    final db = await _ensureOpen();
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    db.execute('BEGIN IMMEDIATE;');
    try {
      // Ordem respeitando foreign keys ON DELETE CASCADE / RESTRICT.
      db.execute('DELETE FROM sheet_exports;');
      db.execute('DELETE FROM submissions;');
      db.execute('DELETE FROM answer_keys;');
      db.execute('DELETE FROM exams;');
      db.execute('DELETE FROM students;');
      db.execute('DELETE FROM classes;');
      db.execute('DELETE FROM templates;');

      final tplStmt = db.prepare('''
        INSERT INTO templates
          (id, template_version, name, cards_per_page, student_id_mode, question_count, spec_json, is_preset, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final t in state.templates) {
        tplStmt.execute([
          t.templateId,
          t.templateVersion,
          t.name,
          t.page.cardsPerPage,
          t.studentId.mode.wireValue,
          t.totalQuestionCount,
          t.toJsonString(),
          t.isPreset ? 1 : 0,
          nowMs,
        ]);
      }
      tplStmt.dispose();

      final clsStmt = db.prepare('''
        INSERT INTO classes
          (id, name, academic_year, subject, source_sheet_id, source_sheet_tab, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      final stStmt = db.prepare('''
        INSERT INTO students
          (id, class_id, roll_number, student_ref, name, email, active)
        VALUES (?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final c in state.classes) {
        clsStmt.execute([
          c.id,
          c.name,
          c.academicYear,
          c.subject,
          c.sourceSheetId,
          c.sourceSheetTab,
          nowMs,
          nowMs,
        ]);
        for (final s in c.students) {
          stStmt.execute([
            s.id,
            s.classId,
            s.rollNumber,
            s.studentRef,
            s.name,
            s.email,
            s.active ? 1 : 0,
          ]);
        }
      }
      clsStmt.dispose();
      stStmt.dispose();

      final examStmt = db.prepare('''
        INSERT INTO exams
          (id, exam_code8, class_id, template_id, tpl_hash6, template_snapshot_json, title, subject, exam_date, paper_sets_json, status, max_score, created_at, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final e in state.exams) {
        final tplExists = state.templates.any((t) => t.templateId == e.templateId);
        examStmt.execute([
          e.id,
          e.examCode8,
          e.classId,
          tplExists ? e.templateId : null,
          e.tplHash6,
          e.templateSnapshotJson,
          e.title,
          e.subject,
          e.examDate.millisecondsSinceEpoch,
          jsonEncode(e.paperSets),
          e.status.wireValue,
          e.maxScore,
          e.createdAt.millisecondsSinceEpoch,
          e.updatedAt.millisecondsSinceEpoch,
        ]);
      }
      examStmt.dispose();

      final keyStmt = db.prepare('''
        INSERT INTO answer_keys
          (exam_id, paper_set, question_number, section_id, correct_options_json, weight_correct, weight_wrong, weight_blank, is_annulled)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final k in state.answerKeys) {
        keyStmt.execute([
          k.examId,
          k.paperSet,
          k.questionNumber,
          k.sectionId,
          jsonEncode(k.correctOptions),
          k.weightCorrect,
          k.weightWrong,
          k.weightBlank,
          k.isAnnulled ? 1 : 0,
        ]);
      }
      keyStmt.dispose();

      final subStmt = db.prepare('''
        INSERT INTO submissions
          (id, exam_id, student_id, detected_roll, detected_student_ref, paper_set, answers_json, objective_score, discursive_score, total_score, correct_count, wrong_count, blank_count, annulled_count, status, warped_image_path, manually_edited, scanned_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final s in state.submissions) {
        subStmt.execute([
          s.id,
          s.examId,
          s.studentId,
          s.detectedRoll,
          s.detectedStudentRef,
          s.paperSet,
          jsonEncode(
            s.answers.map((k, v) => MapEntry(k.toString(), v.toJson())),
          ),
          s.objectiveScore,
          s.discursiveScore,
          s.totalScore,
          s.correctCount,
          s.wrongCount,
          s.blankCount,
          s.annulledCount,
          s.status.wireValue,
          s.warpedImagePath,
          s.manuallyEdited ? 1 : 0,
          s.scannedAt.millisecondsSinceEpoch,
        ]);
      }
      subStmt.dispose();

      final expStmt = db.prepare('''
        INSERT INTO sheet_exports
          (id, exam_id, google_sheet_id, google_sheet_url, folder_id, last_synced_at, last_sync_status, last_error_message, synced_submission_count)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      ''');
      for (final exp in state.sheetExports.values) {
        expStmt.execute([
          'exp_${exp.examId}',
          exp.examId,
          exp.googleSheetId,
          exp.googleSheetUrl,
          null,
          exp.lastSyncedAt.millisecondsSinceEpoch,
          exp.lastSyncStatus.wireValue,
          exp.lastErrorMessage,
          exp.syncedSubmissionCount,
        ]);
      }
      expStmt.dispose();

      db.execute(
        '''
        INSERT INTO app_settings (key, value) VALUES ('teacher_profile', ?)
        ON CONFLICT(key) DO UPDATE SET value = excluded.value
        ''',
        [jsonEncode(state.profile.toJson())],
      );

      db.execute('COMMIT;');
    } catch (_) {
      db.execute('ROLLBACK;');
      rethrow;
    }
  }

  @override
  Future<void> deleteExam(String examId) async {
    final db = await _ensureOpen();
    db.execute('DELETE FROM exams WHERE id = ?;', [examId]);
  }

  @override
  Future<void> close() async {
    _db?.dispose();
    _db = null;
  }
}
