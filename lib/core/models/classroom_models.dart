/// Modelos de domínio para Turmas, Alunos, Provas, Gabarito, Leituras e Exportações.
class SchoolClass {
  const SchoolClass({
    required this.id,
    required this.name,
    required this.academicYear,
    this.subject,
    this.sourceSheetId,
    this.sourceSheetTab,
    required this.students,
  });

  final String id;
  final String name;
  final int academicYear;
  final String? subject;
  final String? sourceSheetId;
  final String? sourceSheetTab;
  final List<Student> students;

  List<Student> get activeStudents =>
      students.where((s) => s.active).toList()
        ..sort((a, b) => a.rollNumber.compareTo(b.rollNumber));

  SchoolClass copyWith({
    String? name,
    int? academicYear,
    String? subject,
    String? sourceSheetId,
    String? sourceSheetTab,
    List<Student>? students,
  }) =>
      SchoolClass(
        id: id,
        name: name ?? this.name,
        academicYear: academicYear ?? this.academicYear,
        subject: subject ?? this.subject,
        sourceSheetId: sourceSheetId ?? this.sourceSheetId,
        sourceSheetTab: sourceSheetTab ?? this.sourceSheetTab,
        students: students ?? this.students,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'academicYear': academicYear,
        'subject': subject,
        'sourceSheetId': sourceSheetId,
        'sourceSheetTab': sourceSheetTab,
        'students': students.map((s) => s.toJson()).toList(),
      };

  factory SchoolClass.fromJson(Map<String, dynamic> json) => SchoolClass(
        id: json['id'] as String,
        name: json['name'] as String,
        academicYear: (json['academicYear'] as num).toInt(),
        subject: json['subject'] as String?,
        sourceSheetId: json['sourceSheetId'] as String?,
        sourceSheetTab: json['sourceSheetTab'] as String?,
        students: (json['students'] as List<dynamic>)
            .map((e) => Student.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Student {
  const Student({
    required this.id,
    required this.classId,
    required this.rollNumber,
    required this.studentRef,
    required this.name,
    this.email,
    this.active = true,
  });

  final String id;
  final String classId;
  final int rollNumber;
  final String studentRef;
  final String name;
  final String? email;
  final bool active;

  String get rollLabel => rollNumber.toString().padLeft(2, '0');

  Student copyWith({
    int? rollNumber,
    String? studentRef,
    String? name,
    String? email,
    bool? active,
  }) =>
      Student(
        id: id,
        classId: classId,
        rollNumber: rollNumber ?? this.rollNumber,
        studentRef: studentRef ?? this.studentRef,
        name: name ?? this.name,
        email: email ?? this.email,
        active: active ?? this.active,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'classId': classId,
        'rollNumber': rollNumber,
        'studentRef': studentRef,
        'name': name,
        'email': email,
        'active': active,
      };

  factory Student.fromJson(Map<String, dynamic> json) => Student(
        id: json['id'] as String,
        classId: json['classId'] as String,
        rollNumber: (json['rollNumber'] as num).toInt(),
        studentRef: json['studentRef'] as String,
        name: json['name'] as String,
        email: json['email'] as String?,
        active: json['active'] as bool? ?? true,
      );
}

enum ExamStatus {
  draft('draft', 'Rascunho'),
  ready('ready', 'Pronta'),
  grading('grading', 'Em correção'),
  completed('completed', 'Concluída');

  const ExamStatus(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static ExamStatus fromWire(String v) => ExamStatus.values.firstWhere(
        (e) => e.wireValue == v,
        orElse: () => ExamStatus.ready,
      );
}

class Exam {
  const Exam({
    required this.id,
    required this.examCode8,
    required this.classId,
    this.templateId,
    required this.tplHash6,
    required this.templateSnapshotJson,
    required this.title,
    this.subject,
    required this.examDate,
    this.paperSets = const ['A'],
    required this.status,
    required this.maxScore,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String examCode8;
  final String classId;
  final String? templateId;
  final String tplHash6;
  final String templateSnapshotJson;
  final String title;
  final String? subject;
  final DateTime examDate;
  final List<String> paperSets;
  final ExamStatus status;
  final double maxScore;
  final DateTime createdAt;
  final DateTime updatedAt;

  Exam copyWith({
    String? title,
    String? subject,
    DateTime? examDate,
    ExamStatus? status,
    double? maxScore,
    DateTime? updatedAt,
  }) =>
      Exam(
        id: id,
        examCode8: examCode8,
        classId: classId,
        templateId: templateId,
        tplHash6: tplHash6,
        templateSnapshotJson: templateSnapshotJson,
        title: title ?? this.title,
        subject: subject ?? this.subject,
        examDate: examDate ?? this.examDate,
        paperSets: paperSets,
        status: status ?? this.status,
        maxScore: maxScore ?? this.maxScore,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'examCode8': examCode8,
        'classId': classId,
        'templateId': templateId,
        'tplHash6': tplHash6,
        'templateSnapshotJson': templateSnapshotJson,
        'title': title,
        'subject': subject,
        'examDate': examDate.millisecondsSinceEpoch,
        'paperSets': paperSets,
        'status': status.wireValue,
        'maxScore': maxScore,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory Exam.fromJson(Map<String, dynamic> json) => Exam(
        id: json['id'] as String,
        examCode8: json['examCode8'] as String,
        classId: json['classId'] as String,
        templateId: json['templateId'] as String?,
        tplHash6: json['tplHash6'] as String,
        templateSnapshotJson: json['templateSnapshotJson'] as String,
        title: json['title'] as String,
        subject: json['subject'] as String?,
        examDate:
            DateTime.fromMillisecondsSinceEpoch((json['examDate'] as num).toInt()),
        paperSets: (json['paperSets'] as List<dynamic>? ?? const ['A'])
            .map((e) => e as String)
            .toList(),
        status: ExamStatus.fromWire(json['status'] as String),
        maxScore: (json['maxScore'] as num).toDouble(),
        createdAt:
            DateTime.fromMillisecondsSinceEpoch((json['createdAt'] as num).toInt()),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch((json['updatedAt'] as num).toInt()),
      );
}

class AnswerKeyItem {
  const AnswerKeyItem({
    required this.examId,
    this.paperSet = 'A',
    required this.questionNumber,
    required this.sectionId,
    required this.correctOptions,
    required this.weightCorrect,
    this.weightWrong = 0.0,
    this.weightBlank = 0.0,
    this.isAnnulled = false,
  });

  final String examId;
  final String paperSet;
  final int questionNumber;
  final String sectionId;
  final List<String> correctOptions;
  final double weightCorrect;
  final double weightWrong;
  final double weightBlank;
  final bool isAnnulled;

  AnswerKeyItem copyWith({
    List<String>? correctOptions,
    double? weightCorrect,
    double? weightWrong,
    double? weightBlank,
    bool? isAnnulled,
  }) =>
      AnswerKeyItem(
        examId: examId,
        paperSet: paperSet,
        questionNumber: questionNumber,
        sectionId: sectionId,
        correctOptions: correctOptions ?? this.correctOptions,
        weightCorrect: weightCorrect ?? this.weightCorrect,
        weightWrong: weightWrong ?? this.weightWrong,
        weightBlank: weightBlank ?? this.weightBlank,
        isAnnulled: isAnnulled ?? this.isAnnulled,
      );

  Map<String, dynamic> toJson() => {
        'examId': examId,
        'paperSet': paperSet,
        'questionNumber': questionNumber,
        'sectionId': sectionId,
        'correctOptions': correctOptions,
        'weightCorrect': weightCorrect,
        'weightWrong': weightWrong,
        'weightBlank': weightBlank,
        'isAnnulled': isAnnulled,
      };

  factory AnswerKeyItem.fromJson(Map<String, dynamic> json) => AnswerKeyItem(
        examId: json['examId'] as String,
        paperSet: json['paperSet'] as String? ?? 'A',
        questionNumber: (json['questionNumber'] as num).toInt(),
        sectionId: json['sectionId'] as String,
        correctOptions: (json['correctOptions'] as List<dynamic>)
            .map((e) => e as String)
            .toList(),
        weightCorrect: (json['weightCorrect'] as num).toDouble(),
        weightWrong: (json['weightWrong'] as num?)?.toDouble() ?? 0.0,
        weightBlank: (json['weightBlank'] as num?)?.toDouble() ?? 0.0,
        isAnnulled: json['isAnnulled'] as bool? ?? false,
      );
}

enum BubbleReadState {
  marked('MARKED', 'Marcada'),
  blank('BLANK', 'Em branco'),
  multiple('MULTIPLE', 'Dupla marcação'),
  ambiguous('AMBIGUOUS', 'Ambígua');

  const BubbleReadState(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static BubbleReadState fromWire(String v) =>
      BubbleReadState.values.firstWhere(
        (s) => s.wireValue == v,
        orElse: () => BubbleReadState.blank,
      );
}

class QuestionReadResult {
  const QuestionReadResult({
    required this.state,
    required this.selected,
    required this.confidence,
  });

  final BubbleReadState state;
  final List<String> selected;
  final double confidence;

  String get displayToken {
    if (state == BubbleReadState.blank || selected.isEmpty) return '-';
    if (state == BubbleReadState.multiple) return 'MULTI';
    if (state == BubbleReadState.ambiguous) return '${selected.first}?';
    return selected.first;
  }

  Map<String, dynamic> toJson() => {
        'state': state.wireValue,
        'selected': selected,
        'confidence': confidence,
      };

  factory QuestionReadResult.fromJson(Map<String, dynamic> json) =>
      QuestionReadResult(
        state: BubbleReadState.fromWire(json['state'] as String),
        selected: (json['selected'] as List<dynamic>)
            .map((e) => e as String)
            .toList(),
        confidence: (json['confidence'] as num?)?.toDouble() ?? 0.9,
      );
}

enum SubmissionStatus {
  ok('ok', 'Corrigida'),
  conflict('conflict', 'Conflito'),
  edited('edited', 'Revisada'),
  unassigned('unassigned', 'Sem aluno');

  const SubmissionStatus(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static SubmissionStatus fromWire(String v) =>
      SubmissionStatus.values.firstWhere(
        (s) => s.wireValue == v,
        orElse: () => SubmissionStatus.ok,
      );
}

class Submission {
  const Submission({
    required this.id,
    required this.examId,
    this.studentId,
    this.detectedRoll,
    this.detectedStudentRef,
    this.paperSet = 'A',
    required this.answers,
    required this.objectiveScore,
    this.discursiveScore = 0.0,
    required this.totalScore,
    required this.correctCount,
    required this.wrongCount,
    required this.blankCount,
    required this.annulledCount,
    required this.status,
    this.warpedImagePath,
    this.manuallyEdited = false,
    required this.scannedAt,
  });

  final String id;
  final String examId;
  final String? studentId;
  final String? detectedRoll;
  final String? detectedStudentRef;
  final String paperSet;
  final Map<int, QuestionReadResult> answers;
  final double objectiveScore;
  final double discursiveScore;
  final double totalScore;
  final int correctCount;
  final int wrongCount;
  final int blankCount;
  final int annulledCount;
  final SubmissionStatus status;
  final String? warpedImagePath;
  final bool manuallyEdited;
  final DateTime scannedAt;

  bool get hasConflicts => answers.values.any(
        (a) =>
            a.state == BubbleReadState.multiple ||
            a.state == BubbleReadState.ambiguous,
      );

  double get accuracyRatio {
    final denom = correctCount + wrongCount + blankCount;
    if (denom <= 0) return 0;
    return correctCount / denom;
  }

  Submission copyWith({
    String? studentId,
    String? paperSet,
    Map<int, QuestionReadResult>? answers,
    double? objectiveScore,
    double? discursiveScore,
    double? totalScore,
    int? correctCount,
    int? wrongCount,
    int? blankCount,
    int? annulledCount,
    SubmissionStatus? status,
    String? warpedImagePath,
    bool? manuallyEdited,
    DateTime? scannedAt,
  }) =>
      Submission(
        id: id,
        examId: examId,
        studentId: studentId ?? this.studentId,
        detectedRoll: detectedRoll,
        detectedStudentRef: detectedStudentRef,
        paperSet: paperSet ?? this.paperSet,
        answers: answers ?? this.answers,
        objectiveScore: objectiveScore ?? this.objectiveScore,
        discursiveScore: discursiveScore ?? this.discursiveScore,
        totalScore: totalScore ?? this.totalScore,
        correctCount: correctCount ?? this.correctCount,
        wrongCount: wrongCount ?? this.wrongCount,
        blankCount: blankCount ?? this.blankCount,
        annulledCount: annulledCount ?? this.annulledCount,
        status: status ?? this.status,
        warpedImagePath: warpedImagePath ?? this.warpedImagePath,
        manuallyEdited: manuallyEdited ?? this.manuallyEdited,
        scannedAt: scannedAt ?? this.scannedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'examId': examId,
        'studentId': studentId,
        'detectedRoll': detectedRoll,
        'detectedStudentRef': detectedStudentRef,
        'paperSet': paperSet,
        'answers': answers.map((k, v) => MapEntry(k.toString(), v.toJson())),
        'objectiveScore': objectiveScore,
        'discursiveScore': discursiveScore,
        'totalScore': totalScore,
        'correctCount': correctCount,
        'wrongCount': wrongCount,
        'blankCount': blankCount,
        'annulledCount': annulledCount,
        'status': status.wireValue,
        'warpedImagePath': warpedImagePath,
        'manuallyEdited': manuallyEdited,
        'scannedAt': scannedAt.millisecondsSinceEpoch,
      };

  factory Submission.fromJson(Map<String, dynamic> json) => Submission(
        id: json['id'] as String,
        examId: json['examId'] as String,
        studentId: json['studentId'] as String?,
        detectedRoll: json['detectedRoll'] as String?,
        detectedStudentRef: json['detectedStudentRef'] as String?,
        paperSet: json['paperSet'] as String? ?? 'A',
        answers: (json['answers'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(
            int.parse(k),
            QuestionReadResult.fromJson(v as Map<String, dynamic>),
          ),
        ),
        objectiveScore: (json['objectiveScore'] as num).toDouble(),
        discursiveScore: (json['discursiveScore'] as num?)?.toDouble() ?? 0.0,
        totalScore: (json['totalScore'] as num).toDouble(),
        correctCount: (json['correctCount'] as num).toInt(),
        wrongCount: (json['wrongCount'] as num).toInt(),
        blankCount: (json['blankCount'] as num).toInt(),
        annulledCount: (json['annulledCount'] as num).toInt(),
        status: SubmissionStatus.fromWire(json['status'] as String),
        warpedImagePath: json['warpedImagePath'] as String?,
        manuallyEdited: json['manuallyEdited'] as bool? ?? false,
        scannedAt: DateTime.fromMillisecondsSinceEpoch(
            (json['scannedAt'] as num).toInt()),
      );
}

enum SheetSyncStatus {
  synced('synced', 'Sincronizada'),
  pending('pending', 'Pendente'),
  error('error', 'Erro');

  const SheetSyncStatus(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static SheetSyncStatus fromWire(String v) =>
      SheetSyncStatus.values.firstWhere(
        (s) => s.wireValue == v,
        orElse: () => SheetSyncStatus.pending,
      );
}

class SheetExportState {
  const SheetExportState({
    required this.examId,
    required this.googleSheetId,
    required this.googleSheetUrl,
    required this.lastSyncedAt,
    required this.lastSyncStatus,
    this.lastErrorMessage,
    required this.syncedSubmissionCount,
  });

  final String examId;
  final String googleSheetId;
  final String googleSheetUrl;
  final DateTime lastSyncedAt;
  final SheetSyncStatus lastSyncStatus;
  final String? lastErrorMessage;
  final int syncedSubmissionCount;

  SheetExportState copyWith({
    DateTime? lastSyncedAt,
    SheetSyncStatus? lastSyncStatus,
    String? lastErrorMessage,
    int? syncedSubmissionCount,
  }) =>
      SheetExportState(
        examId: examId,
        googleSheetId: googleSheetId,
        googleSheetUrl: googleSheetUrl,
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
        lastSyncStatus: lastSyncStatus ?? this.lastSyncStatus,
        lastErrorMessage: lastErrorMessage,
        syncedSubmissionCount:
            syncedSubmissionCount ?? this.syncedSubmissionCount,
      );

  Map<String, dynamic> toJson() => {
        'examId': examId,
        'googleSheetId': googleSheetId,
        'googleSheetUrl': googleSheetUrl,
        'lastSyncedAt': lastSyncedAt.millisecondsSinceEpoch,
        'lastSyncStatus': lastSyncStatus.wireValue,
        'lastErrorMessage': lastErrorMessage,
        'syncedSubmissionCount': syncedSubmissionCount,
      };

  factory SheetExportState.fromJson(Map<String, dynamic> json) =>
      SheetExportState(
        examId: json['examId'] as String,
        googleSheetId: json['googleSheetId'] as String,
        googleSheetUrl: json['googleSheetUrl'] as String,
        lastSyncedAt: DateTime.fromMillisecondsSinceEpoch(
            (json['lastSyncedAt'] as num).toInt()),
        lastSyncStatus:
            SheetSyncStatus.fromWire(json['lastSyncStatus'] as String),
        lastErrorMessage: json['lastErrorMessage'] as String?,
        syncedSubmissionCount: (json['syncedSubmissionCount'] as num).toInt(),
      );
}

class TeacherProfile {
  const TeacherProfile({
    this.teacherName = 'Prof. Marina Oliveira',
    this.schoolName = 'E.E. Monteiro Lobato',
    this.defaultSubject = 'Matemática',
    this.googleEmail,
    this.autoSaveOnCleanScan = true,
    this.soundEnabled = true,
    this.hapticsEnabled = true,
    this.tMarkThreshold = 0.28,
    this.laplacianMinVar = 85.0,
  });

  final String teacherName;
  final String schoolName;
  final String defaultSubject;
  final String? googleEmail;
  final bool autoSaveOnCleanScan;
  final bool soundEnabled;
  final bool hapticsEnabled;
  final double tMarkThreshold;
  final double laplacianMinVar;

  bool get isGoogleConnected => googleEmail != null && googleEmail!.isNotEmpty;

  TeacherProfile copyWith({
    String? teacherName,
    String? schoolName,
    String? defaultSubject,
    String? googleEmail,
    bool clearGoogleEmail = false,
    bool? autoSaveOnCleanScan,
    bool? soundEnabled,
    bool? hapticsEnabled,
    double? tMarkThreshold,
    double? laplacianMinVar,
  }) =>
      TeacherProfile(
        teacherName: teacherName ?? this.teacherName,
        schoolName: schoolName ?? this.schoolName,
        defaultSubject: defaultSubject ?? this.defaultSubject,
        googleEmail:
            clearGoogleEmail ? null : (googleEmail ?? this.googleEmail),
        autoSaveOnCleanScan: autoSaveOnCleanScan ?? this.autoSaveOnCleanScan,
        soundEnabled: soundEnabled ?? this.soundEnabled,
        hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
        tMarkThreshold: tMarkThreshold ?? this.tMarkThreshold,
        laplacianMinVar: laplacianMinVar ?? this.laplacianMinVar,
      );

  Map<String, dynamic> toJson() => {
        'teacherName': teacherName,
        'schoolName': schoolName,
        'defaultSubject': defaultSubject,
        'googleEmail': googleEmail,
        'autoSaveOnCleanScan': autoSaveOnCleanScan,
        'soundEnabled': soundEnabled,
        'hapticsEnabled': hapticsEnabled,
        'tMarkThreshold': tMarkThreshold,
        'laplacianMinVar': laplacianMinVar,
      };

  factory TeacherProfile.fromJson(Map<String, dynamic> json) => TeacherProfile(
        teacherName:
            json['teacherName'] as String? ?? 'Prof. Marina Oliveira',
        schoolName: json['schoolName'] as String? ?? 'E.E. Monteiro Lobato',
        defaultSubject: json['defaultSubject'] as String? ?? 'Matemática',
        googleEmail: json['googleEmail'] as String?,
        autoSaveOnCleanScan: json['autoSaveOnCleanScan'] as bool? ?? true,
        soundEnabled: json['soundEnabled'] as bool? ?? true,
        hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
        tMarkThreshold: (json['tMarkThreshold'] as num?)?.toDouble() ?? 0.28,
        laplacianMinVar: (json['laplacianMinVar'] as num?)?.toDouble() ?? 85.0,
      );
}
