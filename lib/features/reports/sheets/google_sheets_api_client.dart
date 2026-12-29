import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import 'google_sheets_exporter.dart';

class SpreadsheetDeletedException implements Exception {
  const SpreadsheetDeletedException(this.spreadsheetId);
  final String spreadsheetId;

  @override
  String toString() =>
      'A planilha ($spreadsheetId) não foi encontrada no Google Drive.';
}

class AuthExpiredException implements Exception {
  const AuthExpiredException([this.message = 'Token Google expirado ou sem permissão.']);
  final String message;

  @override
  String toString() => message;
}

class SheetsQuotaException implements Exception {
  const SheetsQuotaException([this.message = 'Limite temporário da API Google Sheets atingido.']);
  final String message;

  @override
  String toString() => message;
}

class SheetsSyncResult {
  const SheetsSyncResult({
    required this.spreadsheetId,
    required this.spreadsheetUrl,
    required this.folderId,
    required this.syncedAt,
  });

  final String spreadsheetId;
  final String spreadsheetUrl;
  final String folderId;
  final DateTime syncedAt;
}

class ImportedStudentRow {
  const ImportedStudentRow({
    required this.rollNumber,
    required this.name,
    this.email,
  });

  final int rollNumber;
  final String name;
  final String? email;
}

class ImportedSheetClassPreview {
  const ImportedSheetClassPreview({
    required this.spreadsheetId,
    required this.spreadsheetTitle,
    required this.tabs,
    required this.selectedTab,
    required this.students,
    required this.skippedEmptyRows,
  });

  final String spreadsheetId;
  final String spreadsheetTitle;
  final List<String> tabs;
  final String selectedTab;
  final List<ImportedStudentRow> students;
  final int skippedEmptyRows;
}

/// Cliente REST real para **Google Sheets API v4** e **Google Drive API v3**
/// usando escopos mínimos (`drive.file` + `spreadsheets`), com retry
/// exponencial para `429`/`503` e tratamento tipado de `404`/`401`/`403`.
class GoogleSheetsApiClient {
  GoogleSheetsApiClient({
    http.Client? client,
    this.baseRetryDelay = const Duration(milliseconds: 500),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final Duration baseRetryDelay;

  static const _driveBase = 'https://www.googleapis.com/drive/v3';
  static const _sheetsBase = 'https://sheets.googleapis.com/v4/spreadsheets';

  /// Extrai o `spreadsheetId` de uma URL completa ou retorna o próprio ID.
  static String? extractSpreadsheetId(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final urlMatch =
        RegExp(r'/spreadsheets/d/([a-zA-Z0-9_-]{10,})').firstMatch(trimmed);
    if (urlMatch != null) return urlMatch.group(1);
    if (RegExp(r'^[a-zA-Z0-9_-]{10,}$').hasMatch(trimmed)) return trimmed;
    return null;
  }

  /// Garante a existência da pasta raiz `Gabarito IA` no Google Drive.
  Future<String> ensureFolder({
    required String accessToken,
    String folderName = 'Gabarito IA',
  }) async {
    final query = Uri.encodeQueryComponent(
      "mimeType='application/vnd.google-apps.folder' and name='$folderName' and trashed=false",
    );
    final listUri = Uri.parse(
      '$_driveBase/files?q=$query&fields=files(id,name)&pageSize=1',
    );
    final listRes = await _sendWithRetry(
      () => _client.get(listUri, headers: _headers(accessToken)),
    );
    final listJson = jsonDecode(listRes.body) as Map<String, dynamic>;
    final files = (listJson['files'] as List<dynamic>? ?? const []);
    if (files.isNotEmpty) {
      return (files.first as Map<String, dynamic>)['id'] as String;
    }

    final createUri = Uri.parse('$_driveBase/files?fields=id');
    final createRes = await _sendWithRetry(
      () => _client.post(
        createUri,
        headers: _headers(accessToken),
        body: jsonEncode({
          'name': folderName,
          'mimeType': 'application/vnd.google-apps.folder',
        }),
      ),
    );
    final created = jsonDecode(createRes.body) as Map<String, dynamic>;
    return created['id'] as String;
  }

  /// Cria ou atualiza de forma idempotente a planilha com as 3 abas,
  /// fórmulas `USER_ENTERED`, cabeçalhos congelados e formatação condicional.
  Future<SheetsSyncResult> syncExam({
    required String accessToken,
    required GoogleSheetsPayload payload,
    String? existingSpreadsheetId,
  }) async {
    final folderId = await ensureFolder(accessToken: accessToken);
    String spreadsheetId;
    final sheetIdsByTitle = <String, int>{};

    if (existingSpreadsheetId != null && existingSpreadsheetId.isNotEmpty) {
      final metaUri = Uri.parse(
        '$_sheetsBase/$existingSpreadsheetId?fields=spreadsheetId,sheets.properties(sheetId,title)',
      );
      final metaRes = await _sendWithRetry(
        () => _client.get(metaUri, headers: _headers(accessToken)),
        spreadsheetIdFor404: existingSpreadsheetId,
      );
      final meta = jsonDecode(metaRes.body) as Map<String, dynamic>;
      spreadsheetId = meta['spreadsheetId'] as String;
      for (final s in (meta['sheets'] as List<dynamic>? ?? const [])) {
        final props =
            (s as Map<String, dynamic>)['properties'] as Map<String, dynamic>;
        sheetIdsByTitle[props['title'] as String] =
            (props['sheetId'] as num).toInt();
      }
    } else {
      final createRes = await _sendWithRetry(
        () => _client.post(
          Uri.parse(_sheetsBase),
          headers: _headers(accessToken),
          body: jsonEncode({
            'properties': {'title': payload.spreadsheetTitle},
            'sheets': [
              for (var i = 0; i < payload.tabs.length; i++)
                {
                  'properties': {
                    'sheetId': i + 1,
                    'title': payload.tabs[i].title,
                    'index': i,
                    'gridProperties': {
                      'frozenRowCount': i == 1 ? 2 : 1,
                    },
                  },
                },
            ],
          }),
        ),
      );
      final created = jsonDecode(createRes.body) as Map<String, dynamic>;
      spreadsheetId = created['spreadsheetId'] as String;
      for (var i = 0; i < payload.tabs.length; i++) {
        sheetIdsByTitle[payload.tabs[i].title] = i + 1;
      }

      // Move a planilha para a pasta `Gabarito IA`.
      await _sendWithRetry(
        () => _client.patch(
          Uri.parse('$_driveBase/files/$spreadsheetId?addParents=$folderId'),
          headers: _headers(accessToken),
        ),
      );
    }

    // 1. Grava os valores e fórmulas em uma única chamada `values:batchUpdate`.
    final valueData = [
      for (final tab in payload.tabs)
        {
          'range': "'${tab.title}'!A1",
          'values': [tab.headers, ...tab.rows],
        },
    ];

    await _sendWithRetry(
      () => _client.post(
        Uri.parse('$_sheetsBase/$spreadsheetId/values:batchUpdate'),
        headers: _headers(accessToken),
        body: jsonEncode({
          'valueInputOption': 'USER_ENTERED',
          'data': valueData,
        }),
      ),
      spreadsheetIdFor404: spreadsheetId,
    );

    // 2. Aplica negrito nos cabeçalhos e regras de formatação condicional.
    final requests = <Map<String, dynamic>>[];
    for (final tab in payload.tabs) {
      final sid = sheetIdsByTitle[tab.title];
      if (sid == null) continue;
      requests.add({
        'repeatCell': {
          'range': {
            'sheetId': sid,
            'startRowIndex': 0,
            'endRowIndex': 1,
          },
          'cell': {
            'userEnteredFormat': {
              'textFormat': {'bold': true},
              'backgroundColor': {'red': 0.93, 'green': 0.95, 'blue': 0.98},
            },
          },
          'fields': 'userEnteredFormat(textFormat,backgroundColor)',
        },
      });
    }

    // Regras condicionais na aba Matriz de Respostas.
    final matrizSheetId = sheetIdsByTitle['Matriz de Respostas'];
    if (matrizSheetId != null && payload.tabs.length >= 2) {
      final qColCount = math.max(1, payload.tabs[1].headers.length - 4);
      final range = {
        'sheetId': matrizSheetId,
        'startRowIndex': 2,
        'startColumnIndex': 3,
        'endColumnIndex': 3 + qColCount,
      };
      requests.addAll([
        _condRule(
          range: range,
          formula: '=D3=D\$2',
          bg: const {'red': 0.85, 'green': 0.92, 'blue': 0.83},
        ),
        _condRule(
          range: range,
          formula: '=AND(D3<>"-",D3<>"",D3<>D\$2,D\$2<>"ANUL.")',
          bg: const {'red': 0.96, 'green': 0.80, 'blue': 0.80},
        ),
        _condRule(
          range: range,
          formula: '=D3="-"',
          bg: const {'red': 0.94, 'green': 0.94, 'blue': 0.94},
        ),
        _condRule(
          range: range,
          formula: '=D\$2="ANUL."',
          bg: const {'red': 1.0, 'green': 0.95, 'blue': 0.80},
        ),
      ]);
    }

    if (requests.isNotEmpty) {
      await _sendWithRetry(
        () => _client.post(
          Uri.parse('$_sheetsBase/$spreadsheetId:batchUpdate'),
          headers: _headers(accessToken),
          body: jsonEncode({'requests': requests}),
        ),
        spreadsheetIdFor404: spreadsheetId,
      );
    }

    return SheetsSyncResult(
      spreadsheetId: spreadsheetId,
      spreadsheetUrl: 'https://docs.google.com/spreadsheets/d/$spreadsheetId/edit',
      folderId: folderId,
      syncedAt: DateTime.now(),
    );
  }

  /// Lê abas e importa alunos com detecção automática das colunas `Nº`, `Nome` e `E-mail`.
  Future<ImportedSheetClassPreview> importClass({
    required String accessToken,
    required String spreadsheetUrlOrId,
    String? tabName,
  }) async {
    final id = extractSpreadsheetId(spreadsheetUrlOrId);
    if (id == null) {
      throw const FormatException('Link ou ID da planilha Google inválido.');
    }

    final metaUri = Uri.parse(
      '$_sheetsBase/$id?fields=properties.title,sheets.properties.title',
    );
    final metaRes = await _sendWithRetry(
      () => _client.get(metaUri, headers: _headers(accessToken)),
      spreadsheetIdFor404: id,
    );
    final meta = jsonDecode(metaRes.body) as Map<String, dynamic>;
    final title =
        (meta['properties'] as Map<String, dynamic>)['title'] as String? ??
            'Planilha sem título';
    final tabs = (meta['sheets'] as List<dynamic>? ?? const [])
        .map((e) => ((e as Map<String, dynamic>)['properties']
            as Map<String, dynamic>)['title'] as String)
        .toList();
    if (tabs.isEmpty) {
      throw const FormatException('A planilha não possui abas.');
    }
    final chosenTab =
        (tabName != null && tabs.contains(tabName)) ? tabName : tabs.first;

    final valuesUri = Uri.parse(
      '$_sheetsBase/$id/values/${Uri.encodeComponent("'$chosenTab'!A1:F500")}',
    );
    final valuesRes = await _sendWithRetry(
      () => _client.get(valuesUri, headers: _headers(accessToken)),
      spreadsheetIdFor404: id,
    );
    final valuesJson = jsonDecode(valuesRes.body) as Map<String, dynamic>;
    final rows = (valuesJson['values'] as List<dynamic>? ?? const [])
        .map((r) => (r as List<dynamic>).map((c) => c.toString()).toList())
        .toList();

    var rollCol = -1;
    var nameCol = -1;
    var emailCol = -1;
    var startRow = 0;

    if (rows.isNotEmpty) {
      final header = rows.first.map((h) => h.toLowerCase().trim()).toList();
      for (var c = 0; c < header.length; c++) {
        final h = header[c];
        if (rollCol < 0 &&
            (h.contains('nº') ||
                h.contains('num') ||
                h.contains('chamada') ||
                h.contains('matric') ||
                h == 'roll')) {
          rollCol = c;
        } else if (nameCol < 0 &&
            (h.contains('nome') ||
                h.contains('aluno') ||
                h.contains('estudante') ||
                h == 'name')) {
          nameCol = c;
        } else if (emailCol < 0 &&
            (h.contains('email') || h.contains('e-mail'))) {
          emailCol = c;
        }
      }
      if (nameCol >= 0 || rollCol >= 0) {
        startRow = 1;
      }
    }
    if (nameCol < 0) {
      nameCol = (rows.isNotEmpty && rows.first.length >= 2) ? 1 : 0;
    }

    final students = <ImportedStudentRow>[];
    var skipped = 0;
    var nextAutoRoll = 1;

    for (var r = startRow; r < rows.length; r++) {
      final row = rows[r];
      final rawName = nameCol < row.length ? row[nameCol].trim() : '';
      if (rawName.isEmpty) {
        skipped++;
        continue;
      }
      final parsedRoll = (rollCol >= 0 && rollCol < row.length)
          ? int.tryParse(row[rollCol].trim())
          : null;
      final roll = parsedRoll ?? nextAutoRoll;
      nextAutoRoll = math.max(nextAutoRoll, roll + 1);
      final rawEmail =
          (emailCol >= 0 && emailCol < row.length) ? row[emailCol].trim() : '';
      students.add(
        ImportedStudentRow(
          rollNumber: roll,
          name: rawName,
          email: rawEmail.isEmpty ? null : rawEmail,
        ),
      );
    }

    return ImportedSheetClassPreview(
      spreadsheetId: id,
      spreadsheetTitle: title,
      tabs: tabs,
      selectedTab: chosenTab,
      students: students,
      skippedEmptyRows: skipped,
    );
  }

  Map<String, dynamic> _condRule({
    required Map<String, dynamic> range,
    required String formula,
    required Map<String, double> bg,
  }) =>
      {
        'addConditionalFormatRule': {
          'rule': {
            'ranges': [range],
            'booleanRule': {
              'condition': {
                'type': 'CUSTOM_FORMULA',
                'values': [
                  {'userEnteredValue': formula},
                ],
              },
              'format': {'backgroundColor': bg},
            },
          },
          'index': 0,
        },
      };

  Map<String, String> _headers(String token) => {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };

  Future<http.Response> _sendWithRetry(
    Future<http.Response> Function() request, {
    String? spreadsheetIdFor404,
  }) async {
    const maxAttempts = 3;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final res = await request();
      if (res.statusCode >= 200 && res.statusCode < 300) return res;
      if (res.statusCode == 404 && spreadsheetIdFor404 != null) {
        throw SpreadsheetDeletedException(spreadsheetIdFor404);
      }
      if (res.statusCode == 401 || res.statusCode == 403) {
        throw AuthExpiredException(
          'Acesso negado (${res.statusCode}). Reconecte sua conta Google.',
        );
      }
      if (res.statusCode == 429 || res.statusCode == 503) {
        if (attempt == maxAttempts - 1) {
          throw const SheetsQuotaException();
        }
        final delay = baseRetryDelay * (1 << attempt);
        await Future<void>.delayed(delay);
        continue;
      }
      throw http.ClientException(
        'Erro Google API (${res.statusCode}): ${res.body}',
      );
    }
    throw const SheetsQuotaException();
  }
}
