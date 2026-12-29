import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import 'qr_payload_codec.dart';

enum SimulatedScanScenario {
  clean('clean', 'Leitura limpa', 'Todas as bolhas nítidas, sem conflito'),
  doubleMark('double_mark', 'Dupla marcação', 'Rasura em 1 questão para revisão'),
  ambiguousPencil('ambiguous', 'Lápis fraco', 'Marcação tênue sinalizada'),
  diagonalShadow(
    'diagonal_shadow',
    'Sombra diagonal',
    'Sombra forte compensada por normalização',
  ),
  rotated180(
    'rotated_180',
    'Folha girada 180°',
    'IDs ArUco corrigem orientação automaticamente',
  ),
  duplicateStudent('duplicate', 'Aluno duplicado', 'Testa aviso de substituição');

  const SimulatedScanScenario(this.id, this.label, this.description);
  final String id;
  final String label;
  final String description;
}

class OmrScanResult {
  const OmrScanResult({
    required this.qrPayload,
    required this.detectedRoll,
    required this.answers,
    required this.discursiveScore,
    required this.processingTimeMs,
    required this.blurVariance,
    required this.markersDetected,
    this.isDuplicateHint = false,
    this.rectifiedImageJpeg,
  });

  final QrPayload? qrPayload;
  final String? detectedRoll;
  final Map<int, QuestionReadResult> answers;
  final double discursiveScore;
  final int processingTimeMs;
  final double blurVariance;
  final int markersDetected;
  final bool isDuplicateHint;
  final Uint8List? rectifiedImageJpeg;

  bool get hasConflicts => answers.values.any(
        (a) =>
            a.state == BubbleReadState.multiple ||
            a.state == BubbleReadState.ambiguous,
      );
}

class BlurryImageException implements Exception {
  const BlurryImageException({
    required this.variance,
    required this.minVariance,
  });

  final double variance;
  final double minVariance;

  @override
  String toString() =>
      'Imagem borrada (variância Laplaciana ${variance.toStringAsFixed(1)} < ${minVariance.toStringAsFixed(1)}).';
}

class FiducialDetectionException implements Exception {
  const FiducialDetectionException({required this.foundIds});
  final List<int> foundIds;

  @override
  String toString() =>
      'Foram detectados apenas ${foundIds.length}/4 marcadores ArUco (IDs: $foundIds).';
}

/// Contrato abstrato do motor OMR (ADR-04).
abstract class OmrEngine {
  String get engineName;
  bool get isNativeCameraReady;

  Future<OmrScanResult> processImageBytes({
    required Uint8List imageBytes,
    required Exam exam,
    required TemplateSpec spec,
    double tMarkThreshold = 0.28,
    double laplacianMinVar = 35.0,
    QrPayload? fallbackQrPayload,
  });

  Future<OmrScanResult> simulateScan({
    required Exam exam,
    required TemplateSpec spec,
    required List<AnswerKeyItem> answerKey,
    required Student targetStudent,
    required SimulatedScanScenario scenario,
    bool scanAsTeacherKey = false,
    double tMarkThreshold = 0.28,
  });
}

/// Implementação fallback leve sem processamento de imagem.
class InteractiveDemoOmrEngine implements OmrEngine {
  const InteractiveDemoOmrEngine();

  @override
  String get engineName => 'Modo simulação rápida';

  @override
  bool get isNativeCameraReady => false;

  @override
  Future<OmrScanResult> processImageBytes({
    required Uint8List imageBytes,
    required Exam exam,
    required TemplateSpec spec,
    double tMarkThreshold = 0.28,
    double laplacianMinVar = 35.0,
    QrPayload? fallbackQrPayload,
  }) {
    throw UnsupportedError('Use VisionOmrEngine para processar imagens reais.');
  }

  @override
  Future<OmrScanResult> simulateScan({
    required Exam exam,
    required TemplateSpec spec,
    required List<AnswerKeyItem> answerKey,
    required Student targetStudent,
    required SimulatedScanScenario scenario,
    bool scanAsTeacherKey = false,
    double tMarkThreshold = 0.28,
  }) async {
    final rng = math.Random(
      targetStudent.rollNumber * 31 + DateTime.now().millisecond,
    );
    await Future<void>.delayed(const Duration(milliseconds: 120));

    final keyByQ = <int, AnswerKeyItem>{
      for (final k in answerKey.where((e) => e.paperSet == 'A'))
        k.questionNumber: k,
    };

    final answers = <int, QuestionReadResult>{};
    for (final sec in spec.sections) {
      if (!sec.isObjective) continue;
      final start = sec.startQuestionNumber ?? 1;
      final count = sec.questionCount ?? 0;
      final opts = sec.options ?? const ['A', 'B', 'C', 'D', 'E'];
      for (var i = 0; i < count; i++) {
        final q = start + i;
        final correct = keyByQ[q]?.correctOptions.firstOrNull ?? opts.first;
        answers[q] = QuestionReadResult(
          state: BubbleReadState.marked,
          selected: [
            scanAsTeacherKey || rng.nextDouble() < 0.72
                ? correct
                : opts.firstWhere((o) => o != correct, orElse: () => opts.first),
          ],
          confidence: 0.94,
        );
      }
    }

    final qrRaw = QrPayloadCodec.encode(
      examId8: exam.examCode8,
      tplHash6: exam.tplHash6,
      paperSet: exam.paperSets.first,
      studentRef: spec.studentId.mode == StudentIdMode.qrPreprinted
          ? targetStudent.studentRef
          : '',
    );

    return OmrScanResult(
      qrPayload: QrPayloadCodec.tryDecode(qrRaw),
      detectedRoll: spec.studentId.mode == StudentIdMode.rollBubbles
          ? targetStudent.rollLabel
          : null,
      answers: answers,
      discursiveScore: 0.0,
      processingTimeMs: 140,
      blurVariance: 132.5,
      markersDetected: 4,
      isDuplicateHint: scenario == SimulatedScanScenario.duplicateStudent,
    );
  }
}
