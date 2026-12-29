import 'dart:typed_data';

import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import 'omr_engine.dart';
import 'qr_payload_codec.dart';

/// Adaptador reservado para `opencv_dart` (FFI C++ em `Isolate` dedicado).
///
/// Pipeline completo especificado em `docs/04-omr-visao-e-testes.md`:
/// 1. Extração do plano Y (YUV420) e `ArucoDetector(DICT_4X4_50)` para IDs 0..3;
/// 2. Estabilidade temporal (`delta < 12 px`) + nitidez (variância do Laplaciano);
/// 3. Homografia `getPerspectiveTransform` + `warpPerspective` em `10 px/mm`;
/// 4. Leitura do QR em `qrRegion` (`v1|<examId8>|<tplHash6>|<paperSet>|<studentRef>`);
/// 5. Remoção de sombra por divisão Gaussiana (`gray / GaussianBlur`);
/// 6. Amostragem do núcleo interno (`sampleInnerRatio = 0.72`) e classificação
///    adaptativa (`T_MARK = 0.28`, `T_MAYBE = 0.14`, `GAP_DOMINANT = 0.12`);
/// 7. Liberação explícita de todos os `cv.Mat` via `.dispose()`.
class OpenCvOmrEngine implements OmrEngine {
  const OpenCvOmrEngine();

  @override
  String get engineName => 'OpenCV nativo (opencv_dart FFI)';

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
    throw UnsupportedError(
      'OpenCV nativo requer compilação Android/iOS com NDK e pacote opencv_dart. '
      'Use VisionOmrEngine para processamento pixel a pixel em Dart puro.',
    );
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
  }) {
    throw UnsupportedError(
      'OpenCV nativo requer compilação Android/iOS com NDK e pacote opencv_dart.',
    );
  }
}
