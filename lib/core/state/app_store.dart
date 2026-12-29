import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/scanner/engine/omr_engine.dart';
import '../../features/scanner/engine/qr_payload_codec.dart';
import '../../features/scanner/engine/vision_omr_engine.dart';
import '../../features/templates/domain/layout_calculator.dart';
import '../db/local_storage_repository.dart';
import '../models/classroom_models.dart';
import '../models/template_spec.dart';
import '../storage/scan_image_store.dart';
import '../utils/score_calculator.dart';

class AppState {
  const AppState({
    required this.initialized,
    required this.templates,
    required this.classes,
    required this.exams,
    required this.answerKeys,
    required this.submissions,
    required this.sheetExports,
    required this.profile,
  });

  final bool initialized;
  final List<TemplateSpec> templates;
  final List<SchoolClass> classes;
  final List<Exam> exams;
  final List<AnswerKeyItem> answerKeys;
  final List<Submission> submissions;
  final Map<String, SheetExportState> sheetExports;
  final TeacherProfile profile;

  const AppState.empty()
      : initialized = false,
        templates = const [],
        classes = const [],
        exams = const [],
        answerKeys = const [],
        submissions = const [],
        sheetExports = const {},
        profile = const TeacherProfile();

  AppState copyWith({
    bool? initialized,
    List<TemplateSpec>? templates,
    List<SchoolClass>? classes,
    List<Exam>? exams,
    List<AnswerKeyItem>? answerKeys,
    List<Submission>? submissions,
    Map<String, SheetExportState>? sheetExports,
    TeacherProfile? profile,
  }) =>
      AppState(
        initialized: initialized ?? this.initialized,
        templates: templates ?? this.templates,
        classes: classes ?? this.classes,
        exams: exams ?? this.exams,
        answerKeys: answerKeys ?? this.answerKeys,
        submissions: submissions ?? this.submissions,
        sheetExports: sheetExports ?? this.sheetExports,
        profile: profile ?? this.profile,
      );

  SchoolClass? classById(String id) =>
      classes.where((c) => c.id == id).firstOrNull;

  Exam? examById(String id) => exams.where((e) => e.id == id).firstOrNull;

  TemplateSpec? templateById(String id) =>
      templates.where((t) => t.templateId == id).firstOrNull;

  List<AnswerKeyItem> keysForExam(String examId, {String? paperSet}) =>
      answerKeys
          .where((k) =>
              k.examId == examId && (paperSet == null || k.paperSet == paperSet))
          .toList()
        ..sort((a, b) => a.questionNumber.compareTo(b.questionNumber));

  List<Submission> submissionsForExam(String examId) =>
      submissions.where((s) => s.examId == examId).toList()
        ..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));

  Map<String, dynamic> toJson() => {
        'templates': templates.map((t) => t.toJson()).toList(),
        'classes': classes.map((c) => c.toJson()).toList(),
        'exams': exams.map((e) => e.toJson()).toList(),
        'answerKeys': answerKeys.map((k) => k.toJson()).toList(),
        'submissions': submissions.map((s) => s.toJson()).toList(),
        'sheetExports': sheetExports.map((k, v) => MapEntry(k, v.toJson())),
        'profile': profile.toJson(),
      };
}

final localStorageRepositoryProvider = Provider<LocalStorageRepository>(
  (ref) {
    final repo = createDefaultLocalStorageRepository();
    ref.onDispose(repo.close);
    return repo;
  },
);

final scanImageStoreProvider = Provider<ScanImageStore>(
  (ref) => createDefaultScanImageStore(),
);

final omrEngineProvider = Provider<OmrEngine>(
  (ref) => const VisionOmrEngine(),
);

final appStoreProvider = NotifierProvider<AppStore, AppState>(AppStore.new);

class AppStore extends Notifier<AppState> {
  static const _presetPaths = [
    'schemas/examples/preset_10q_4up_preprinted.json',
    'schemas/examples/preset_20q_2up_misto_discursiva.json',
    'schemas/examples/preset_45q_1up_enem.json',
    'schemas/examples/preset_10q_compact_recorte.json',
    'schemas/examples/preset_10q_tabela_escolar.json',
  ];

  @override
  AppState build() => const AppState.empty();

  Future<void> initialize() async {
    if (state.initialized) return;

    final presets = <TemplateSpec>[];
    for (final path in _presetPaths) {
      final raw = await rootBundle.loadString(path);
      presets.add(TemplateSpec.fromJsonString(raw));
    }

    try {
      final repo = ref.read(localStorageRepositoryProvider);
      final loaded = await repo.loadState(presets);
      if (loaded != null) {
        final existingIds = loaded.templates.map((t) => t.templateId).toSet();
        final missingPresets = presets
            .where((p) => !existingIds.contains(p.templateId))
            .toList();
        if (missingPresets.isNotEmpty) {
          state = loaded.copyWith(
            templates: [...missingPresets, ...loaded.templates],
          );
          await _persist();
        } else {
          state = loaded;
        }
        return;
      }
    } catch (_) {
      // Se o banco estiver indisponível ou corrompido, usa o seed inicial.
    }

    state = _buildInitialSeed(presets);
    await _persist();
  }

  Future<void> resetDemoData() async {
    final presets = <TemplateSpec>[];
    for (final path in _presetPaths) {
      final raw = await rootBundle.loadString(path);
      presets.add(TemplateSpec.fromJsonString(raw));
    }
    state = _buildInitialSeed(presets);
    await _persist();
  }

  /// Exporta todo o estado offline do aplicativo em JSON estruturado e legível.
  String exportBackupJson() {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert({
      'schema': 'gabarito_ia_backup_v1',
      'exportedAt': DateTime.now().toIso8601String(),
      'data': state.toJson(),
    });
  }

  /// Restaura todo o estado offline a partir de um JSON exportado pelo próprio app.
  Future<void> importBackupJson(String rawJson) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (_) {
      throw const FormatException('Arquivo de backup inválido ou corrompido.');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['schema'] != 'gabarito_ia_backup_v1' ||
        decoded['data'] is! Map<String, dynamic>) {
      throw const FormatException('Arquivo de backup inválido ou incompatível.');
    }
    final data = decoded['data'] as Map<String, dynamic>;

    final presets = <TemplateSpec>[];
    for (final path in _presetPaths) {
      final raw = await rootBundle.loadString(path);
      presets.add(TemplateSpec.fromJsonString(raw));
    }

    final loadedTemplates = (data['templates'] as List<dynamic>? ?? const [])
        .map((e) => TemplateSpec.fromJson(e as Map<String, dynamic>))
        .toList();
    final existingIds = loadedTemplates.map((t) => t.templateId).toSet();
    final mergedTemplates = [
      ...loadedTemplates,
      for (final p in presets)
        if (!existingIds.contains(p.templateId)) p,
    ];

    final classes = (data['classes'] as List<dynamic>? ?? const [])
        .map((e) => SchoolClass.fromJson(e as Map<String, dynamic>))
        .toList();
    final exams = (data['exams'] as List<dynamic>? ?? const [])
        .map((e) => Exam.fromJson(e as Map<String, dynamic>))
        .toList();
    final answerKeys = (data['answerKeys'] as List<dynamic>? ?? const [])
        .map((e) => AnswerKeyItem.fromJson(e as Map<String, dynamic>))
        .toList();
    final submissions = (data['submissions'] as List<dynamic>? ?? const [])
        .map((e) => Submission.fromJson(e as Map<String, dynamic>))
        .toList();
    final rawExports = data['sheetExports'] as Map<String, dynamic>? ?? const {};
    final sheetExports = rawExports.map(
      (k, v) => MapEntry(k, SheetExportState.fromJson(v as Map<String, dynamic>)),
    );
    final profile = data['profile'] is Map<String, dynamic>
        ? TeacherProfile.fromJson(data['profile'] as Map<String, dynamic>)
        : const TeacherProfile();

    state = AppState(
      initialized: true,
      templates: mergedTemplates,
      classes: classes,
      exams: exams,
      answerKeys: answerKeys,
      submissions: submissions,
      sheetExports: sheetExports,
      profile: profile,
    );
    await _persist();
  }

  Future<void> _persist() async {
    try {
      await ref.read(localStorageRepositoryProvider).saveFullState(state);
    } catch (_) {
      // Silencioso em ambientes sem storage persistente.
    }
  }

  // --- Modelos de folha ---

  Future<void> saveTemplate(TemplateSpec spec) async {
    final existingIdx =
        state.templates.indexWhere((t) => t.templateId == spec.templateId);
    final updated = [...state.templates];
    if (existingIdx >= 0 && !updated[existingIdx].isPreset) {
      updated[existingIdx] = spec.copyWith(
        templateVersion: updated[existingIdx].templateVersion + 1,
        isPreset: false,
      );
    } else {
      updated.insert(
        0,
        spec.copyWith(
          templateId: existingIdx >= 0
              ? 'custom_${DateTime.now().millisecondsSinceEpoch}'
              : spec.templateId,
          templateVersion: 1,
          isPreset: false,
        ),
      );
    }
    state = state.copyWith(templates: updated);
    await _persist();
  }

  Future<void> deleteTemplate(String templateId) async {
    state = state.copyWith(
      templates: state.templates
          .where((t) => t.templateId != templateId || t.isPreset)
          .toList(),
    );
    await _persist();
  }

  // --- Turmas e alunos ---

  Future<SchoolClass> createClass({
    required String name,
    required int academicYear,
    String? subject,
    List<String> initialStudentNames = const [],
    String? sourceSheetId,
    String? sourceSheetTab,
  }) async {
    final classId = 'cls_${DateTime.now().millisecondsSinceEpoch}';
    final students = <Student>[];
    for (var i = 0; i < initialStudentNames.length; i++) {
      final clean = initialStudentNames[i].trim();
      if (clean.isEmpty) continue;
      final roll = students.length + 1;
      students.add(
        Student(
          id: 'st_${classId}_$roll',
          classId: classId,
          rollNumber: roll,
          studentRef: roll.toString().padLeft(3, '0'),
          name: clean,
        ),
      );
    }
    final newClass = SchoolClass(
      id: classId,
      name: name.trim(),
      academicYear: academicYear,
      subject: subject?.trim().isEmpty == true ? null : subject?.trim(),
      sourceSheetId: sourceSheetId,
      sourceSheetTab: sourceSheetTab,
      students: students,
    );
    state = state.copyWith(classes: [newClass, ...state.classes]);
    await _persist();
    return newClass;
  }

  Future<void> addStudentsFromLines(String classId, String rawLines) async {
    final cls = state.classById(classId);
    if (cls == null) return;
    final lines = rawLines
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return;

    var nextRoll = cls.students.isEmpty
        ? 1
        : cls.students.map((s) => s.rollNumber).reduce(math.max) + 1;
    final updatedStudents = [...cls.students];
    for (final line in lines) {
      final roll = nextRoll++;
      updatedStudents.add(
        Student(
          id: 'st_${classId}_${DateTime.now().microsecondsSinceEpoch}_$roll',
          classId: classId,
          rollNumber: roll,
          studentRef: roll.toString().padLeft(3, '0'),
          name: line,
        ),
      );
    }

    state = state.copyWith(
      classes: state.classes
          .map((c) => c.id == classId ? c.copyWith(students: updatedStudents) : c)
          .toList(),
    );
    await _persist();
  }

  Future<void> toggleStudentActive(String classId, String studentId) async {
    state = state.copyWith(
      classes: state.classes.map((c) {
        if (c.id != classId) return c;
        return c.copyWith(
          students: c.students
              .map((s) => s.id == studentId ? s.copyWith(active: !s.active) : s)
              .toList(),
        );
      }).toList(),
    );
    await _persist();
  }

  // --- Provas e gabarito ---

  Future<Exam> createExam({
    required String title,
    required String classId,
    required TemplateSpec template,
    String? subject,
    required DateTime examDate,
  }) async {
    final layout = LayoutCalculator.calculate(template);
    final snapshot = template.copyWith(computedLayout: layout.computedLayout);
    final snapshotJson = snapshot.toJsonString();
    final examId = 'exam_${DateTime.now().millisecondsSinceEpoch}';
    final examCode8 = QrPayloadCodec.deriveExamCode8(examId);
    final tplHash6 = QrPayloadCodec.computeTemplateHash6(snapshotJson);
    final now = DateTime.now();

    final exam = Exam(
      id: examId,
      examCode8: examCode8,
      classId: classId,
      templateId: template.templateId,
      tplHash6: tplHash6,
      templateSnapshotJson: snapshotJson,
      title: title.trim(),
      subject: subject?.trim().isEmpty == true
          ? state.profile.defaultSubject
          : subject?.trim(),
      examDate: examDate,
      paperSets: template.paperSets,
      status: ExamStatus.ready,
      maxScore: template.effectiveMaxScore,
      createdAt: now,
      updatedAt: now,
    );

    // Pré-popula o gabarito vazio com as opções padrão de cada seção.
    final newKeys = <AnswerKeyItem>[];
    for (final set in template.paperSets) {
      for (final sec in template.sections) {
        if (!sec.isObjective) continue;
        final start = sec.startQuestionNumber ?? 1;
        final count = sec.questionCount ?? 0;
        final defaultOpt = (sec.options ?? const ['A']).first;
        for (var i = 0; i < count; i++) {
          newKeys.add(
            AnswerKeyItem(
              examId: examId,
              paperSet: set,
              questionNumber: start + i,
              sectionId: sec.id,
              correctOptions: [defaultOpt],
              weightCorrect: sec.weightCorrect ??
                  template.gradingDefaults.defaultWeightCorrect,
              weightWrong: sec.weightWrong ??
                  template.gradingDefaults.defaultWeightWrong,
              weightBlank: sec.weightBlank ??
                  template.gradingDefaults.defaultWeightBlank,
            ),
          );
        }
      }
    }

    state = state.copyWith(
      exams: [exam, ...state.exams],
      answerKeys: [...state.answerKeys, ...newKeys],
    );
    await _persist();
    return exam;
  }

  Future<void> saveAnswerKeyAndRecalculate({
    required String examId,
    required List<AnswerKeyItem> updatedKeysForSet,
    required String paperSet,
  }) async {
    final exam = state.examById(examId);
    if (exam == null) return;
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);

    final kept = state.answerKeys
        .where((k) => !(k.examId == examId && k.paperSet == paperSet))
        .toList();
    final mergedKeys = [...kept, ...updatedKeysForSet];
    final examKeys = mergedKeys.where((k) => k.examId == examId).toList();

    final recalcSubmissions = state.submissions.map((sub) {
      if (sub.examId != examId || sub.paperSet != paperSet) return sub;
      return ScoreCalculator.recalculateSubmission(
        submission: sub,
        answerKey: examKeys,
        gradingDefaults: spec.gradingDefaults,
      );
    }).toList();

    final exports = Map<String, SheetExportState>.from(state.sheetExports);
    if (exports.containsKey(examId)) {
      exports[examId] = exports[examId]!.copyWith(
        lastSyncStatus: SheetSyncStatus.pending,
      );
    }

    state = state.copyWith(
      answerKeys: mergedKeys,
      submissions: recalcSubmissions,
      sheetExports: exports,
      exams: state.exams
          .map((e) =>
              e.id == examId ? e.copyWith(updatedAt: DateTime.now()) : e)
          .toList(),
    );
    await _persist();
  }

  // --- Leituras / Submissões ---

  Future<Submission> upsertSubmission(Submission submission) async {
    final exam = state.examById(submission.examId);
    if (exam == null) return submission;
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final keys = state.keysForExam(
      submission.examId,
      paperSet: submission.paperSet,
    );

    final recalc = ScoreCalculator.recalculateSubmission(
      submission: submission,
      answerKey: keys,
      gradingDefaults: spec.gradingDefaults,
    );

    final list = [...state.submissions];
    final dupIndex = list.indexWhere(
      (s) =>
          s.examId == recalc.examId &&
          recalc.studentId != null &&
          s.studentId == recalc.studentId,
    );
    if (dupIndex >= 0) {
      list[dupIndex] = recalc;
    } else {
      final sameIdIdx = list.indexWhere((s) => s.id == recalc.id);
      if (sameIdIdx >= 0) {
        list[sameIdIdx] = recalc;
      } else {
        list.add(recalc);
      }
    }

    final cls = state.classById(exam.classId);
    final examSubCount = list.where((s) => s.examId == exam.id).length;
    final newStatus = cls != null && examSubCount >= cls.activeStudents.length
        ? ExamStatus.completed
        : ExamStatus.grading;

    final exports = Map<String, SheetExportState>.from(state.sheetExports);
    if (exports.containsKey(exam.id)) {
      exports[exam.id] = exports[exam.id]!.copyWith(
        lastSyncStatus: SheetSyncStatus.pending,
      );
    }

    state = state.copyWith(
      submissions: list,
      sheetExports: exports,
      exams: state.exams
          .map((e) => e.id == exam.id
              ? e.copyWith(status: newStatus, updatedAt: DateTime.now())
              : e)
          .toList(),
    );
    await _persist();
    return recalc;
  }

  Future<void> markSheetSynced(
    String examId, {
    String? spreadsheetId,
    String? spreadsheetUrl,
  }) async {
    final existing = state.sheetExports[examId];
    final subCount = state.submissionsForExam(examId).length;
    final sheetId = spreadsheetId ??
        existing?.googleSheetId ??
        '1GabaritoIA_${examId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').substring(0, math.min(12, examId.length))}';
    final sheetUrl = spreadsheetUrl ??
        'https://docs.google.com/spreadsheets/d/$sheetId/edit';
    final next = SheetExportState(
      examId: examId,
      googleSheetId: sheetId,
      googleSheetUrl: sheetUrl,
      lastSyncedAt: DateTime.now(),
      lastSyncStatus: SheetSyncStatus.synced,
      syncedSubmissionCount: subCount,
    );
    final exports = Map<String, SheetExportState>.from(state.sheetExports);
    exports[examId] = next;
    state = state.copyWith(sheetExports: exports);
    await _persist();
  }

  // --- Perfil e Configurações ---

  Future<void> updateProfile(TeacherProfile profile) async {
    state = state.copyWith(profile: profile);
    await _persist();
  }

  Future<void> deleteExam(String examId) async {
    final exports = Map<String, SheetExportState>.from(state.sheetExports)
      ..remove(examId);
    state = state.copyWith(
      exams: state.exams.where((e) => e.id != examId).toList(),
      answerKeys: state.answerKeys.where((k) => k.examId != examId).toList(),
      submissions: state.submissions.where((s) => s.examId != examId).toList(),
      sheetExports: exports,
    );
    try {
      await ref.read(scanImageStoreProvider).deleteExamImages(examId);
    } catch (_) {
      // Sem arquivos locais para remover.
    }
    try {
      await ref.read(localStorageRepositoryProvider).deleteExam(examId);
    } catch (_) {
      // Fallback via persist abaixo.
    }
    await _persist();
  }

  // --- Seed inicial realista brasileiro ---

  AppState _buildInitialSeed(List<TemplateSpec> presets) {
    final quizPreset = presets[0]; // 10q 4/A4
    final bimestralPreset = presets[1]; // 20q 2/A4 misto + discursiva

    final class9bNames = [
      'Alice Ferreira',
      'Arthur Mendes',
      'Beatriz Costa',
      'Bruno Lima',
      'Carla Souza',
      'Caio Ribeiro',
      'Daniela Rocha',
      'Diego Alves',
      'Eduarda Martins',
      'Felipe Cardoso',
      'Gabriela Nunes',
      'Henrique Dias',
      'Isabela Moraes',
      'João Pedro Silva',
    ];

    final class8aNames = [
      'Larissa Teixeira',
      'Lucas Barros',
      'Mariana Gomes',
      'Matheus Araujo',
      'Nicole Vieira',
      'Otávio Monteiro',
      'Paula Carvalho',
      'Rafael Batista',
      'Sofia Duarte',
      'Thiago Correia',
    ];

    final class9b = SchoolClass(
      id: 'cls_9b',
      name: '9º Ano B',
      academicYear: 2026,
      subject: 'Matemática',
      sourceSheetId: '1Planilha9B_2026',
      sourceSheetTab: 'Lista Oficial',
      students: [
        for (var i = 0; i < class9bNames.length; i++)
          Student(
            id: 'st_9b_${i + 1}',
            classId: 'cls_9b',
            rollNumber: i + 1,
            studentRef: (i + 1).toString().padLeft(3, '0'),
            name: class9bNames[i],
            email:
                '${class9bNames[i].toLowerCase().replaceAll(' ', '.').replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i').replaceAll('ó', 'o').replaceAll('ã', 'a')}@escola.edu.br',
          ),
      ],
    );

    final class8a = SchoolClass(
      id: 'cls_8a',
      name: '8º Ano A',
      academicYear: 2026,
      subject: 'Matemática',
      students: [
        for (var i = 0; i < class8aNames.length; i++)
          Student(
            id: 'st_8a_${i + 1}',
            classId: 'cls_8a',
            rollNumber: i + 1,
            studentRef: (i + 1).toString().padLeft(3, '0'),
            name: class8aNames[i],
          ),
      ],
    );

    // Prova 1: Bimestral 20q (2/A4 misto + discursiva) com 12/14 corrigidas.
    final layout1 = LayoutCalculator.calculate(bimestralPreset);
    final snap1 = bimestralPreset.copyWith(computedLayout: layout1.computedLayout);
    final snap1Json = snap1.toJsonString();
    final exam1 = Exam(
      id: 'exam_bim_9b',
      examCode8: QrPayloadCodec.deriveExamCode8('exam_bim_9b'),
      classId: 'cls_9b',
      templateId: bimestralPreset.templateId,
      tplHash6: QrPayloadCodec.computeTemplateHash6(snap1Json),
      templateSnapshotJson: snap1Json,
      title: 'Avaliação bimestral de frações',
      subject: 'Matemática',
      examDate: DateTime(2026, 12, 22),
      paperSets: const ['A'],
      status: ExamStatus.grading,
      maxScore: bimestralPreset.effectiveMaxScore,
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 28),
    );

    const keyPatternObj = [
      'C', 'A', 'D', 'B', 'E', 'C', 'B', 'A', 'D', 'C', 'E', 'A', 'B', 'D', 'C',
    ];
    const keyPatternVf = ['V', 'F', 'V', 'V', 'F'];

    final keys1 = <AnswerKeyItem>[
      for (var i = 0; i < 15; i++)
        AnswerKeyItem(
          examId: exam1.id,
          questionNumber: i + 1,
          sectionId: 'sec_obj',
          correctOptions: [keyPatternObj[i]],
          weightCorrect: 0.4,
          weightWrong: 0.0,
        ),
      for (var i = 0; i < 5; i++)
        AnswerKeyItem(
          examId: exam1.id,
          questionNumber: 16 + i,
          sectionId: 'sec_vf',
          correctOptions: [keyPatternVf[i]],
          weightCorrect: 0.2,
          weightWrong: 0.0,
        ),
    ];

    // Gera 12 submissões realistas (com Q07 difícil e Q03 anulada? Não, Q07 ruim
    // para mostrar semáforo vermelho em Análise de Itens, e 1 conflito em Diego).
    final rng = math.Random(42);
    final subs1 = <Submission>[];
    final profiles = [
      0.95, 0.90, 0.85, 0.80, 0.78, 0.72, 0.68, 0.65, 0.60, 0.52, 0.45, 0.35,
    ];
    final discScores = [
      3.0, 2.5, 2.5, 2.0, 2.5, 2.0, 1.5, 2.0, 1.5, 1.0, 1.0, 0.5,
    ];

    for (var i = 0; i < 12; i++) {
      final st = class9b.students[i];
      final skill = profiles[i];
      final answers = <int, QuestionReadResult>{};
      for (final key in keys1) {
        final opts = key.questionNumber <= 15
            ? const ['A', 'B', 'C', 'D', 'E']
            : const ['V', 'F'];
        final correct = key.correctOptions.first;

        // Diego Alves (idx 7) tem conflito de dupla marcação na Q03.
        if (i == 7 && key.questionNumber == 3) {
          answers[3] = const QuestionReadResult(
            state: BubbleReadState.multiple,
            selected: ['A', 'D'],
            confidence: 0.32,
          );
          continue;
        }

        // Q07 propositalmente problemática para demonstrar Análise de Itens.
        final qHitProb = key.questionNumber == 7
            ? (skill < 0.55 ? 0.55 : 0.15)
            : skill;

        if (rng.nextDouble() < qHitProb) {
          answers[key.questionNumber] = QuestionReadResult(
            state: BubbleReadState.marked,
            selected: [correct],
            confidence: 0.94,
          );
        } else if (rng.nextDouble() < 0.08) {
          answers[key.questionNumber] = const QuestionReadResult(
            state: BubbleReadState.blank,
            selected: [],
            confidence: 0.96,
          );
        } else {
          final distractors = opts.where((o) => o != correct).toList();
          final pick = key.questionNumber == 7 && opts.contains('B')
              ? 'B'
              : distractors[rng.nextInt(distractors.length)];
          answers[key.questionNumber] = QuestionReadResult(
            state: BubbleReadState.marked,
            selected: [pick],
            confidence: 0.91,
          );
        }
      }

      final bd = ScoreCalculator.calculate(
        answers: answers,
        answerKey: keys1,
        discursiveScore: discScores[i],
        gradingDefaults: specDefaults(bimestralPreset),
      );
      subs1.add(
        Submission(
          id: 'sub_9b_${st.rollNumber}',
          examId: exam1.id,
          studentId: st.id,
          detectedRoll: st.rollLabel,
          paperSet: 'A',
          answers: answers,
          objectiveScore: bd.objectiveScore,
          discursiveScore: bd.discursiveScore,
          totalScore: bd.totalScore,
          correctCount: bd.correctCount,
          wrongCount: bd.wrongCount,
          blankCount: bd.blankCount,
          annulledCount: bd.annulledCount,
          status: i == 7 ? SubmissionStatus.conflict : SubmissionStatus.ok,
          scannedAt: DateTime(2026, 12, 28, 14, 10 + i),
        ),
      );
    }

    // Prova 2: Quiz 10q (4/A4 pré-identificado) pronta para imprimir PDF.
    final layout2 = LayoutCalculator.calculate(quizPreset);
    final snap2 = quizPreset.copyWith(computedLayout: layout2.computedLayout);
    final snap2Json = snap2.toJsonString();
    final exam2 = Exam(
      id: 'exam_quiz_8a',
      examCode8: QrPayloadCodec.deriveExamCode8('exam_quiz_8a'),
      classId: 'cls_8a',
      templateId: quizPreset.templateId,
      tplHash6: QrPayloadCodec.computeTemplateHash6(snap2Json),
      templateSnapshotJson: snap2Json,
      title: 'Quiz rápido de equações',
      subject: 'Matemática',
      examDate: DateTime(2026, 12, 29),
      paperSets: const ['A'],
      status: ExamStatus.ready,
      maxScore: 10.0,
      createdAt: DateTime(2026, 12, 28),
      updatedAt: DateTime(2026, 12, 28),
    );
    const quizKey = ['B', 'D', 'A', 'C', 'E', 'A', 'B', 'D', 'C', 'E'];
    final keys2 = [
      for (var i = 0; i < 10; i++)
        AnswerKeyItem(
          examId: exam2.id,
          questionNumber: i + 1,
          sectionId: 'sec_quiz',
          correctOptions: [quizKey[i]],
          weightCorrect: 1.0,
          weightWrong: 0.0,
        ),
    ];

    final export1 = SheetExportState(
      examId: exam1.id,
      googleSheetId: '1GabaritoIA_Bim9B2026',
      googleSheetUrl:
          'https://docs.google.com/spreadsheets/d/1GabaritoIA_Bim9B2026/edit',
      lastSyncedAt: DateTime(2026, 12, 28, 16, 40),
      lastSyncStatus: SheetSyncStatus.pending,
      syncedSubmissionCount: 11,
    );

    return AppState(
      initialized: true,
      templates: presets,
      classes: [class9b, class8a],
      exams: [exam1, exam2],
      answerKeys: [...keys1, ...keys2],
      submissions: subs1,
      sheetExports: {exam1.id: export1},
      profile: const TeacherProfile(
        googleEmail: 'marina.oliveira@escola.edu.br',
      ),
    );
  }

  GradingDefaults specDefaults(TemplateSpec spec) => spec.gradingDefaults;
}
