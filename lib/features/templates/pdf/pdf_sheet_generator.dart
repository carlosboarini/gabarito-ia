import 'dart:math' as math;
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../scanner/engine/qr_payload_codec.dart';
import '../domain/layout_calculator.dart';
import 'aruco_renderer.dart';

/// Gerador vetorial offline de cartões-resposta em milímetros exatos.
/// Consome exatamente o mesmo `LayoutCalculationResult` da `FolhaViva`.
class PdfSheetGenerator {
  const PdfSheetGenerator._();

  static const double _mm = PdfPageFormat.mm;

  static String _pdfSafe(String text) => text
      .replaceAll('\u2013', '-')
      .replaceAll('\u2014', '-')
      .replaceAll('\u2026', '...');

  static Future<Uint8List> generate({
    required TemplateSpec spec,
    required String examCode8,
    required String tplHash6,
    required String examTitle,
    required String schoolName,
    String? subject,
    String? className,
    DateTime? examDate,
    String paperSet = 'A',
    List<Student> preprintedStudents = const [],
  }) async {
    final layout = LayoutCalculator.calculate(spec);
    if (layout.hasOverflow) {
      throw StateError(
        'O modelo possui estouro de ${layout.overflowMm} mm. Ajuste o layout antes de gerar o PDF.',
      );
    }

    final doc = pw.Document(
      title: _pdfSafe(examTitle),
      author: 'Gabarito IA',
      creator: 'Gabarito IA - TemplateSpec v1',
    );

    final format = PdfPageFormat(
      layout.pageWidthMm * _mm,
      layout.pageHeightMm * _mm,
      marginAll: 0,
    );

    final dateLabel = examDate != null
        ? DateFormat('dd/MM/yyyy').format(examDate)
        : DateFormat('dd/MM/yyyy').format(DateTime.now());

    // Define quantos cartões serão impressos no PDF.
    final isPreprinted = spec.studentId.mode == StudentIdMode.qrPreprinted &&
        preprintedStudents.isNotEmpty;
    final cards = isPreprinted
        ? preprintedStudents
        : List<Student?>.filled(spec.page.cardsPerPage, null);

    final perPage = spec.page.cardsPerPage;
    final pageCount = (cards.length / perPage).ceil();

    for (var p = 0; p < pageCount; p++) {
      final start = p * perPage;
      doc.addPage(
        pw.Page(
          pageFormat: format,
          margin: pw.EdgeInsets.zero,
          build: (context) {
            return pw.Stack(
              children: [
                if (spec.page.cutLine && perPage > 1)
                  _buildCutLines(spec, layout),
                for (var s = 0; s < perPage; s++)
                  if (start + s < cards.length)
                    _buildCard(
                      spec: spec,
                      layout: layout,
                      slot: layout.cardSlots[s],
                      examCode8: examCode8,
                      tplHash6: tplHash6,
                      examTitle: examTitle,
                      schoolName: schoolName,
                      subject: subject,
                      className: className,
                      dateLabel: dateLabel,
                      paperSet: paperSet,
                      student: cards[start + s],
                    ),
              ],
            );
          },
        ),
      );
    }

    return doc.save();
  }

  static pw.Widget _buildCutLines(
    TemplateSpec spec,
    LayoutCalculationResult layout,
  ) {
    return pw.CustomPaint(
      size: PdfPoint(layout.pageWidthMm * _mm, layout.pageHeightMm * _mm),
      painter: (canvas, size) {
        canvas
          ..saveContext()
          ..setStrokeColor(PdfColors.grey500)
          ..setLineWidth(0.5)
          ..setLineDashPattern([4, 3]);

        if (spec.page.cardsPerPage == 2) {
          if (spec.page.orientation == PageOrientation.landscape) {
            final midX = size.x / 2;
            canvas.drawLine(midX, 0, midX, size.y);
          } else {
            final midY = size.y / 2;
            canvas.drawLine(0, midY, size.x, midY);
          }
        } else if (spec.page.cardsPerPage == 4) {
          final midX = size.x / 2;
          final midY = size.y / 2;
          canvas
            ..drawLine(midX, 0, midX, size.y)
            ..drawLine(0, midY, size.x, midY);
        }
        canvas
          ..strokePath()
          ..restoreContext();
      },
    );
  }

  static pw.Widget _buildCard({
    required TemplateSpec spec,
    required LayoutCalculationResult layout,
    required MmRect slot,
    required String examCode8,
    required String tplHash6,
    required String examTitle,
    required String schoolName,
    String? subject,
    String? className,
    required String dateLabel,
    required String paperSet,
    Student? student,
  }) {
    final qrData = QrPayloadCodec.encode(
      examId8: examCode8,
      tplHash6: tplHash6,
      paperSet: paperSet,
      studentRef: student?.studentRef ?? '',
    );

    final fSize = layout.effectiveFiducialSizeMm;
    final halfF = fSize / 2.0;

    return pw.Positioned(
      left: slot.x * _mm,
      top: slot.y * _mm,
      child: pw.SizedBox(
        width: slot.w * _mm,
        height: slot.h * _mm,
        child: pw.Stack(
          children: [
            // Borda sutil externa de orientação para recorte manual (omitida no recorte compacto).
            if (!spec.page.isCompact)
              pw.Positioned.fill(
                child: pw.Container(
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(color: PdfColors.grey200, width: 0.35),
                  ),
                ),
              ),

            // 4 marcadores ArUco (ID 0 TL, 1 TR, 2 BR, 3 BL).
            _arucoWidget(spec.fiducials.topLeftId,
                layout.tlCenterX - halfF, layout.tlCenterY - halfF, fSize),
            _arucoWidget(spec.fiducials.topRightId,
                layout.trCenterX - halfF, layout.trCenterY - halfF, fSize),
            _arucoWidget(spec.fiducials.bottomRightId,
                layout.brCenterX - halfF, layout.brCenterY - halfF, fSize),
            _arucoWidget(spec.fiducials.bottomLeftId,
                layout.blCenterX - halfF, layout.blCenterY - halfF, fSize),

            // QR Code compacto (opcional).
            if (spec.qr.enabled)
              pw.Positioned(
                left: layout.qrRectMm.x * _mm,
                top: layout.qrRectMm.y * _mm,
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(
                    errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                  ),
                  data: qrData,
                  width: layout.qrRectMm.w * _mm,
                  height: layout.qrRectMm.h * _mm,
                  drawText: false,
                ),
              ),

            if (spec.header.isSchoolTable && layout.tableRectMm != null)
              ..._buildSchoolTableWidgets(
                spec: spec,
                layout: layout,
                examTitle: examTitle,
                subject: subject,
              )
            else ...[
              // Cabeçalho modular.
              pw.Positioned(
                left: layout.headerRectMm.x * _mm,
                top: layout.headerRectMm.y * _mm,
              child: pw.SizedBox(
                width: layout.headerRectMm.w * _mm,
                height: layout.headerRectMm.h * _mm,
                child: _buildHeaderContent(
                  spec: spec,
                  examTitle: examTitle,
                  schoolName: schoolName,
                  subject: subject,
                  className: className,
                  dateLabel: dateLabel,
                  paperSet: paperSet,
                  student: student,
                ),
              ),
            ),

            // Grade de matrícula (roll_bubbles).
            if (layout.rollRectMm != null)
              _buildRollBubbles(spec, layout.rollRectMm!, layout.rollColumns),

            // Cabeçalhos de seção e opção no topo da coluna.
            for (final sh in layout.sectionHeaders)
              pw.Positioned(
                left: sh.xMm * _mm,
                top: sh.yMm * _mm,
                child: pw.SizedBox(
                  width: sh.widthMm * _mm,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      if (sh.title.isNotEmpty)
                        pw.Container(
                          width: sh.widthMm * _mm,
                          padding: const pw.EdgeInsets.only(bottom: 1.5),
                          decoration: const pw.BoxDecoration(
                            border: pw.Border(
                              bottom: pw.BorderSide(
                                color: PdfColors.blueGrey300,
                                width: 0.4,
                              ),
                            ),
                          ),
                          child: pw.Text(
                            _pdfSafe(sh.title),
                            maxLines: 1,
                            style: pw.TextStyle(
                              fontSize: spec.page.cardsPerPage == 4 ? 5.8 : 7.0,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blueGrey900,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),

            // Letras no topo quando labelPlacement == columnHeader.
            for (final sh in layout.sectionHeaders)
              if (sh.showOptionHeaders)
                for (var i = 0; i < sh.options.length; i++)
                  pw.Positioned(
                    left: (sh.optionCentersXMm[i] - 2.0) * _mm,
                    top: (sh.yMm + (spec.page.cardsPerPage == 4 ? 4.8 : 5.8)) *
                        _mm,
                    child: pw.SizedBox(
                      width: 4.0 * _mm,
                      child: pw.Center(
                        child: pw.Text(
                          sh.options[i],
                          style: pw.TextStyle(
                            fontSize: spec.page.cardsPerPage == 4 ? 5.0 : 6.0,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blueGrey700,
                          ),
                        ),
                      ),
                    ),
                  ),

            // Linhas de questões objetivas e bolhas.
            for (final row in layout.questionRows) ...[
              pw.Positioned(
                left: row.labelXMm * _mm,
                top: (row.labelYMm - spec.bubbleStyle.diameterMm / 2) * _mm,
                child: pw.SizedBox(
                  width: (spec.page.cardsPerPage == 4 ? 4.8 : 6.0) * _mm,
                  height: spec.bubbleStyle.diameterMm * _mm,
                  child: pw.Align(
                    alignment: pw.Alignment.centerRight,
                    child: pw.Text(
                      row.questionNumber.toString().padLeft(2, '0'),
                      style: pw.TextStyle(
                        fontSize: spec.page.cardsPerPage == 4 ? 5.2 : 6.4,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blueGrey900,
                      ),
                    ),
                  ),
                ),
              ),
              for (final b in row.bubbles)
                _bubbleWidget(
                  spec: spec,
                  bubble: b,
                  showLabelInside: spec.bubbleStyle.labelPlacement ==
                      BubbleLabelPlacement.inside,
                ),
            ],

              // Blocos de nota discursiva (uso do professor).
              for (final disc in layout.discursiveBlocks)
                _buildDiscursiveBlock(spec, disc),
            ],
          ],
        ),
      ),
    );
  }

  static List<pw.Widget> _buildSchoolTableWidgets({
    required TemplateSpec spec,
    required LayoutCalculationResult layout,
    required String examTitle,
    String? subject,
  }) {
    final tbl = layout.tableRectMm!;
    final bannerTitle = (subject != null && subject.trim().isNotEmpty)
        ? subject.trim()
        : ((spec.header.subjectLabel?.trim().isNotEmpty ?? false)
            ? spec.header.subjectLabel!.trim()
            : (examTitle.trim().isNotEmpty
                ? examTitle.trim()
                : 'NOME DA DISCIPLINA'));

    final bannerBg = PdfColor.fromInt(0xFFE7EEF6);
    final zebraBg = PdfColor.fromInt(0xFFF4F7FB);
    final borderColor = PdfColor.fromInt(0xFF9AA7B8);
    final dividerColor = PdfColor.fromInt(0xFFC0CAD6);
    final pillBlue = PdfColor.fromInt(0xFF2255C8);
    final inkColor = PdfColor.fromInt(0xFF1E293B);

    final bannerH = layout.tableBannerHeightMm;
    final subH = layout.tableSubHeaderHeightMm;
    final labelW = layout.tableLabelColWidthMm;
    final rowPitch = layout.tableRowPitchMm;
    final rowsCount = layout.tableRowsPerColumn;
    final rowsStartY = layout.contentTopMm + subH;
    final showBannerInline = !spec.qr.enabled;
    final pillW = 7.4;
    final pillH = math.min(4.2, rowPitch - 1.2);

    return [
      // Fundo, faixas zebra, divisórias e selos azuis da tabela.
      pw.Positioned(
        left: tbl.x * _mm,
        top: tbl.y * _mm,
        child: pw.CustomPaint(
          size: PdfPoint(tbl.w * _mm, tbl.h * _mm),
          painter: (canvas, size) {
            final topY = size.y;
            final bannerHpt = bannerH * _mm;
            final rowsStartYpt = (tbl.h - (rowsStartY - tbl.y)) * _mm;
            final rowPitchPt = rowPitch * _mm;

            // Fundo branco base.
            canvas
              ..setFillColor(PdfColors.white)
              ..drawRect(0, 0, size.x, size.y)
              ..fillPath();

            // Faixa do banner superior (altura do cabeçalho quando sem QR).
            final bannerDrawW =
                showBannerInline ? size.x : layout.headerRectMm.w * _mm;
            final bannerDrawX =
                showBannerInline ? 0.0 : (layout.headerRectMm.x - tbl.x) * _mm;
            canvas
              ..setFillColor(bannerBg)
              ..drawRect(bannerDrawX, topY - bannerHpt, bannerDrawW, bannerHpt)
              ..fillPath();

            // Faixas alternadas (zebra).
            for (var r = 0; r < rowsCount; r++) {
              if (r.isOdd) {
                final ryBot = rowsStartYpt - (r + 1) * rowPitchPt;
                canvas
                  ..setFillColor(zebraBg)
                  ..drawRect(0, ryBot, size.x, rowPitchPt)
                  ..fillPath();
              }
            }

            // Linhas horizontais.
            canvas
              ..setStrokeColor(dividerColor)
              ..setLineWidth(0.5);
            canvas.drawLine(0, topY - bannerHpt, size.x, topY - bannerHpt);
            canvas.drawLine(0, rowsStartYpt, size.x, rowsStartYpt);
            for (var r = 1; r < rowsCount; r++) {
              final ly = rowsStartYpt - r * rowPitchPt;
              canvas.drawLine(0, ly, size.x, ly);
            }
            canvas.strokePath();

            // Linhas verticais das colunas e divisória após QUESTÃO.
            canvas
              ..setStrokeColor(dividerColor)
              ..setLineWidth(0.6);
            for (var i = 0; i < layout.sectionHeaders.length; i++) {
              final sh = layout.sectionHeaders[i];
              if (i > 0) {
                final vx = (sh.xMm - tbl.x) * _mm;
                canvas.drawLine(vx, topY - bannerHpt, vx, 0);
              }
              final lx = (sh.xMm - tbl.x + labelW) * _mm;
              canvas.drawLine(lx, topY - bannerHpt, lx, 0);
            }
            canvas.strokePath();

            // Selos azuis arredondados das questões.
            canvas.setFillColor(pillBlue);
            for (final row in layout.questionRows) {
              final pcx = (row.labelXMm - tbl.x + labelW / 2.0) * _mm;
              final pcy = (tbl.h - (row.labelYMm - tbl.y)) * _mm;
              canvas.drawRRect(
                pcx - (pillW / 2) * _mm,
                pcy - (pillH / 2) * _mm,
                pillW * _mm,
                pillH * _mm,
                1.0 * _mm,
                1.0 * _mm,
              );
            }
            canvas.fillPath();

            // Moldura externa da tabela.
            canvas
              ..setStrokeColor(borderColor)
              ..setLineWidth(0.75)
              ..drawRRect(0, 0, size.x, size.y, 1.4 * _mm, 1.4 * _mm)
              ..strokePath();
          },
        ),
      ),

      // Título da disciplina no banner superior.
      pw.Positioned(
        left: layout.headerRectMm.x * _mm,
        top: layout.headerRectMm.y * _mm,
        child: pw.SizedBox(
          width: layout.headerRectMm.w * _mm,
          height: bannerH * _mm,
          child: pw.Center(
            child: pw.Text(
              _pdfSafe(bannerTitle),
              maxLines: 1,
              style: pw.TextStyle(
                fontSize: spec.qr.enabled ? 8.5 : 8.2,
                fontStyle: pw.FontStyle.italic,
                fontWeight: pw.FontWeight.bold,
                color: inkColor,
              ),
            ),
          ),
        ),
      ),

      // Cabeçalhos QUESTÃO | A B C D E por coluna.
      for (final sh in layout.sectionHeaders) ...[
        pw.Positioned(
          left: sh.xMm * _mm,
          top: sh.yMm * _mm,
          child: pw.SizedBox(
            width: labelW * _mm,
            height: subH * _mm,
            child: pw.Center(
              child: pw.Text(
                _pdfSafe('QUESTÃO'),
                style: pw.TextStyle(
                  fontSize: 5.4,
                  fontWeight: pw.FontWeight.bold,
                  color: inkColor,
                ),
              ),
            ),
          ),
        ),
        for (var i = 0; i < sh.options.length; i++)
          pw.Positioned(
            left: (sh.optionCentersXMm[i] - 2.0) * _mm,
            top: sh.yMm * _mm,
            child: pw.SizedBox(
              width: 4.0 * _mm,
              height: subH * _mm,
              child: pw.Center(
                child: pw.Text(
                  sh.options[i],
                  style: pw.TextStyle(
                    fontSize: 5.8,
                    fontWeight: pw.FontWeight.bold,
                    color: inkColor,
                  ),
                ),
              ),
            ),
          ),
      ],

      // Números brancos sobre os selos azuis + bolhas com letra interna.
      for (final row in layout.questionRows) ...[
        pw.Positioned(
          left: row.labelXMm * _mm,
          top: (row.labelYMm - pillH / 2.0) * _mm,
          child: pw.SizedBox(
            width: labelW * _mm,
            height: pillH * _mm,
            child: pw.Center(
              child: pw.Text(
                row.questionNumber.toString().padLeft(2, '0'),
                style: pw.TextStyle(
                  fontSize: 6.2,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
            ),
          ),
        ),
        for (final b in row.bubbles)
          _bubbleWidget(spec: spec, bubble: b, showLabelInside: true),
      ],
    ];
  }

  static pw.Widget _buildHeaderContent({
    required TemplateSpec spec,
    required String examTitle,
    required String schoolName,
    String? subject,
    String? className,
    required String dateLabel,
    required String paperSet,
    Student? student,
  }) {
    final compact = spec.header.compact || spec.page.cardsPerPage == 4;
    final titleSize = compact ? 7.5 : 10.0;
    final metaSize = compact ? 5.4 : 6.8;

    return pw.Container(
      padding: pw.EdgeInsets.all(compact ? 1.0 * _mm : 1.5 * _mm),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.blueGrey300, width: 0.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (spec.header.showSchoolName)
                pw.Text(
                  _pdfSafe(schoolName),
                  maxLines: 1,
                  style: pw.TextStyle(
                    fontSize: metaSize,
                    color: PdfColors.blueGrey700,
                  ),
                ),
              if (spec.header.showTitle)
                pw.Text(
                  _pdfSafe(examTitle),
                  maxLines: 1,
                  style: pw.TextStyle(
                    fontSize: titleSize,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.black,
                  ),
                ),
              pw.Row(
                children: [
                  if (spec.header.showSubject && subject != null)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(right: 6),
                      child: pw.Text(
                        _pdfSafe(subject),
                        style: pw.TextStyle(
                          fontSize: metaSize,
                          color: PdfColors.blueGrey800,
                        ),
                      ),
                    ),
                  if (spec.header.showDate)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(right: 6),
                      child: pw.Text(
                        dateLabel,
                        style: pw.TextStyle(
                          fontSize: metaSize,
                          color: PdfColors.blueGrey800,
                        ),
                      ),
                    ),
                  if (spec.paperSets.length > 1)
                    pw.Text(
                      'Caderno $paperSet',
                      style: pw.TextStyle(
                        fontSize: metaSize,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (student != null)
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
              color: PdfColors.grey100,
              child: pw.Text(
                '${student.rollLabel}  ${student.name}'
                '${spec.studentId.showClassOnPreprinted && className != null ? '  ($className)' : ''}',
                maxLines: 1,
                style: pw.TextStyle(
                  fontSize: compact ? 5.8 : 7.2,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            )
          else if (spec.header.fields.isNotEmpty)
            pw.Text(
              'Nome: ___________________________  ${className != null ? 'Turma: $className' : 'Turma: _______'}',
              maxLines: 1,
              style: pw.TextStyle(
                fontSize: metaSize,
                color: PdfColors.blueGrey800,
              ),
            ),
          if (spec.header.showInstructions)
            pw.Text(
              _pdfSafe(spec.header.instructionsText),
              maxLines: 2,
              style: pw.TextStyle(
                fontSize: compact ? 4.4 : 5.4,
                color: PdfColors.grey700,
              ),
            ),
        ],
      ),
    );
  }

  static pw.Widget _buildRollBubbles(
    TemplateSpec spec,
    MmRect rect,
    List<PlacedRollColumn> cols,
  ) {
    final compact = spec.page.cardsPerPage == 4;
    return pw.Stack(
      children: [
        pw.Positioned(
          left: rect.x * _mm,
          top: rect.y * _mm,
          child: pw.Container(
            width: rect.w * _mm,
            height: rect.h * _mm,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blueGrey300, width: 0.45),
            ),
            padding: const pw.EdgeInsets.all(2),
            child: pw.Align(
              alignment: pw.Alignment.topCenter,
              child: pw.Text(
                _pdfSafe(spec.studentId.label),
                maxLines: 1,
                style: pw.TextStyle(
                  fontSize: compact ? 5.2 : 6.4,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
        for (final col in cols)
          for (final b in col.bubbles)
            _bubbleWidget(
              spec: spec,
              bubble: b,
              showLabelInside: true,
            ),
      ],
    );
  }

  static pw.Widget _buildDiscursiveBlock(
    TemplateSpec spec,
    PlacedDiscursiveBlock disc,
  ) {
    return pw.Stack(
      children: [
        pw.Positioned(
          left: disc.xMm * _mm,
          top: disc.yMm * _mm,
          child: pw.Container(
            width: disc.widthMm * _mm,
            height: (spec.bubbleStyle.diameterMm +
                        spec.bubbleStyle.minVerticalGapMm) *
                    2 +
                8.5 * _mm,
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blueGrey400, width: 0.5),
            ),
            padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: pw.Text(
              _pdfSafe(disc.label),
              style: pw.TextStyle(
                fontSize: 6.2,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blueGrey900,
              ),
            ),
          ),
        ),
        for (final b in disc.integerBubbles)
          _bubbleWidget(spec: spec, bubble: b, showLabelInside: true),
        for (final b in disc.decimalBubbles)
          _bubbleWidget(spec: spec, bubble: b, showLabelInside: true),
      ],
    );
  }

  static pw.Widget _bubbleWidget({
    required TemplateSpec spec,
    required PlacedBubble bubble,
    required bool showLabelInside,
  }) {
    final isOval = spec.bubbleStyle.shape == BubbleShape.oval;
    final h = bubble.radiusMm * 2;
    final w = isOval ? h * 1.2 : h;
    return pw.Positioned(
      left: (bubble.cxMm - w / 2) * _mm,
      top: (bubble.cyMm - h / 2) * _mm,
      child: pw.Container(
        width: w * _mm,
        height: h * _mm,
        decoration: pw.BoxDecoration(
          borderRadius: pw.BorderRadius.all(pw.Radius.circular((h / 2) * _mm)),
          border: pw.Border.all(
            color: PdfColors.black,
            width: spec.bubbleStyle.strokeWidthMm * _mm,
          ),
        ),
        child: showLabelInside
            ? pw.Center(
                child: pw.Text(
                  bubble.value,
                  style: pw.TextStyle(
                    fontSize: h * 1.45,
                    color: PdfColors.grey600,
                  ),
                ),
              )
            : null,
      ),
    );
  }

  static pw.Widget _arucoWidget(
    int id,
    double leftMm,
    double topMm,
    double sizeMm,
  ) {
    final matrix = ArucoRenderer.matrixFor(id);
    return pw.Positioned(
      left: leftMm * _mm,
      top: topMm * _mm,
      child: pw.CustomPaint(
        size: PdfPoint(sizeMm * _mm, sizeMm * _mm),
        painter: (canvas, size) {
          final cell = size.x / 6.0;
          canvas
            ..setFillColor(PdfColors.white)
            ..drawRect(0, 0, size.x, size.y)
            ..fillPath()
            ..setFillColor(PdfColors.black);

          for (var r = 0; r < 6; r++) {
            for (var c = 0; c < 6; c++) {
              if (matrix[r][c] == 1) {
                // Em PDF Y cresce para cima, então invertemos a linha.
                canvas.drawRect(
                  c * cell,
                  size.y - (r + 1) * cell,
                  cell + 0.05,
                  cell + 0.05,
                );
              }
            }
          }
          canvas.fillPath();
        },
      ),
    );
  }
}
