import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';

/// Gerador de Boletim Individual em PDF (A4) no estilo editorial
/// "Caderno & Caneta Bic" — pronto para enviar ao aluno ou responsável.
class StudentReportPdfGenerator {
  const StudentReportPdfGenerator._();

  static final PdfColor _ink = PdfColor.fromInt(0xFF101828);
  static final PdfColor _graphite = PdfColor.fromInt(0xFF526071);
  static final PdfColor _border = PdfColor.fromInt(0xFFD8DEE8);
  static final PdfColor _paperTint = PdfColor.fromInt(0xFFF8F9FB);
  static final PdfColor _blue = PdfColor.fromInt(0xFF1A4BD6);
  static final PdfColor _green = PdfColor.fromInt(0xFF13795B);
  static final PdfColor _red = PdfColor.fromInt(0xFFC62828);
  static final PdfColor _amber = PdfColor.fromInt(0xFFB45309);

  static String _safe(String text) => text
      .replaceAll('\u2013', '-')
      .replaceAll('\u2014', '-')
      .replaceAll('\u2026', '...');

  static Future<Uint8List> generate({
    required Exam exam,
    required TemplateSpec spec,
    required String schoolName,
    required String className,
    required Student student,
    required Submission submission,
    required List<AnswerKeyItem> answerKey,
    Uint8List? rectifiedImageJpeg,
  }) async {
    final doc = pw.Document(
      title: _safe('Boletim - ${student.name} - ${exam.title}'),
      author: 'Gabarito IA',
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => _buildStudentWidgets(
          exam: exam,
          spec: spec,
          schoolName: schoolName,
          className: className,
          student: student,
          submission: submission,
          answerKey: answerKey,
          rectifiedImageJpeg: rectifiedImageJpeg,
        ),
      ),
    );

    return doc.save();
  }

  /// Gera um único PDF contendo o boletim individual de cada aluno corrigido,
  /// ordenado por número de chamada.
  static Future<Uint8List> generateClassPack({
    required Exam exam,
    required TemplateSpec spec,
    required String schoolName,
    required String className,
    required List<Student> students,
    required List<Submission> submissions,
    required List<AnswerKeyItem> answerKey,
    Map<String, Uint8List> rectifiedBySubmissionId = const {},
  }) async {
    final doc = pw.Document(
      title: _safe('Boletins - ${exam.title}'),
      author: 'Gabarito IA',
    );

    final studentById = {for (final s in students) s.id: s};
    final matched = <({Student student, Submission submission})>[];
    for (final sub in submissions) {
      final st = sub.studentId != null ? studentById[sub.studentId!] : null;
      if (st != null) {
        matched.add((student: st, submission: sub));
      }
    }
    matched.sort((a, b) => a.student.rollNumber.compareTo(b.student.rollNumber));

    if (matched.isEmpty) {
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (_) => pw.Center(
            child: pw.Text(
              _safe('Nenhuma prova corrigida encontrada para esta turma.'),
              style: pw.TextStyle(fontSize: 12, color: _graphite),
            ),
          ),
        ),
      );
      return doc.save();
    }

    for (final entry in matched) {
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (context) => _buildStudentWidgets(
            exam: exam,
            spec: spec,
            schoolName: schoolName,
            className: className,
            student: entry.student,
            submission: entry.submission,
            answerKey: answerKey,
            rectifiedImageJpeg: rectifiedBySubmissionId[entry.submission.id],
          ),
        ),
      );
    }

    return doc.save();
  }

  static List<pw.Widget> _buildStudentWidgets({
    required Exam exam,
    required TemplateSpec spec,
    required String schoolName,
    required String className,
    required Student student,
    required Submission submission,
    required List<AnswerKeyItem> answerKey,
    Uint8List? rectifiedImageJpeg,
  }) {
    final sortedKeys = answerKey
        .where((k) => k.paperSet == submission.paperSet)
        .toList()
      ..sort((a, b) => a.questionNumber.compareTo(b.questionNumber));

    final decimals = spec.gradingDefaults.roundingDecimals;
    final scoreStr =
        submission.totalScore.toStringAsFixed(decimals).replaceAll('.', ',');
    final maxStr = exam.maxScore.toStringAsFixed(decimals).replaceAll('.', ',');
    final pctStr = '${(submission.accuracyRatio * 100).round()}%';
    final dateStr = DateFormat('dd/MM/yyyy').format(exam.examDate);

    return [
      // Cabeçalho editorial com fio Azul Bic
      pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 12),
        decoration: pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(color: _blue, width: 2),
          ),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    _safe(schoolName),
                    style: pw.TextStyle(fontSize: 10, color: _graphite),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    _safe(exam.title),
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      color: _ink,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    _safe(
                      '$className  |  Data: $dateStr  |  Caderno ${submission.paperSet}',
                    ),
                    style: pw.TextStyle(fontSize: 9.5, color: _graphite),
                  ),
                ],
              ),
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: pw.BoxDecoration(
                color: _paperTint,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                border: pw.Border.all(color: _border),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Nota final',
                    style: pw.TextStyle(fontSize: 8.5, color: _graphite),
                  ),
                  pw.Text(
                    '$scoreStr / $maxStr',
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      color: _blue,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),

      pw.SizedBox(height: 16),

      // Identificação do aluno
      pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          color: _paperTint,
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
          border: pw.Border.all(color: _border),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Aluno',
                  style: pw.TextStyle(fontSize: 8.5, color: _graphite),
                ),
                pw.Text(
                  _safe('${student.rollLabel} - ${student.name}'),
                  style: pw.TextStyle(
                    fontSize: 12.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _ink,
                  ),
                ),
              ],
            ),
            pw.Text(
              'Aproveitamento: $pctStr',
              style: pw.TextStyle(
                fontSize: 11,
                fontWeight: pw.FontWeight.bold,
                color: _ink,
              ),
            ),
          ],
        ),
      ),

      pw.SizedBox(height: 14),

      // Faixa de resumo
      pw.Row(
        children: [
          _statBox('Acertos', '${submission.correctCount}', _green),
          pw.SizedBox(width: 8),
          _statBox('Erros', '${submission.wrongCount}', _red),
          pw.SizedBox(width: 8),
          _statBox('Em branco', '${submission.blankCount}', _graphite),
          pw.SizedBox(width: 8),
          _statBox('Anuladas', '${submission.annulledCount}', _amber),
          if (spec.hasDiscursiveSection) ...[
            pw.SizedBox(width: 8),
            _statBox(
              'Discursiva',
              submission.discursiveScore.toStringAsFixed(1).replaceAll('.', ','),
              _blue,
            ),
          ],
        ],
      ),

      pw.SizedBox(height: 20),

      pw.Text(
        'Conferencia questao a questao',
        style: pw.TextStyle(
          fontSize: 12,
          fontWeight: pw.FontWeight.bold,
          color: _ink,
        ),
      ),
      pw.SizedBox(height: 8),

      pw.Table(
        border: pw.TableBorder.all(color: _border, width: 0.6),
        columnWidths: const {
          0: pw.FlexColumnWidth(1.1),
          1: pw.FlexColumnWidth(1.6),
          2: pw.FlexColumnWidth(1.6),
          3: pw.FlexColumnWidth(2.0),
          4: pw.FlexColumnWidth(1.2),
        },
        children: [
          pw.TableRow(
            decoration: pw.BoxDecoration(color: _paperTint),
            children: [
              _cell('Questao', bold: true),
              _cell('Sua resposta', bold: true),
              _cell('Gabarito', bold: true),
              _cell('Situacao', bold: true),
              _cell('Valor', bold: true),
            ],
          ),
          for (final key in sortedKeys) _questionRow(key, submission),
        ],
      ),
      if (rectifiedImageJpeg != null && rectifiedImageJpeg.isNotEmpty) ...[
        pw.SizedBox(height: 18),
        pw.Text(
          'Registro do cartao escaneado',
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: _ink,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: _paperTint,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            border: pw.Border.all(color: _border),
          ),
          child: pw.Center(
            child: pw.Image(
              pw.MemoryImage(rectifiedImageJpeg),
              height: 150,
              fit: pw.BoxFit.contain,
            ),
          ),
        ),
      ],
    ];
  }

  static pw.Widget _statBox(String label, String value, PdfColor accent) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: pw.BoxDecoration(
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
          border: pw.Border.all(color: _border),
        ),
        child: pw.Column(
          children: [
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 14,
                fontWeight: pw.FontWeight.bold,
                color: accent,
              ),
            ),
            pw.Text(
              label,
              style: pw.TextStyle(fontSize: 8.5, color: _graphite),
            ),
          ],
        ),
      ),
    );
  }

  static pw.TableRow _questionRow(AnswerKeyItem key, Submission sub) {
    final read = sub.answers[key.questionNumber];
    final token = read?.displayToken ?? '-';
    final gabarito = key.isAnnulled
        ? 'ANULADA'
        : (key.correctOptions.isEmpty ? '-' : key.correctOptions.join('/'));

    String status;
    PdfColor statusColor;
    double pts;
    if (key.isAnnulled) {
      status = 'Anulada (ponto)';
      statusColor = _amber;
      pts = key.weightCorrect;
    } else if (read == null || read.state == BubbleReadState.blank) {
      status = 'Em branco';
      statusColor = _graphite;
      pts = key.weightBlank;
    } else if (read.state == BubbleReadState.multiple) {
      status = 'Dupla marcacao';
      statusColor = _red;
      pts = key.weightWrong;
    } else if (key.correctOptions.contains(read.selected.first)) {
      status = 'Acerto';
      statusColor = _green;
      pts = key.weightCorrect;
    } else {
      status = 'Erro';
      statusColor = _red;
      pts = key.weightWrong;
    }

    return pw.TableRow(
      children: [
        _cell('Q${key.questionNumber.toString().padLeft(2, '0')}'),
        _cell(token),
        _cell(gabarito),
        _cell(status, color: statusColor, bold: true),
        _cell(pts.toStringAsFixed(1).replaceAll('.', ',')),
      ],
    );
  }

  static pw.Widget _cell(
    String text, {
    bool bold = false,
    PdfColor? color,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      child: pw.Text(
        _safe(text),
        style: pw.TextStyle(
          fontSize: 9,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color ?? _ink,
        ),
      ),
    );
  }
}
