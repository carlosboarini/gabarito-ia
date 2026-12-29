import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/reports/export/xlsx_workbook_generator.dart';
import 'package:gabarito_ia/features/reports/sheets/google_sheets_exporter.dart';

void main() {
  test('US-20: gera workbook OOXML .xlsx válido com 3 abas, fórmulas e escape XML', () {
    final spec = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    const schoolClass = SchoolClass(
      id: 'c1',
      name: '9º Ano B & C',
      academicYear: 2026,
      students: [
        Student(
          id: 's1',
          classId: 'c1',
          rollNumber: 1,
          studentRef: '001',
          name: 'Ana <Silva> & Souza',
        ),
        Student(
          id: 's2',
          classId: 'c1',
          rollNumber: 2,
          studentRef: '002',
          name: 'Bruno Oliveira',
        ),
      ],
    );
    final exam = Exam(
      id: 'e1',
      examCode8: '12345678',
      classId: 'c1',
      tplHash6: 'abcdef',
      templateSnapshotJson: spec.toJsonString(),
      title: 'Quiz de Álgebra',
      examDate: DateTime(2026, 12, 22),
      status: ExamStatus.grading,
      maxScore: 10.0,
      createdAt: DateTime(2026, 12, 20),
      updatedAt: DateTime(2026, 12, 22),
    );
    final keys = [
      for (var q = 1; q <= 10; q++)
        AnswerKeyItem(
          examId: 'e1',
          questionNumber: q,
          sectionId: 'sec_obj',
          correctOptions: ['A'],
          weightCorrect: 1.0,
        ),
    ];
    final subs = [
      Submission(
        id: 'sub1',
        examId: 'e1',
        studentId: 's1',
        answers: {
          for (var q = 1; q <= 10; q++)
            q: const QuestionReadResult(
              state: BubbleReadState.marked,
              selected: ['A'],
              confidence: 0.98,
            ),
        },
        objectiveScore: 10.0,
        totalScore: 10.0,
        correctCount: 10,
        wrongCount: 0,
        blankCount: 0,
        annulledCount: 0,
        status: SubmissionStatus.ok,
        scannedAt: DateTime(2026, 12, 28, 10, 30),
      ),
    ];

    final payload = GoogleSheetsExporter.buildPayload(
      exam: exam,
      schoolClass: schoolClass,
      spec: spec,
      answerKey: keys,
      submissions: subs,
    );
    final bytes = XlsxWorkbookGenerator.generate(payload);

    // Assinatura ZIP PK\x03\x04
    expect(bytes.length, greaterThan(500));
    expect(bytes.sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]);

    final archive = ZipDecoder().decodeBytes(bytes);
    final paths = archive.files.map((f) => f.name).toSet();

    expect(
      paths,
      containsAll([
        '[Content_Types].xml',
        '_rels/.rels',
        'xl/workbook.xml',
        'xl/_rels/workbook.xml.rels',
        'xl/styles.xml',
        'xl/worksheets/sheet1.xml',
        'xl/worksheets/sheet2.xml',
        'xl/worksheets/sheet3.xml',
      ]),
    );

    final sheet1Xml = utf8.decode(
      archive.findFile('xl/worksheets/sheet1.xml')!.content as List<int>,
    );
    expect(sheet1Xml, contains('<f>IF('));
    expect(sheet1Xml, contains('<f>AVERAGE('));
    expect(sheet1Xml, contains('Ana &lt;Silva&gt; &amp; Souza'));
    expect(sheet1Xml, isNot(contains('<Silva>')));
  });
}
