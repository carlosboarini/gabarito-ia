import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../sheets/google_sheets_exporter.dart';

/// Gera uma pasta de trabalho Excel `.xlsx` (OOXML) real e 100% offline
/// a partir de um [GoogleSheetsPayload], preservando abas, fórmulas e
/// formatação de cabeçalho e percentuais (`US-20`).
class XlsxWorkbookGenerator {
  const XlsxWorkbookGenerator._();

  static final RegExp _numericPattern = RegExp(r'^-?\d+(\.\d+)?$');
  static final RegExp _invalidSheetChars = RegExp(r'[:\\/?*\[\]]');

  static Uint8List generate(GoogleSheetsPayload payload) {
    final archive = Archive();
    final tabs = payload.tabs;
    final sheetNames = _dedupeAndSanitizeNames(tabs.map((t) => t.title).toList());

    void addXml(String path, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addXml('[Content_Types].xml', _contentTypesXml(tabs.length));
    addXml('_rels/.rels', _rootRelsXml());
    addXml('xl/workbook.xml', _workbookXml(sheetNames));
    addXml('xl/_rels/workbook.xml.rels', _workbookRelsXml(tabs.length));
    addXml('xl/styles.xml', _stylesXml());

    for (var i = 0; i < tabs.length; i++) {
      addXml('xl/worksheets/sheet${i + 1}.xml', _worksheetXml(tabs[i]));
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  static List<String> _dedupeAndSanitizeNames(List<String> rawNames) {
    final used = <String>{};
    final result = <String>[];
    for (var i = 0; i < rawNames.length; i++) {
      var clean = rawNames[i].replaceAll(_invalidSheetChars, ' ').trim();
      if (clean.isEmpty) clean = 'Aba ${i + 1}';
      if (clean.length > 31) clean = clean.substring(0, 31).trim();
      var candidate = clean;
      var suffix = 2;
      while (used.contains(candidate)) {
        final tail = ' ($suffix)';
        final maxBase = 31 - tail.length;
        candidate =
            '${clean.length > maxBase ? clean.substring(0, maxBase).trim() : clean}$tail';
        suffix++;
      }
      used.add(candidate);
      result.add(candidate);
    }
    return result;
  }

  static String _escapeXml(String input) => input
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String _colRef(int colIndex) {
    var n = colIndex + 1;
    final buf = StringBuffer();
    while (n > 0) {
      final rem = (n - 1) % 26;
      buf.writeCharCode(65 + rem);
      n = (n - 1) ~/ 26;
    }
    return buf.toString().split('').reversed.join();
  }

  static String _contentTypesXml(int sheetCount) {
    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln(
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">',
      )
      ..writeln(
        '  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>',
      )
      ..writeln('  <Default Extension="xml" ContentType="application/xml"/>')
      ..writeln(
        '  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>',
      )
      ..writeln(
        '  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>',
      );
    for (var i = 0; i < sheetCount; i++) {
      buf.writeln(
        '  <Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>',
      );
    }
    buf.writeln('</Types>');
    return buf.toString();
  }

  static String _rootRelsXml() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\n'
      '  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>\n'
      '</Relationships>\n';

  static String _workbookXml(List<String> sheetNames) {
    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln(
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">',
      )
      ..writeln('  <sheets>');
    for (var i = 0; i < sheetNames.length; i++) {
      buf.writeln(
        '    <sheet name="${_escapeXml(sheetNames[i])}" sheetId="${i + 1}" r:id="rId${i + 1}"/>',
      );
    }
    buf
      ..writeln('  </sheets>')
      ..writeln('</workbook>');
    return buf.toString();
  }

  static String _workbookRelsXml(int sheetCount) {
    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln(
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">',
      );
    for (var i = 0; i < sheetCount; i++) {
      buf.writeln(
        '  <Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>',
      );
    }
    buf
      ..writeln(
        '  <Relationship Id="rId${sheetCount + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>',
      )
      ..writeln('</Relationships>');
    return buf.toString();
  }

  static String _stylesXml() =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">\n'
      '  <numFmts count="1">\n'
      '    <numFmt numFmtId="164" formatCode="0.0%"/>\n'
      '  </numFmts>\n'
      '  <fonts count="2">\n'
      '    <font><sz val="11"/><name val="Calibri"/></font>\n'
      '    <font><b/><sz val="11"/><color rgb="FF101828"/><name val="Calibri"/></font>\n'
      '  </fonts>\n'
      '  <fills count="3">\n'
      '    <fill><patternFill patternType="none"/></fill>\n'
      '    <fill><patternFill patternType="gray125"/></fill>\n'
      '    <fill><patternFill patternType="solid"><fgColor rgb="FFEBF1FD"/><bgColor indexed="64"/></patternFill></fill>\n'
      '  </fills>\n'
      '  <borders count="2">\n'
      '    <border><left/><right/><top/><bottom/><diagonal/></border>\n'
      '    <border><left/><right/><top/><bottom style="thin"><color rgb="FFD8DEE8"/></bottom><diagonal/></border>\n'
      '  </borders>\n'
      '  <cellStyleXfs count="1">\n'
      '    <xf numFmtId="0" fontId="0" fillId="0" borderId="0"/>\n'
      '  </cellStyleXfs>\n'
      '  <cellXfs count="3">\n'
      '    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>\n'
      '    <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1"/>\n'
      '    <xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/>\n'
      '  </cellXfs>\n'
      '</styleSheet>\n';

  static bool _isPercentHeader(String header) {
    final lower = header.toLowerCase();
    return lower.contains('%') || lower.contains('dificuldade');
  }

  static String _worksheetXml(SheetsTabPreview tab) {
    final buf = StringBuffer()
      ..writeln('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..writeln(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">',
      )
      ..writeln('  <sheetData>');

    // Linha 1: cabeçalhos em negrito com fundo suave.
    buf.writeln('    <row r="1">');
    for (var c = 0; c < tab.headers.length; c++) {
      final ref = '${_colRef(c)}1';
      buf.writeln(
        '      <c r="$ref" s="1" t="inlineStr"><is><t xml:space="preserve">${_escapeXml(tab.headers[c])}</t></is></c>',
      );
    }
    buf.writeln('    </row>');

    // Linhas de dados.
    for (var r = 0; r < tab.rows.length; r++) {
      final rowNum = r + 2;
      final row = tab.rows[r];
      buf.writeln('    <row r="$rowNum">');
      for (var c = 0; c < row.length; c++) {
        final raw = row[c];
        if (raw.isEmpty) continue;
        final ref = '${_colRef(c)}$rowNum';
        final header = c < tab.headers.length ? tab.headers[c] : '';
        final isPct = _isPercentHeader(header);

        if (raw.startsWith('=')) {
          final formula = _escapeXml(raw.substring(1));
          final styleAttr = isPct ? ' s="2"' : '';
          buf.writeln('      <c r="$ref"$styleAttr><f>$formula</f></c>');
        } else if (_numericPattern.hasMatch(raw) && double.tryParse(raw) != null) {
          final styleAttr = isPct ? ' s="2"' : '';
          buf.writeln('      <c r="$ref"$styleAttr t="n"><v>$raw</v></c>');
        } else {
          buf.writeln(
            '      <c r="$ref" t="inlineStr"><is><t xml:space="preserve">${_escapeXml(raw)}</t></is></c>',
          );
        }
      }
      buf.writeln('    </row>');
    }

    buf
      ..writeln('  </sheetData>')
      ..writeln('</worksheet>');
    return buf.toString();
  }
}
