import 'dart:convert';

/// Contrato declarativo TemplateSpec v1 alinhado a
/// `schemas/template_spec.v1.schema.json`.
class TemplateSpec {
  const TemplateSpec({
    this.schemaVersion = '1.0',
    required this.templateId,
    required this.templateVersion,
    required this.name,
    this.description,
    this.locale = 'pt-BR',
    this.isPreset = false,
    this.paperSets = const ['A'],
    required this.page,
    required this.fiducials,
    required this.qr,
    required this.header,
    required this.studentId,
    required this.bubbleStyle,
    required this.sections,
    required this.gradingDefaults,
    this.computedLayout,
  });

  final String schemaVersion;
  final String templateId;
  final int templateVersion;
  final String name;
  final String? description;
  final String locale;
  final bool isPreset;
  final List<String> paperSets;
  final PageSpec page;
  final FiducialsSpec fiducials;
  final QrSpec qr;
  final HeaderSpec header;
  final StudentIdSpec studentId;
  final BubbleStyleSpec bubbleStyle;
  final List<SectionSpec> sections;
  final GradingDefaults gradingDefaults;
  final ComputedLayout? computedLayout;

  /// Quantidade total de questões objetivas (`mcq` + `true_false`).
  int get totalQuestionCount => sections.fold<int>(
        0,
        (sum, s) => s.isObjective ? sum + (s.questionCount ?? 0) : sum,
      );

  /// Se possui bloco de nota discursiva.
  bool get hasDiscursiveSection =>
      sections.any((s) => s.type == SectionType.discursiveScore);

  /// Nota máxima calculada pelas seções ou pelo override.
  double get effectiveMaxScore {
    if (gradingDefaults.maxScoreOverride != null) {
      return gradingDefaults.maxScoreOverride!;
    }
    var total = 0.0;
    for (final s in sections) {
      if (s.isObjective) {
        total += (s.questionCount ?? 0) * (s.weightCorrect ?? 0);
      } else if (s.discursiveConfig != null) {
        total += s.discursiveConfig!.integerMax.toDouble();
      }
    }
    return total;
  }

  /// Texto compacto de economia de papel.
  String get cardsPerPageLabel => page.isCompact
      ? (header.isSchoolTable ? 'Tabela escolar' : 'Recorte p/ prova')
      : switch (page.cardsPerPage) {
          1 => '1 por A4',
          2 => '2 por A4',
          _ => '4 por A4',
        };

  /// Economia percentual de papel.
  int get paperSavingsPercent => page.isCompact
      ? 0
      : switch (page.cardsPerPage) {
          2 => 50,
          4 => 75,
          _ => 0,
        };

  TemplateSpec copyWith({
    String? templateId,
    int? templateVersion,
    String? name,
    String? description,
    String? locale,
    bool? isPreset,
    List<String>? paperSets,
    PageSpec? page,
    FiducialsSpec? fiducials,
    QrSpec? qr,
    HeaderSpec? header,
    StudentIdSpec? studentId,
    BubbleStyleSpec? bubbleStyle,
    List<SectionSpec>? sections,
    GradingDefaults? gradingDefaults,
    ComputedLayout? computedLayout,
    bool clearComputedLayout = false,
  }) {
    return TemplateSpec(
      schemaVersion: schemaVersion,
      templateId: templateId ?? this.templateId,
      templateVersion: templateVersion ?? this.templateVersion,
      name: name ?? this.name,
      description: description ?? this.description,
      locale: locale ?? this.locale,
      isPreset: isPreset ?? this.isPreset,
      paperSets: paperSets ?? this.paperSets,
      page: page ?? this.page,
      fiducials: fiducials ?? this.fiducials,
      qr: qr ?? this.qr,
      header: header ?? this.header,
      studentId: studentId ?? this.studentId,
      bubbleStyle: bubbleStyle ?? this.bubbleStyle,
      sections: sections ?? this.sections,
      gradingDefaults: gradingDefaults ?? this.gradingDefaults,
      computedLayout: clearComputedLayout
          ? null
          : (computedLayout ?? this.computedLayout),
    );
  }

  factory TemplateSpec.fromJson(Map<String, dynamic> json) {
    return TemplateSpec(
      schemaVersion: json['schemaVersion'] as String? ?? '1.0',
      templateId: json['templateId'] as String,
      templateVersion: (json['templateVersion'] as num).toInt(),
      name: json['name'] as String,
      description: json['description'] as String?,
      locale: json['locale'] as String? ?? 'pt-BR',
      isPreset: json['isPreset'] as bool? ?? false,
      paperSets: (json['paperSets'] as List<dynamic>? ?? const ['A'])
          .map((e) => e as String)
          .toList(),
      page: PageSpec.fromJson(json['page'] as Map<String, dynamic>),
      fiducials:
          FiducialsSpec.fromJson(json['fiducials'] as Map<String, dynamic>),
      qr: QrSpec.fromJson(json['qr'] as Map<String, dynamic>),
      header: HeaderSpec.fromJson(json['header'] as Map<String, dynamic>),
      studentId:
          StudentIdSpec.fromJson(json['studentId'] as Map<String, dynamic>),
      bubbleStyle:
          BubbleStyleSpec.fromJson(json['bubbleStyle'] as Map<String, dynamic>),
      sections: (json['sections'] as List<dynamic>)
          .map((e) => SectionSpec.fromJson(e as Map<String, dynamic>))
          .toList(),
      gradingDefaults: GradingDefaults.fromJson(
          json['gradingDefaults'] as Map<String, dynamic>),
      computedLayout: json['computedLayout'] != null
          ? ComputedLayout.fromJson(
              json['computedLayout'] as Map<String, dynamic>)
          : null,
    );
  }

  factory TemplateSpec.fromJsonString(String raw) =>
      TemplateSpec.fromJson(jsonDecode(raw) as Map<String, dynamic>);

  Map<String, dynamic> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'templateId': templateId,
      'templateVersion': templateVersion,
      'name': name,
      if (description != null) 'description': description,
      'locale': locale,
      'isPreset': isPreset,
      'paperSets': paperSets,
      'page': page.toJson(),
      'fiducials': fiducials.toJson(),
      'qr': qr.toJson(),
      'header': header.toJson(),
      'studentId': studentId.toJson(),
      'bubbleStyle': bubbleStyle.toJson(),
      'sections': sections.map((s) => s.toJson()).toList(),
      'gradingDefaults': gradingDefaults.toJson(),
      if (computedLayout != null) 'computedLayout': computedLayout!.toJson(),
    };
  }

  String toJsonString() => jsonEncode(toJson());
}

enum PageOrientation { portrait, landscape }

class PageSpec {
  const PageSpec({
    this.format = 'A4',
    this.widthMm = 210.0,
    this.heightMm = 297.0,
    required this.orientation,
    required this.cardsPerPage,
    required this.outerMarginMm,
    this.cutGapMm = 6.0,
    required this.cutLine,
    this.tightFiducials = true,
  });

  final String format;
  final double widthMm;
  final double heightMm;
  final PageOrientation orientation;
  final int cardsPerPage;
  final double outerMarginMm;
  final double cutGapMm;
  final bool cutLine;
  final bool tightFiducials;

  bool get isCompact => format.toUpperCase() == 'COMPACT';

  double get effectiveWidthMm =>
      orientation == PageOrientation.portrait ? widthMm : heightMm;
  double get effectiveHeightMm =>
      orientation == PageOrientation.portrait ? heightMm : widthMm;

  PageSpec copyWith({
    String? format,
    double? widthMm,
    double? heightMm,
    PageOrientation? orientation,
    int? cardsPerPage,
    double? outerMarginMm,
    double? cutGapMm,
    bool? cutLine,
    bool? tightFiducials,
  }) {
    return PageSpec(
      format: format ?? this.format,
      widthMm: widthMm ?? this.widthMm,
      heightMm: heightMm ?? this.heightMm,
      orientation: orientation ?? this.orientation,
      cardsPerPage: cardsPerPage ?? this.cardsPerPage,
      outerMarginMm: outerMarginMm ?? this.outerMarginMm,
      cutGapMm: cutGapMm ?? this.cutGapMm,
      cutLine: cutLine ?? this.cutLine,
      tightFiducials: tightFiducials ?? this.tightFiducials,
    );
  }

  factory PageSpec.fromJson(Map<String, dynamic> json) => PageSpec(
        format: json['format'] as String? ?? 'A4',
        widthMm: (json['widthMm'] as num?)?.toDouble() ?? 210.0,
        heightMm: (json['heightMm'] as num?)?.toDouble() ?? 297.0,
        orientation: json['orientation'] == 'landscape'
            ? PageOrientation.landscape
            : PageOrientation.portrait,
        cardsPerPage: (json['cardsPerPage'] as num).toInt(),
        outerMarginMm: (json['outerMarginMm'] as num).toDouble(),
        cutGapMm: (json['cutGapMm'] as num?)?.toDouble() ?? 6.0,
        cutLine: json['cutLine'] as bool,
        tightFiducials: json['tightFiducials'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'format': format,
        'widthMm': widthMm,
        'heightMm': heightMm,
        'orientation': orientation.name,
        'cardsPerPage': cardsPerPage,
        'outerMarginMm': outerMarginMm,
        'cutGapMm': cutGapMm,
        'cutLine': cutLine,
        'tightFiducials': tightFiducials,
      };
}

class FiducialsSpec {
  const FiducialsSpec({
    this.dictionary = 'DICT_4X4_50',
    this.topLeftId = 0,
    this.topRightId = 1,
    this.bottomRightId = 2,
    this.bottomLeftId = 3,
    required this.sizeMm,
    required this.quietZoneMm,
  });

  final String dictionary;
  final int topLeftId;
  final int topRightId;
  final int bottomRightId;
  final int bottomLeftId;
  final double sizeMm;
  final double quietZoneMm;

  FiducialsSpec copyWith({double? sizeMm, double? quietZoneMm}) =>
      FiducialsSpec(
        dictionary: dictionary,
        topLeftId: topLeftId,
        topRightId: topRightId,
        bottomRightId: bottomRightId,
        bottomLeftId: bottomLeftId,
        sizeMm: sizeMm ?? this.sizeMm,
        quietZoneMm: quietZoneMm ?? this.quietZoneMm,
      );

  factory FiducialsSpec.fromJson(Map<String, dynamic> json) {
    final ids = json['markerIds'] as Map<String, dynamic>;
    return FiducialsSpec(
      dictionary: json['dictionary'] as String? ?? 'DICT_4X4_50',
      topLeftId: (ids['topLeft'] as num).toInt(),
      topRightId: (ids['topRight'] as num).toInt(),
      bottomRightId: (ids['bottomRight'] as num).toInt(),
      bottomLeftId: (ids['bottomLeft'] as num).toInt(),
      sizeMm: (json['sizeMm'] as num).toDouble(),
      quietZoneMm: (json['quietZoneMm'] as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'dictionary': dictionary,
        'markerIds': {
          'topLeft': topLeftId,
          'topRight': topRightId,
          'bottomRight': bottomRightId,
          'bottomLeft': bottomLeftId,
        },
        'sizeMm': sizeMm,
        'quietZoneMm': quietZoneMm,
      };
}

class QrSpec {
  const QrSpec({
    this.enabled = true,
    this.errorCorrection = 'M',
    this.payloadFormat = 'v1|<examId8>|<tplHash6>|<paperSet>|<studentRef>',
    required this.sizeMm,
    this.position = 'topRight',
    this.quietZoneMm = 2.0,
  });

  final bool enabled;
  final String errorCorrection;
  final String payloadFormat;
  final double sizeMm;
  final String position;
  final double quietZoneMm;

  QrSpec copyWith({
    bool? enabled,
    double? sizeMm,
    String? position,
    double? quietZoneMm,
  }) =>
      QrSpec(
        enabled: enabled ?? this.enabled,
        errorCorrection: errorCorrection,
        payloadFormat: payloadFormat,
        sizeMm: sizeMm ?? this.sizeMm,
        position: position ?? this.position,
        quietZoneMm: quietZoneMm ?? this.quietZoneMm,
      );

  factory QrSpec.fromJson(Map<String, dynamic> json) => QrSpec(
        enabled: json['enabled'] as bool? ?? true,
        errorCorrection: json['errorCorrection'] as String? ?? 'M',
        payloadFormat: json['payloadFormat'] as String? ??
            'v1|<examId8>|<tplHash6>|<paperSet>|<studentRef>',
        sizeMm: (json['sizeMm'] as num).toDouble(),
        position: json['position'] as String? ?? 'topRight',
        quietZoneMm: (json['quietZoneMm'] as num?)?.toDouble() ?? 2.0,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'errorCorrection': errorCorrection,
        'payloadFormat': payloadFormat,
        'sizeMm': sizeMm,
        'position': position,
        'quietZoneMm': quietZoneMm,
      };
}

class HeaderSpec {
  const HeaderSpec({
    this.style = 'classic',
    this.subjectLabel,
    required this.showLogo,
    required this.showSchoolName,
    required this.showTitle,
    required this.showSubject,
    required this.showDate,
    required this.showMaxScore,
    required this.showInstructions,
    this.instructionsText =
        'Preencha completamente as bolhas com caneta azul ou preta. Não rasure.',
    this.compact = false,
    required this.fields,
  });

  final String style;
  final String? subjectLabel;
  final bool showLogo;
  final bool showSchoolName;
  final bool showTitle;
  final bool showSubject;
  final bool showDate;
  final bool showMaxScore;
  final bool showInstructions;
  final String instructionsText;
  final bool compact;
  final List<String> fields;

  bool get isSchoolTable => style == 'school_table';

  HeaderSpec copyWith({
    String? style,
    String? subjectLabel,
    bool? showLogo,
    bool? showSchoolName,
    bool? showTitle,
    bool? showSubject,
    bool? showDate,
    bool? showMaxScore,
    bool? showInstructions,
    String? instructionsText,
    bool? compact,
    List<String>? fields,
  }) =>
      HeaderSpec(
        style: style ?? this.style,
        subjectLabel: subjectLabel ?? this.subjectLabel,
        showLogo: showLogo ?? this.showLogo,
        showSchoolName: showSchoolName ?? this.showSchoolName,
        showTitle: showTitle ?? this.showTitle,
        showSubject: showSubject ?? this.showSubject,
        showDate: showDate ?? this.showDate,
        showMaxScore: showMaxScore ?? this.showMaxScore,
        showInstructions: showInstructions ?? this.showInstructions,
        instructionsText: instructionsText ?? this.instructionsText,
        compact: compact ?? this.compact,
        fields: fields ?? this.fields,
      );

  factory HeaderSpec.fromJson(Map<String, dynamic> json) => HeaderSpec(
        style: json['style'] as String? ?? 'classic',
        subjectLabel: json['subjectLabel'] as String?,
        showLogo: json['showLogo'] as bool,
        showSchoolName: json['showSchoolName'] as bool,
        showTitle: json['showTitle'] as bool,
        showSubject: json['showSubject'] as bool,
        showDate: json['showDate'] as bool,
        showMaxScore: json['showMaxScore'] as bool,
        showInstructions: json['showInstructions'] as bool,
        instructionsText: json['instructionsText'] as String? ??
            'Preencha completamente as bolhas com caneta azul ou preta. Não rasure.',
        compact: json['compact'] as bool? ?? false,
        fields: (json['fields'] as List<dynamic>? ?? const [])
            .map((e) => e as String)
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'style': style,
        if (subjectLabel != null) 'subjectLabel': subjectLabel,
        'showLogo': showLogo,
        'showSchoolName': showSchoolName,
        'showTitle': showTitle,
        'showSubject': showSubject,
        'showDate': showDate,
        'showMaxScore': showMaxScore,
        'showInstructions': showInstructions,
        'instructionsText': instructionsText,
        'compact': compact,
        'fields': fields,
      };
}

enum StudentIdMode {
  qrPreprinted('qr_preprinted', 'Pré-identificado (QR + nome)'),
  rollBubbles('roll_bubbles', 'Bolhas de nº de chamada'),
  manualOnScan('manual_on_scan', 'Selecionar aluno ao ler');

  const StudentIdMode(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static StudentIdMode fromWire(String value) =>
      StudentIdMode.values.firstWhere(
        (m) => m.wireValue == value,
        orElse: () => StudentIdMode.rollBubbles,
      );
}

class StudentIdSpec {
  const StudentIdSpec({
    required this.mode,
    this.rollDigits,
    this.label = 'Nº de Chamada',
    this.showNameOnPreprinted = true,
    this.showClassOnPreprinted = true,
    this.allowPaperSetBubble = false,
  });

  final StudentIdMode mode;
  final int? rollDigits;
  final String label;
  final bool showNameOnPreprinted;
  final bool showClassOnPreprinted;
  final bool allowPaperSetBubble;

  StudentIdSpec copyWith({
    StudentIdMode? mode,
    int? rollDigits,
    String? label,
    bool? showNameOnPreprinted,
    bool? showClassOnPreprinted,
    bool? allowPaperSetBubble,
  }) =>
      StudentIdSpec(
        mode: mode ?? this.mode,
        rollDigits: rollDigits ?? this.rollDigits,
        label: label ?? this.label,
        showNameOnPreprinted: showNameOnPreprinted ?? this.showNameOnPreprinted,
        showClassOnPreprinted:
            showClassOnPreprinted ?? this.showClassOnPreprinted,
        allowPaperSetBubble: allowPaperSetBubble ?? this.allowPaperSetBubble,
      );

  factory StudentIdSpec.fromJson(Map<String, dynamic> json) => StudentIdSpec(
        mode: StudentIdMode.fromWire(json['mode'] as String),
        rollDigits: (json['rollDigits'] as num?)?.toInt(),
        label: json['label'] as String? ?? 'Nº de Chamada',
        showNameOnPreprinted: json['showNameOnPreprinted'] as bool? ?? true,
        showClassOnPreprinted: json['showClassOnPreprinted'] as bool? ?? true,
        allowPaperSetBubble: json['allowPaperSetBubble'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode.wireValue,
        if (mode == StudentIdMode.rollBubbles) 'rollDigits': rollDigits ?? 2,
        'label': label,
        'showNameOnPreprinted': showNameOnPreprinted,
        'showClassOnPreprinted': showClassOnPreprinted,
        'allowPaperSetBubble': allowPaperSetBubble,
      };
}

enum BubbleSizePreset {
  small('P', 3.4, 0.22, 1.2, 1.0),
  medium('M', 4.2, 0.25, 1.4, 1.2),
  large('G', 5.0, 0.28, 1.6, 1.4);

  const BubbleSizePreset(
    this.code,
    this.diameterMm,
    this.strokeWidthMm,
    this.minHorizontalGapMm,
    this.minVerticalGapMm,
  );

  final String code;
  final double diameterMm;
  final double strokeWidthMm;
  final double minHorizontalGapMm;
  final double minVerticalGapMm;

  static BubbleSizePreset fromCode(String code) =>
      BubbleSizePreset.values.firstWhere(
        (p) => p.code == code,
        orElse: () => BubbleSizePreset.medium,
      );
}

enum BubbleShape { circle, oval }

enum BubbleLabelPlacement {
  inside('inside'),
  columnHeader('column_header');

  const BubbleLabelPlacement(this.wireValue);
  final String wireValue;

  static BubbleLabelPlacement fromWire(String value) =>
      value == 'column_header'
          ? BubbleLabelPlacement.columnHeader
          : BubbleLabelPlacement.inside;
}

class BubbleStyleSpec {
  const BubbleStyleSpec({
    required this.sizePreset,
    required this.diameterMm,
    required this.shape,
    required this.labelPlacement,
    this.strokeWidthMm = 0.25,
    this.minHorizontalGapMm = 1.4,
    this.minVerticalGapMm = 1.2,
    this.sampleInnerRatio = 0.72,
  });

  final BubbleSizePreset sizePreset;
  final double diameterMm;
  final BubbleShape shape;
  final BubbleLabelPlacement labelPlacement;
  final double strokeWidthMm;
  final double minHorizontalGapMm;
  final double minVerticalGapMm;
  final double sampleInnerRatio;

  BubbleStyleSpec copyWith({
    BubbleSizePreset? sizePreset,
    BubbleShape? shape,
    BubbleLabelPlacement? labelPlacement,
  }) {
    final preset = sizePreset ?? this.sizePreset;
    return BubbleStyleSpec(
      sizePreset: preset,
      diameterMm: preset.diameterMm,
      shape: shape ?? this.shape,
      labelPlacement: labelPlacement ?? this.labelPlacement,
      strokeWidthMm: preset.strokeWidthMm,
      minHorizontalGapMm: preset.minHorizontalGapMm,
      minVerticalGapMm: preset.minVerticalGapMm,
      sampleInnerRatio: sampleInnerRatio,
    );
  }

  factory BubbleStyleSpec.fromJson(Map<String, dynamic> json) =>
      BubbleStyleSpec(
        sizePreset: BubbleSizePreset.fromCode(json['sizePreset'] as String),
        diameterMm: (json['diameterMm'] as num).toDouble(),
        shape: json['shape'] == 'oval' ? BubbleShape.oval : BubbleShape.circle,
        labelPlacement:
            BubbleLabelPlacement.fromWire(json['labelPlacement'] as String),
        strokeWidthMm: (json['strokeWidthMm'] as num?)?.toDouble() ?? 0.25,
        minHorizontalGapMm:
            (json['minHorizontalGapMm'] as num?)?.toDouble() ?? 1.4,
        minVerticalGapMm:
            (json['minVerticalGapMm'] as num?)?.toDouble() ?? 1.2,
        sampleInnerRatio:
            (json['sampleInnerRatio'] as num?)?.toDouble() ?? 0.72,
      );

  Map<String, dynamic> toJson() => {
        'sizePreset': sizePreset.code,
        'diameterMm': diameterMm,
        'shape': shape.name,
        'labelPlacement': labelPlacement.wireValue,
        'strokeWidthMm': strokeWidthMm,
        'minHorizontalGapMm': minHorizontalGapMm,
        'minVerticalGapMm': minVerticalGapMm,
        'sampleInnerRatio': sampleInnerRatio,
      };
}

enum SectionType {
  mcq('mcq', 'Múltipla escolha'),
  trueFalse('true_false', 'Verdadeiro ou falso'),
  discursiveScore('discursive_score', 'Nota discursiva');

  const SectionType(this.wireValue, this.label);
  final String wireValue;
  final String label;

  static SectionType fromWire(String value) => SectionType.values.firstWhere(
        (t) => t.wireValue == value,
        orElse: () => SectionType.mcq,
      );
}

class SectionSpec {
  const SectionSpec({
    required this.id,
    required this.title,
    this.subject,
    required this.type,
    this.startQuestionNumber,
    this.questionCount,
    this.options,
    required this.columns,
    this.breakBeforeSection = false,
    this.weightCorrect,
    this.weightWrong,
    this.weightBlank,
    this.discursiveConfig,
  });

  final String id;
  final String title;
  final String? subject;
  final SectionType type;
  final int? startQuestionNumber;
  final int? questionCount;
  final List<String>? options;
  final int columns;
  final bool breakBeforeSection;
  final double? weightCorrect;
  final double? weightWrong;
  final double? weightBlank;
  final DiscursiveConfig? discursiveConfig;

  bool get isObjective =>
      type == SectionType.mcq || type == SectionType.trueFalse;

  SectionSpec copyWith({
    String? title,
    String? subject,
    int? startQuestionNumber,
    int? questionCount,
    List<String>? options,
    int? columns,
    bool? breakBeforeSection,
    double? weightCorrect,
    double? weightWrong,
    double? weightBlank,
    DiscursiveConfig? discursiveConfig,
  }) =>
      SectionSpec(
        id: id,
        title: title ?? this.title,
        subject: subject ?? this.subject,
        type: type,
        startQuestionNumber: startQuestionNumber ?? this.startQuestionNumber,
        questionCount: questionCount ?? this.questionCount,
        options: options ?? this.options,
        columns: columns ?? this.columns,
        breakBeforeSection: breakBeforeSection ?? this.breakBeforeSection,
        weightCorrect: weightCorrect ?? this.weightCorrect,
        weightWrong: weightWrong ?? this.weightWrong,
        weightBlank: weightBlank ?? this.weightBlank,
        discursiveConfig: discursiveConfig ?? this.discursiveConfig,
      );

  factory SectionSpec.fromJson(Map<String, dynamic> json) => SectionSpec(
        id: json['id'] as String,
        title: json['title'] as String,
        subject: json['subject'] as String?,
        type: SectionType.fromWire(json['type'] as String),
        startQuestionNumber: (json['startQuestionNumber'] as num?)?.toInt(),
        questionCount: (json['questionCount'] as num?)?.toInt(),
        options: (json['options'] as List<dynamic>?)
            ?.map((e) => e as String)
            .toList(),
        columns: (json['columns'] as num).toInt(),
        breakBeforeSection: json['breakBeforeSection'] as bool? ?? false,
        weightCorrect: (json['weightCorrect'] as num?)?.toDouble(),
        weightWrong: (json['weightWrong'] as num?)?.toDouble(),
        weightBlank: (json['weightBlank'] as num?)?.toDouble(),
        discursiveConfig: json['discursiveConfig'] != null
            ? DiscursiveConfig.fromJson(
                json['discursiveConfig'] as Map<String, dynamic>)
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (subject != null) 'subject': subject,
        'type': type.wireValue,
        if (startQuestionNumber != null)
          'startQuestionNumber': startQuestionNumber,
        if (questionCount != null) 'questionCount': questionCount,
        if (options != null) 'options': options,
        'columns': columns,
        'breakBeforeSection': breakBeforeSection,
        if (weightCorrect != null) 'weightCorrect': weightCorrect,
        if (weightWrong != null) 'weightWrong': weightWrong,
        if (weightBlank != null) 'weightBlank': weightBlank,
        if (discursiveConfig != null)
          'discursiveConfig': discursiveConfig!.toJson(),
      };
}

class DiscursiveConfig {
  const DiscursiveConfig({
    required this.integerMin,
    required this.integerMax,
    required this.decimalValues,
    this.filledBy = 'teacher',
    this.label = 'Nota Discursiva (uso do professor)',
  });

  final int integerMin;
  final int integerMax;
  final List<double> decimalValues;
  final String filledBy;
  final String label;

  factory DiscursiveConfig.fromJson(Map<String, dynamic> json) =>
      DiscursiveConfig(
        integerMin: (json['integerMin'] as num).toInt(),
        integerMax: (json['integerMax'] as num).toInt(),
        decimalValues: (json['decimalValues'] as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList(),
        filledBy: json['filledBy'] as String? ?? 'teacher',
        label: json['label'] as String? ?? 'Nota Discursiva (uso do professor)',
      );

  Map<String, dynamic> toJson() => {
        'integerMin': integerMin,
        'integerMax': integerMax,
        'decimalValues': decimalValues,
        'filledBy': filledBy,
        'label': label,
      };
}

class GradingDefaults {
  const GradingDefaults({
    required this.defaultWeightCorrect,
    required this.defaultWeightWrong,
    required this.defaultWeightBlank,
    this.allowNegativeFinalScore = false,
    required this.roundingDecimals,
    this.maxScoreOverride,
  });

  final double defaultWeightCorrect;
  final double defaultWeightWrong;
  final double defaultWeightBlank;
  final bool allowNegativeFinalScore;
  final int roundingDecimals;
  final double? maxScoreOverride;

  factory GradingDefaults.fromJson(Map<String, dynamic> json) =>
      GradingDefaults(
        defaultWeightCorrect: (json['defaultWeightCorrect'] as num).toDouble(),
        defaultWeightWrong: (json['defaultWeightWrong'] as num).toDouble(),
        defaultWeightBlank: (json['defaultWeightBlank'] as num).toDouble(),
        allowNegativeFinalScore:
            json['allowNegativeFinalScore'] as bool? ?? false,
        roundingDecimals: (json['roundingDecimals'] as num).toInt(),
        maxScoreOverride: (json['maxScoreOverride'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'defaultWeightCorrect': defaultWeightCorrect,
        'defaultWeightWrong': defaultWeightWrong,
        'defaultWeightBlank': defaultWeightBlank,
        'allowNegativeFinalScore': allowNegativeFinalScore,
        'roundingDecimals': roundingDecimals,
        'maxScoreOverride': maxScoreOverride,
      };
}

class NormalizedRect {
  const NormalizedRect({
    required this.x,
    required this.y,
    required this.w,
    required this.h,
  });

  final double x;
  final double y;
  final double w;
  final double h;

  factory NormalizedRect.fromJson(Map<String, dynamic> json) => NormalizedRect(
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        w: (json['w'] as num).toDouble(),
        h: (json['h'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'w': w, 'h': h};
}

class NormalizedBubble {
  const NormalizedBubble({
    required this.value,
    required this.cx,
    required this.cy,
    required this.r,
  });

  final String value;
  final double cx;
  final double cy;
  final double r;

  factory NormalizedBubble.fromJson(Map<String, dynamic> json) =>
      NormalizedBubble(
        value: json['value'] as String,
        cx: (json['cx'] as num).toDouble(),
        cy: (json['cy'] as num).toDouble(),
        r: (json['r'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'value': value, 'cx': cx, 'cy': cy, 'r': r};
}

class BubbleGroup {
  const BubbleGroup({
    required this.sectionId,
    required this.kind,
    this.questionNumber,
    required this.bubbles,
  });

  final String sectionId;
  final String kind; // question | discursive_integer | discursive_decimal
  final int? questionNumber;
  final List<NormalizedBubble> bubbles;

  factory BubbleGroup.fromJson(Map<String, dynamic> json) => BubbleGroup(
        sectionId: json['sectionId'] as String,
        kind: json['kind'] as String,
        questionNumber: (json['questionNumber'] as num?)?.toInt(),
        bubbles: (json['bubbles'] as List<dynamic>)
            .map((e) => NormalizedBubble.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'sectionId': sectionId,
        'kind': kind,
        if (questionNumber != null) 'questionNumber': questionNumber,
        'bubbles': bubbles.map((b) => b.toJson()).toList(),
      };
}

class RollDigitGroup {
  const RollDigitGroup({required this.digitIndex, required this.bubbles});

  final int digitIndex;
  final List<NormalizedBubble> bubbles;

  factory RollDigitGroup.fromJson(Map<String, dynamic> json) => RollDigitGroup(
        digitIndex: (json['digitIndex'] as num).toInt(),
        bubbles: (json['bubbles'] as List<dynamic>)
            .map((e) => NormalizedBubble.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'digitIndex': digitIndex,
        'bubbles': bubbles.map((b) => b.toJson()).toList(),
      };
}

class ComputedLayout {
  const ComputedLayout({
    required this.canonicalPxPerMm,
    required this.fiducialBoxWidthMm,
    required this.fiducialBoxHeightMm,
    required this.qrRegion,
    this.rollDigits = const [],
    required this.bubbles,
  });

  final double canonicalPxPerMm;
  final double fiducialBoxWidthMm;
  final double fiducialBoxHeightMm;
  final NormalizedRect qrRegion;
  final List<RollDigitGroup> rollDigits;
  final List<BubbleGroup> bubbles;

  factory ComputedLayout.fromJson(Map<String, dynamic> json) {
    final box = json['fiducialBoxMm'] as Map<String, dynamic>;
    return ComputedLayout(
      canonicalPxPerMm: (json['canonicalPxPerMm'] as num).toDouble(),
      fiducialBoxWidthMm: (box['width'] as num).toDouble(),
      fiducialBoxHeightMm: (box['height'] as num).toDouble(),
      qrRegion:
          NormalizedRect.fromJson(json['qrRegion'] as Map<String, dynamic>),
      rollDigits: (json['rollDigits'] as List<dynamic>? ?? const [])
          .map((e) => RollDigitGroup.fromJson(e as Map<String, dynamic>))
          .toList(),
      bubbles: (json['bubbles'] as List<dynamic>)
          .map((e) => BubbleGroup.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'canonicalPxPerMm': canonicalPxPerMm,
        'fiducialBoxMm': {
          'width': fiducialBoxWidthMm,
          'height': fiducialBoxHeightMm,
        },
        'qrRegion': qrRegion.toJson(),
        if (rollDigits.isNotEmpty)
          'rollDigits': rollDigits.map((r) => r.toJson()).toList(),
        'bubbles': bubbles.map((b) => b.toJson()).toList(),
      };
}
