import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/reports/export/student_report_pdf_generator.dart';
import 'package:gabarito_ia/features/scanner/engine/synthetic_sheet_renderer.dart';
import 'package:gabarito_ia/features/scanner/engine/vision_omr_engine.dart';

void main() {
  test('StudentReportPdfGenerator gera boletim individual PDF válido (%PDF-)', () async {
    final spec = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_20q_2up_misto_discursiva.json').readAsStringSync(),
    );
    final exam = Exam(
      id: 'e1',
      examCode8: '12345678',
      classId: 'c1',
      tplHash6: 'abcdef',
      templateSnapshotJson: spec.toJsonString(),
      title: 'Avaliação bimestral de frações',
      examDate: DateTime(2026, 12, 22),
      status: ExamStatus.grading,
      maxScore: 10.0,
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 22),
    );
    const student = Student(
      id: 's1',
      classId: 'c1',
      rollNumber: 7,
      studentRef: '007',
      name: 'Daniela Rocha',
    );
    final keys = [
      for (var i = 1; i <= 15; i++)
        AnswerKeyItem(
          examId: 'e1',
          questionNumber: i,
          sectionId: 'sec_obj',
          correctOptions: ['A'],
          weightCorrect: 0.4,
          isAnnulled: i == 3,
        ),
      for (var i = 16; i <= 20; i++)
        AnswerKeyItem(
          examId: 'e1',
          questionNumber: i,
          sectionId: 'sec_vf',
          correctOptions: ['V'],
          weightCorrect: 0.2,
        ),
    ];
    final sub = Submission(
      id: 'sub1',
      examId: 'e1',
      studentId: 's1',
      answers: {
        1: const QuestionReadResult(
          state: BubbleReadState.marked,
          selected: ['A'],
          confidence: 0.96,
        ),
        2: const QuestionReadResult(
          state: BubbleReadState.multiple,
          selected: ['A', 'B'],
          confidence: 0.32,
        ),
      },
      objectiveScore: 0.8,
      discursiveScore: 2.5,
      totalScore: 3.3,
      correctCount: 1,
      wrongCount: 1,
      blankCount: 17,
      annulledCount: 1,
      status: SubmissionStatus.edited,
      scannedAt: DateTime(2026, 12, 28),
    );

    final bytes = await StudentReportPdfGenerator.generate(
      exam: exam,
      spec: spec,
      schoolName: 'E.E. Monteiro Lobato',
      className: '9º Ano B',
      student: student,
      submission: sub,
      answerKey: keys,
    );

    expect(bytes.length, greaterThan(1000));
    expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');

    // Também valida boletim contendo a foto JPEG retificada do cartão (US-19).
    final spec4 = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final synthetic = SyntheticSheetRenderer.render(
      spec: spec4,
      filledAnswers: const {1: ['A'], 2: ['B']},
    );
    final scanRes = const VisionOmrEngine().processImage(
      image: synthetic,
      spec: spec4,
    );
    expect(scanRes.rectifiedImageJpeg, isNotNull);

    final bytesWithPhoto = await StudentReportPdfGenerator.generate(
      exam: exam,
      spec: spec4,
      schoolName: 'E.E. Monteiro Lobato',
      className: '9º Ano B',
      student: student,
      submission: sub,
      answerKey: keys.take(10).toList(),
      rectifiedImageJpeg: scanRes.rectifiedImageJpeg,
    );

    expect(bytesWithPhoto.length, greaterThan(bytes.length));
    expect(ascii.decode(bytesWithPhoto.sublist(0, 5)), '%PDF-');
  });
}
