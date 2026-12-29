import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/classroom_models.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/features/reports/sheets/google_sheets_api_client.dart';
import 'package:gabarito_ia/features/reports/sheets/google_sheets_exporter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  GoogleSheetsPayload samplePayload() {
    final spec = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final cls = SchoolClass(
      id: 'c1',
      name: '9º Ano B',
      academicYear: 2026,
      students: const [
        Student(id: 's1', classId: 'c1', rollNumber: 1, studentRef: '001', name: 'Alice'),
      ],
    );
    final exam = Exam(
      id: 'e1',
      examCode8: '12345678',
      classId: 'c1',
      tplHash6: 'abcdef',
      templateSnapshotJson: spec.toJsonString(),
      title: 'Quiz 10q',
      examDate: DateTime(2026, 12, 29),
      status: ExamStatus.grading,
      maxScore: 10.0,
      createdAt: DateTime(2026, 12, 29),
      updatedAt: DateTime(2026, 12, 29),
    );
    final keys = [
      for (var i = 1; i <= 10; i++)
        AnswerKeyItem(
          examId: 'e1',
          questionNumber: i,
          sectionId: 'sec_quiz',
          correctOptions: ['A'],
          weightCorrect: 1.0,
        ),
    ];
    return GoogleSheetsExporter.buildPayload(
      exam: exam,
      schoolClass: cls,
      spec: spec,
      answerKey: keys,
      submissions: const [],
    );
  }

  test('extractSpreadsheetId aceita URL completa ou ID direto', () {
    expect(
      GoogleSheetsApiClient.extractSpreadsheetId(
        'https://docs.google.com/spreadsheets/d/1AbCdEfGhIjKlMnOpQr/edit#gid=0',
      ),
      '1AbCdEfGhIjKlMnOpQr',
    );
    expect(
      GoogleSheetsApiClient.extractSpreadsheetId('1AbCdEfGhIjKlMnOpQr'),
      '1AbCdEfGhIjKlMnOpQr',
    );
    expect(GoogleSheetsApiClient.extractSpreadsheetId('curto'), isNull);
  });

  test('syncExam cria pasta Drive, planilha com 3 abas, fórmulas e formatação condicional', () async {
    final calls = <String>[];
    Map<String, dynamic>? valuesBody;
    Map<String, dynamic>? batchBody;

    final mock = MockClient((req) async {
      calls.add('${req.method} ${req.url.host}${req.url.path}');
      if (req.url.path.contains('/drive/v3/files') && req.method == 'GET') {
        return http.Response(jsonEncode({'files': []}), 200);
      }
      if (req.url.path.endsWith('/drive/v3/files') && req.method == 'POST') {
        return http.Response(jsonEncode({'id': 'folder_123'}), 200);
      }
      if (req.url.path.endsWith('/v4/spreadsheets') && req.method == 'POST') {
        return http.Response(jsonEncode({'spreadsheetId': 'sheet_999'}), 200);
      }
      if (req.url.path.contains('/drive/v3/files/sheet_999') && req.method == 'PATCH') {
        return http.Response('{}', 200);
      }
      if (req.url.path.endsWith('/values:batchUpdate')) {
        valuesBody = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response('{}', 200);
      }
      if (req.url.path.endsWith('/sheet_999:batchUpdate')) {
        batchBody = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response('{}', 200);
      }
      return http.Response('unexpected', 500);
    });

    final client = GoogleSheetsApiClient(
      client: mock,
      baseRetryDelay: const Duration(milliseconds: 1),
    );
    final res = await client.syncExam(
      accessToken: 'fake-token',
      payload: samplePayload(),
    );

    expect(res.folderId, 'folder_123');
    expect(res.spreadsheetId, 'sheet_999');
    expect(valuesBody?['valueInputOption'], 'USER_ENTERED');
    expect((valuesBody?['data'] as List).length, 3);
    final reqs = batchBody?['requests'] as List;
    expect(
      reqs.any((r) => (r as Map).containsKey('addConditionalFormatRule')),
      isTrue,
    );
  });

  test('syncExam faz retry exponencial em 429 e trata 404 / 401 com exceções tipadas', () async {
    var attempts = 0;
    final mock429 = MockClient((req) async {
      attempts++;
      if (attempts < 2) return http.Response('rate limit', 429);
      return http.Response(jsonEncode({'files': [{'id': 'f1'}]}), 200);
    });
    final c429 = GoogleSheetsApiClient(
      client: mock429,
      baseRetryDelay: const Duration(milliseconds: 1),
    );
    expect(await c429.ensureFolder(accessToken: 't'), 'f1');
    expect(attempts, 2);

    final mock404 = MockClient((req) async {
      if (req.url.path.contains('/drive/v3/files')) {
        return http.Response(jsonEncode({'files': [{'id': 'f1'}]}), 200);
      }
      return http.Response('not found', 404);
    });
    final c404 = GoogleSheetsApiClient(
      client: mock404,
      baseRetryDelay: const Duration(milliseconds: 1),
    );
    await expectLater(
      () => c404.syncExam(
        accessToken: 't',
        payload: samplePayload(),
        existingSpreadsheetId: 'deleted_sheet_id',
      ),
      throwsA(isA<SpreadsheetDeletedException>()),
    );

    final mock401 = MockClient((_) async => http.Response('unauthorized', 401));
    final c401 = GoogleSheetsApiClient(
      client: mock401,
      baseRetryDelay: const Duration(milliseconds: 1),
    );
    await expectLater(
      () => c401.ensureFolder(accessToken: 'expired'),
      throwsA(isA<AuthExpiredException>()),
    );
  });

  test('importClass detecta colunas Nº, Nome e E-mail e ignora linhas vazias', () async {
    final mock = MockClient((req) async {
      if (req.url.path.endsWith('/values/${Uri.encodeComponent("'Chamada'!A1:F500")}')) {
        return http.Response(
          jsonEncode({
            'values': [
              ['Nº', 'Nome do Aluno', 'E-mail'],
              ['01', 'Alice Ferreira', 'alice@escola.br'],
              ['', '', ''],
              ['02', 'Bruno Lima', ''],
            ],
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'properties': {'title': 'Lista 9B'},
          'sheets': [
            {'properties': {'title': 'Chamada'}},
          ],
        }),
        200,
      );
    });
    final client = GoogleSheetsApiClient(
      client: mock,
      baseRetryDelay: const Duration(milliseconds: 1),
    );
    final preview = await client.importClass(
      accessToken: 't',
      spreadsheetUrlOrId: '1AbCdEfGhIjKlMnOpQr',
    );
    expect(preview.spreadsheetTitle, 'Lista 9B');
    expect(preview.students.length, 2);
    expect(preview.skippedEmptyRows, 1);
    expect(preview.students.first.name, 'Alice Ferreira');
    expect(preview.students.first.email, 'alice@escola.br');
  });
}
