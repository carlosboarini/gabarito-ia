import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/models/classroom_models.dart';
import '../../../core/models/template_spec.dart';
import '../../../core/state/app_store.dart';
import '../../../core/utils/score_calculator.dart';
import '../engine/omr_engine.dart';
import '../engine/qr_payload_codec.dart';
import '../engine/vision_omr_engine.dart';

enum _ScannerInputMode { liveCamera, testLab }

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key, required this.examId});

  final String examId;

  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  _ScannerInputMode _mode = _ScannerInputMode.testLab;
  SimulatedScanScenario _scenario = SimulatedScanScenario.clean;
  bool _capturing = false;
  bool _markersLocked = true;

  CameraController? _cameraController;
  bool _initializingCamera = false;
  String? _cameraError;

  bool _torchOn = false;
  bool _autoCaptureEnabled = true;
  bool _streaming = false;
  bool _analyzingFrame = false;
  DateTime _lastFrameAnalyzed = DateTime.fromMillisecondsSinceEpoch(0);
  List<({double x, double y})>? _prevLockCenters;
  int _stableLockFrames = 0;

  @override
  void dispose() {
    _stopImageStreamSync();
    _cameraController?.dispose();
    super.dispose();
  }

  void _stopImageStreamSync() {
    final controller = _cameraController;
    if (_streaming && controller != null && controller.value.isStreamingImages) {
      controller.stopImageStream().catchError((_) {});
    }
    _streaming = false;
    _prevLockCenters = null;
    _stableLockFrames = 0;
  }

  Future<void> _stopImageStream() async {
    final controller = _cameraController;
    if (_streaming && controller != null && controller.value.isStreamingImages) {
      try {
        await controller.stopImageStream();
      } catch (_) {
        // Ignora se o stream já tiver sido encerrado pela plataforma.
      }
    }
    _streaming = false;
    _prevLockCenters = null;
    _stableLockFrames = 0;
  }

  Uint8List _extractYPlane(CameraImage image) {
    final plane = image.planes.first;
    final w = image.width;
    final h = image.height;
    final rowStride = plane.bytesPerRow;
    final src = plane.bytes;
    if (rowStride == w && src.length >= w * h) {
      return src;
    }
    final out = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      final srcStart = y * rowStride;
      final dstStart = y * w;
      if (srcStart + w <= src.length) {
        out.setRange(dstStart, dstStart + w, src, srcStart);
      }
    }
    return out;
  }

  Future<void> _startAutoCaptureStream(CameraController controller) async {
    if (kIsWeb || !_autoCaptureEnabled || _streaming) return;
    if (!controller.value.isInitialized || controller.value.isStreamingImages) {
      return;
    }
    _streaming = true;
    _prevLockCenters = null;
    _stableLockFrames = 0;

    try {
      await controller.startImageStream((CameraImage image) async {
        if (!mounted || !_autoCaptureEnabled || _capturing || _analyzingFrame) {
          return;
        }
        final now = DateTime.now();
        if (now.difference(_lastFrameAnalyzed).inMilliseconds < 350) return;
        _lastFrameAnalyzed = now;
        _analyzingFrame = true;

        try {
          final profile = ref.read(appStoreProvider).profile;
          final yBytes = _extractYPlane(image);
          final est = VisionOmrEngine.detectQuickLock(
            yBytes,
            image.width,
            image.height,
            minBlurVariance: profile.laplacianMinVar.clamp(25.0, 200.0),
          );

          if (!mounted) return;
          if (est.isLocked && est.markerCenters.length == 4) {
            var stable = false;
            final prev = _prevLockCenters;
            if (prev != null && prev.length == 4) {
              var maxDrift = 0.0;
              for (var i = 0; i < 4; i++) {
                final dx = est.markerCenters[i].x - prev[i].x;
                final dy = est.markerCenters[i].y - prev[i].y;
                maxDrift = math.max(maxDrift, math.sqrt(dx * dx + dy * dy));
              }
              stable = maxDrift < 12.0;
            }
            _prevLockCenters = est.markerCenters;
            _stableLockFrames = stable ? _stableLockFrames + 1 : 1;

            if (!_markersLocked) {
              setState(() => _markersLocked = true);
            }

            if (_stableLockFrames >= 2) {
              final state = ref.read(appStoreProvider);
              final exam = state.examById(widget.examId);
              if (exam == null) return;
              final cls = state.classById(exam.classId);
              final students = cls?.activeStudents ?? const [];
              if (students.isEmpty) return;
              final subs = state.submissionsForExam(exam.id);
              final gradedIds = subs.map((s) => s.studentId).toSet();
              final nextPending =
                  students.where((s) => !gradedIds.contains(s.id)).firstOrNull;

              if (ref.read(appStoreProvider).profile.hapticsEnabled) {
                await HapticFeedback.heavyImpact();
              }
              await _stopImageStream();
              await _captureFromCamera(
                exam: exam,
                students: students,
                existingSubs: subs,
                nextPending: nextPending,
              );
            }
          } else {
            _prevLockCenters = null;
            _stableLockFrames = 0;
            if (_markersLocked) {
              setState(() => _markersLocked = false);
            }
          }
        } catch (_) {
          // Ignora frame isolado inválido durante streaming contínuo.
        } finally {
          _analyzingFrame = false;
        }
      });
    } catch (_) {
      _streaming = false;
    }
  }

  Future<void> _toggleTorch() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    final next = !_torchOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _torchOn = next);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Lanterna indisponível neste dispositivo.'),
        ),
      );
    }
  }

  Future<void> _startCamera() async {
    if (_initializingCamera || _cameraController?.value.isInitialized == true) {
      return;
    }
    setState(() {
      _initializingCamera = true;
      _cameraError = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _cameraError =
              'Nenhuma câmera disponível neste dispositivo. Use "Importar foto" ou o modo Teste OMR.';
        });
        return;
      }
      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        rear,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      await _stopImageStream();
      await _cameraController?.dispose();
      setState(() {
        _cameraController = controller;
        _markersLocked = false;
        _torchOn = false;
      });
      if (!kIsWeb && _autoCaptureEnabled) {
        await _startAutoCaptureStream(controller);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraError =
            'Permissão de câmera negada ou indisponível ($e). Importe uma foto PNG/JPG do cartão.';
      });
    } finally {
      if (mounted) setState(() => _initializingCamera = false);
    }
  }

  Future<void> _switchMode(_ScannerInputMode next) async {
    if (_mode == next) return;
    setState(() => _mode = next);
    if (next == _ScannerInputMode.liveCamera) {
      await _startCamera();
    } else {
      await _stopImageStream();
      await _cameraController?.dispose();
      if (mounted) {
        setState(() {
          _cameraController = null;
          _cameraError = null;
          _torchOn = false;
          _markersLocked = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(appStoreProvider);
    final exam = state.examById(widget.examId);
    final engine = ref.watch(omrEngineProvider);

    if (exam == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Scanner')),
        body: const Center(child: Text('Prova não encontrada.')),
      );
    }

    final cls = state.classById(exam.classId);
    final students = cls?.activeStudents ?? const [];
    final subs = state.submissionsForExam(exam.id);
    final gradedIds = subs.map((s) => s.studentId).toSet();
    final nextPending = students
        .where((s) => !gradedIds.contains(s.id))
        .firstOrNull;
    final textTheme = Theme.of(context).textTheme;
    final hasLivePreview = _mode == _ScannerInputMode.liveCamera &&
        _cameraController != null &&
        _cameraController!.value.isInitialized;

    return Scaffold(
      backgroundColor: AppColors.tinta,
      appBar: AppBar(
        backgroundColor: AppColors.tinta,
        foregroundColor: Colors.white,
        shape: const Border(),
        title: Text(
          '${subs.length}/${students.length} corrigidas',
          style: AppTheme.tabular(
            textTheme.titleLarge!.copyWith(color: Colors.white),
          ),
        ),
        actions: [
          if (hasLivePreview)
            IconButton(
              tooltip: _torchOn ? 'Desligar lanterna' : 'Ligar lanterna',
              icon: Icon(
                _torchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                color: _torchOn ? Colors.amberAccent : Colors.white,
              ),
              onPressed: _toggleTorch,
            ),
          IconButton(
            tooltip: 'Importar foto do cartão',
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: _capturing || students.isEmpty
                ? null
                : () => _pickAndProcessImage(
                      exam: exam,
                      students: students,
                      existingSubs: subs,
                      nextPending: nextPending,
                    ),
          ),
          IconButton(
            tooltip: 'Simular trava ArUco',
            icon: Icon(
              _markersLocked
                  ? Icons.qr_code_scanner_rounded
                  : Icons.filter_center_focus_rounded,
              color: _markersLocked ? const Color(0xFF5CE1A6) : Colors.white70,
            ),
            onPressed: () => setState(() => _markersLocked = !_markersLocked),
          ),
        ],
      ),
      body: Column(
        children: [
          // Visor com CameraPreview real (quando ativo) + 4 cantoneiras ArUco.
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFF192334),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (hasLivePreview) CameraPreview(_cameraController!),
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _ViewfinderCornersPainter(
                        locked: _markersLocked || hasLivePreview,
                      ),
                    ),
                  ),
                  if (!hasLivePreview)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_initializingCamera)
                              const CircularProgressIndicator(
                                color: Color(0xFF5CE1A6),
                              )
                            else
                              Icon(
                                _cameraError != null
                                    ? Icons.videocam_off_outlined
                                    : (_markersLocked
                                        ? Icons.check_circle_outline_rounded
                                        : Icons.center_focus_weak_rounded),
                                size: 36,
                                color: _cameraError != null
                                    ? Colors.amberAccent
                                    : (_markersLocked
                                        ? const Color(0xFF5CE1A6)
                                        : Colors.white70),
                              ),
                            const SizedBox(height: 12),
                            Text(
                              _cameraError ??
                                  (_markersLocked
                                      ? '4 marcadores ArUco alinhados'
                                      : 'Alinhe os 4 cantos do cartão'),
                              textAlign: TextAlign.center,
                              style: textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              nextPending != null
                                  ? 'Próximo cartão: ${nextPending.rollLabel} ${nextPending.name}'
                                  : 'Todos os alunos já têm leitura registrada.',
                              textAlign: TextAlign.center,
                              style: textTheme.bodySmall?.copyWith(
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (_cameraError != null)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white54),
                                  backgroundColor: Colors.white10,
                                ),
                                onPressed: () => _pickAndProcessImage(
                                  exam: exam,
                                  students: students,
                                  existingSubs: subs,
                                  nextPending: nextPending,
                                ),
                                icon: const Icon(Icons.photo_library_outlined),
                                label: const Text('Importar foto (PNG/JPG)'),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  engine.engineName,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // Painel inferior: alternância Câmera ao vivo / Teste OMR.
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
            decoration: const BoxDecoration(
              color: AppColors.folha,
              borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<_ScannerInputMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _ScannerInputMode.liveCamera,
                      icon: Icon(Icons.camera_alt_outlined, size: 17),
                      label: Text('Câmera ao vivo'),
                    ),
                    ButtonSegment(
                      value: _ScannerInputMode.testLab,
                      icon: Icon(Icons.science_outlined, size: 17),
                      label: Text('Teste OMR'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (sel) => _switchMode(sel.first),
                ),
                const SizedBox(height: 12),
                if (_mode == _ScannerInputMode.testLab) ...[
                  Text(
                    'Cenário de leitura para teste',
                    style: textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final sc in SimulatedScanScenario.values)
                        ChoiceChip(
                          showCheckmark: false,
                          label: Text(sc.label),
                          selected: _scenario == sc,
                          onSelected: (_) => setState(() => _scenario = sc),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _scenario.description,
                    style: textTheme.bodySmall,
                  ),
                ] else ...[
                  Text(
                    hasLivePreview
                        ? 'Enquadre os 4 marcadores ArUco do cartão dentro das cantoneiras e toque em Capturar.'
                        : 'Você também pode importar uma foto já tirada ou um cartão digitalizado.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Captura automática ao alinhar 4 ArUco',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.tinta,
                          ),
                        ),
                      ),
                      Switch(
                        value: _autoCaptureEnabled,
                        onChanged: (enabled) async {
                          setState(() => _autoCaptureEnabled = enabled);
                          final controller = _cameraController;
                          if (hasLivePreview && controller != null) {
                            if (enabled && !kIsWeb) {
                              await _startAutoCaptureStream(controller);
                            } else {
                              await _stopImageStream();
                            }
                          }
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _capturing || students.isEmpty
                      ? null
                      : () {
                          if (_mode == _ScannerInputMode.liveCamera) {
                            if (hasLivePreview) {
                              _captureFromCamera(
                                exam: exam,
                                students: students,
                                existingSubs: subs,
                                nextPending: nextPending,
                              );
                            } else {
                              _pickAndProcessImage(
                                exam: exam,
                                students: students,
                                existingSubs: subs,
                                nextPending: nextPending,
                              );
                            }
                          } else {
                            _captureSimulated(
                              exam: exam,
                              students: students,
                              existingSubs: subs,
                              nextPending: nextPending,
                            );
                          }
                        },
                  icon: _capturing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          _mode == _ScannerInputMode.liveCamera && !hasLivePreview
                              ? Icons.photo_library_outlined
                              : Icons.camera_alt_outlined,
                        ),
                  label: Text(
                    _capturing
                        ? 'Lendo cartão...'
                        : (_mode == _ScannerInputMode.liveCamera && !hasLivePreview
                            ? 'Importar foto do cartão'
                            : 'Capturar cartão'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _captureFromCamera({
    required Exam exam,
    required List<Student> students,
    required List<Submission> existingSubs,
    required Student? nextPending,
  }) async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) return;
    setState(() => _capturing = true);
    try {
      await _stopImageStream();
      final shot = await controller.takePicture();
      final bytes = await shot.readAsBytes();
      await _processBytes(
        bytes: bytes,
        exam: exam,
        students: students,
        existingSubs: existingSubs,
        targetStudent: nextPending ?? students.first,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível ler o cartão: $e')),
      );
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _pickAndProcessImage({
    required Exam exam,
    required List<Student> students,
    required List<Submission> existingSubs,
    required Student? nextPending,
  }) async {
    setState(() => _capturing = true);
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(source: ImageSource.gallery);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      await _processBytes(
        bytes: bytes,
        exam: exam,
        students: students,
        existingSubs: existingSubs,
        targetStudent: nextPending ?? students.first,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível ler a imagem: $e')),
      );
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _processBytes({
    required Uint8List bytes,
    required Exam exam,
    required List<Student> students,
    required List<Submission> existingSubs,
    required Student targetStudent,
  }) async {
    final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
    final profile = ref.read(appStoreProvider).profile;
    final engine = ref.read(omrEngineProvider);
    final fallbackQr = QrPayloadCodec.tryDecode(
      QrPayloadCodec.encode(
        examId8: exam.examCode8,
        tplHash6: exam.tplHash6,
        paperSet: exam.paperSets.first,
        studentRef: '',
      ),
    );
    final result = await engine.processImageBytes(
      imageBytes: bytes,
      exam: exam,
      spec: spec,
      tMarkThreshold: profile.tMarkThreshold,
      laplacianMinVar: profile.laplacianMinVar.clamp(25.0, 200.0),
      fallbackQrPayload: fallbackQr,
    );
    await _handleScanResult(
      exam: exam,
      spec: spec,
      result: result,
      students: students,
      fallbackStudent: targetStudent,
      existingSubs: existingSubs,
      allowManualPicker: true,
    );
  }

  Future<void> _captureSimulated({
    required Exam exam,
    required List<Student> students,
    required List<Submission> existingSubs,
    required Student? nextPending,
  }) async {
    setState(() => _capturing = true);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final spec = TemplateSpec.fromJsonString(exam.templateSnapshotJson);
      final keys = ref.read(appStoreProvider).keysForExam(exam.id);
      final engine = ref.read(omrEngineProvider);
      final targetStudent =
          _scenario == SimulatedScanScenario.duplicateStudent &&
                  existingSubs.isNotEmpty
              ? students.firstWhere(
                  (s) => s.id == existingSubs.first.studentId,
                  orElse: () => students.first,
                )
              : (nextPending ?? students.first);

      final profile = ref.read(appStoreProvider).profile;
      final result = await engine.simulateScan(
        exam: exam,
        spec: spec,
        answerKey: keys,
        targetStudent: targetStudent,
        scenario: _scenario,
        tMarkThreshold: profile.tMarkThreshold,
      );
      await _handleScanResult(
        exam: exam,
        spec: spec,
        result: result,
        students: students,
        fallbackStudent: targetStudent,
        existingSubs: existingSubs,
        allowManualPicker: spec.studentId.mode == StudentIdMode.manualOnScan,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível ler o cartão: $e')),
      );
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<Student?> _resolveStudentForScan({
    required OmrScanResult result,
    required TemplateSpec spec,
    required List<Student> students,
    required Student? fallbackStudent,
    required List<Submission> existingSubs,
    required bool allowManualPicker,
  }) async {
    final qrRef = result.qrPayload?.studentRef.trim() ?? '';
    if (qrRef.isNotEmpty) {
      final refInt = int.tryParse(qrRef);
      final match = students
          .where(
            (s) => s.studentRef == qrRef || (refInt != null && s.rollNumber == refInt),
          )
          .firstOrNull;
      if (match != null) return match;
    }

    final roll = result.detectedRoll?.trim() ?? '';
    if (roll.isNotEmpty && !roll.contains('?')) {
      final rollInt = int.tryParse(roll);
      final match = students
          .where(
            (s) => s.rollLabel == roll || (rollInt != null && s.rollNumber == rollInt),
          )
          .firstOrNull;
      if (match != null) return match;
    }

    if (allowManualPicker && students.isNotEmpty && mounted) {
      final gradedIds = existingSubs.map((s) => s.studentId).toSet();
      final ungraded = students.where((s) => !gradedIds.contains(s.id)).toList();
      final graded = students.where((s) => gradedIds.contains(s.id)).toList();
      final ordered = [...ungraded, ...graded];

      return showModalBottomSheet<Student>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.folha,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
        ),
        builder: (ctx) => SafeArea(
          child: DraggableScrollableSheet(
            initialChildSize: 0.6,
            minChildSize: 0.4,
            maxChildSize: 0.9,
            expand: false,
            builder: (ctx, scrollCtrl) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Vincular cartão ao aluno',
                        style: Theme.of(ctx).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'A identificação automática não encontrou um aluno único. Escolha na lista abaixo.',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.separated(
                    controller: scrollCtrl,
                    itemCount: ordered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (ctx, index) {
                      final st = ordered[index];
                      final alreadyGraded = gradedIds.contains(st.id);
                      return ListTile(
                        leading: Text(
                          st.rollLabel,
                          style: AppTheme.tabular(
                            Theme.of(ctx).textTheme.titleMedium!,
                          ),
                        ),
                        title: Text(st.name),
                        trailing: Text(
                          alreadyGraded ? 'Já corrigido' : 'Pendente',
                          style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                                color: alreadyGraded
                                    ? AppColors.grafite
                                    : AppColors.azulBic,
                              ),
                        ),
                        onTap: () => Navigator.pop(ctx, st),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancelar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return fallbackStudent;
  }

  Future<void> _handleScanResult({
    required Exam exam,
    required TemplateSpec spec,
    required OmrScanResult result,
    required List<Student> students,
    required Student? fallbackStudent,
    required List<Submission> existingSubs,
    required bool allowManualPicker,
  }) async {
    if (!mounted) return;
    final qr = result.qrPayload;
    if (qr != null &&
        (qr.examId8 != exam.examCode8 || qr.tplHash6 != exam.tplHash6)) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cartão de outra prova ou versão'),
          content: Text(
            'O QR Code lido indica a prova ${qr.examId8} (modelo ${qr.tplHash6}), '
            'mas você está corrigindo ${exam.examCode8} (modelo ${exam.tplHash6}). '
            'Deseja continuar mesmo assim?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Continuar mesmo assim'),
            ),
          ],
        ),
      );
      if (proceed != true || !mounted) return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${result.markersDetected}/4 ArUco lidos em ${result.processingTimeMs} ms '
          '(nitidez ${result.blurVariance.toStringAsFixed(0)}).',
        ),
        duration: const Duration(seconds: 2),
      ),
    );

    final targetStudent = await _resolveStudentForScan(
      result: result,
      spec: spec,
      students: students,
      fallbackStudent: fallbackStudent,
      existingSubs: existingSubs,
      allowManualPicker: allowManualPicker,
    );
    if (targetStudent == null || !mounted) return;

    final existing = existingSubs
        .where((s) => s.studentId == targetStudent.id)
        .firstOrNull;
    if (existing != null) {
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cartão já corrigido'),
          content: Text(
            '${targetStudent.name} (${targetStudent.rollLabel}) já possui nota '
            '${existing.totalScore.toStringAsFixed(1).replaceAll('.', ',')}. '
            'O que você deseja fazer?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'discard'),
              child: const Text('Descartar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'replace'),
              child: const Text('Substituir leitura'),
            ),
          ],
        ),
      );
      if (action != 'replace') return;
    }

    final rawSet = result.qrPayload?.paperSet;
    final detectedPaperSet = (rawSet != null && exam.paperSets.contains(rawSet))
        ? rawSet
        : exam.paperSets.first;
    final keys = ref.read(appStoreProvider).keysForExam(
          exam.id,
          paperSet: detectedPaperSet,
        );
    final bd = ScoreCalculator.calculate(
      answers: result.answers,
      answerKey: keys,
      paperSet: detectedPaperSet,
      discursiveScore: result.discursiveScore,
      gradingDefaults: spec.gradingDefaults,
    );

    final submissionId = 'sub_${DateTime.now().millisecondsSinceEpoch}';
    String? savedImagePath;
    final jpeg = result.rectifiedImageJpeg;
    if (jpeg != null && jpeg.isNotEmpty) {
      try {
        savedImagePath = await ref
            .read(scanImageStoreProvider)
            .saveRectifiedJpeg(
              examId: exam.id,
              submissionId: submissionId,
              bytes: jpeg,
            );
      } catch (_) {
        savedImagePath = null;
      }
    }

    final submission = Submission(
      id: submissionId,
      examId: exam.id,
      studentId: targetStudent.id,
      detectedRoll: result.detectedRoll,
      detectedStudentRef: result.qrPayload?.studentRef,
      paperSet: detectedPaperSet,
      answers: result.answers,
      objectiveScore: bd.objectiveScore,
      discursiveScore: bd.discursiveScore,
      totalScore: bd.totalScore,
      correctCount: bd.correctCount,
      wrongCount: bd.wrongCount,
      blankCount: bd.blankCount,
      annulledCount: bd.annulledCount,
      status: result.hasConflicts
          ? SubmissionStatus.conflict
          : SubmissionStatus.ok,
      warpedImagePath: savedImagePath,
      scannedAt: DateTime.now(),
    );

    final saved =
        await ref.read(appStoreProvider.notifier).upsertSubmission(submission);

    if (!mounted) return;
    context.push('/provas/${exam.id}/revisao/${saved.id}');
  }
}

class _ViewfinderCornersPainter extends CustomPainter {
  const _ViewfinderCornersPainter({required this.locked});
  final bool locked;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = locked ? const Color(0xFF5CE1A6) : Colors.white
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    const len = 28.0;
    const pad = 16.0;
    final r = Rect.fromLTWH(pad, pad, size.width - pad * 2, size.height - pad * 2);

    canvas.drawPath(
      Path()
        ..moveTo(r.left, r.top + len)
        ..lineTo(r.left, r.top)
        ..lineTo(r.left + len, r.top),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(r.right - len, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right, r.top + len),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(r.right, r.bottom - len)
        ..lineTo(r.right, r.bottom)
        ..lineTo(r.right - len, r.bottom),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(r.left + len, r.bottom)
        ..lineTo(r.left, r.bottom)
        ..lineTo(r.left, r.bottom - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ViewfinderCornersPainter oldDelegate) =>
      oldDelegate.locked != locked;
}
