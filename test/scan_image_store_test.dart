import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gabarito_ia/core/models/template_spec.dart';
import 'package:gabarito_ia/core/storage/scan_image_store_io.dart';
import 'package:gabarito_ia/features/scanner/engine/synthetic_sheet_renderer.dart';
import 'package:gabarito_ia/features/scanner/engine/vision_omr_engine.dart';

void main() {
  late Directory tmpDir;
  late IoScanImageStore store;

  setUp(() {
    tmpDir = Directory.systemTemp.createTempSync('gabarito_scan_store_');
    store = IoScanImageStore(baseDir: tmpDir);
  });

  tearDown(() {
    if (tmpDir.existsSync()) {
      tmpDir.deleteSync(recursive: true);
    }
  });

  test('US-04: salva JPEG retificado (<120 KB), lê de volta e limpa ao excluir prova', () async {
    final spec = TemplateSpec.fromJsonString(
      File('schemas/examples/preset_10q_4up_preprinted.json').readAsStringSync(),
    );
    final img = SyntheticSheetRenderer.render(
      spec: spec,
      filledAnswers: {
        for (var q = 1; q <= 10; q++) q: [['A', 'B', 'C', 'D', 'E'][q % 5]],
      },
    );
    final res = const VisionOmrEngine().processImage(image: img, spec: spec);
    final jpeg = res.rectifiedImageJpeg;

    expect(jpeg, isNotNull);
    expect(jpeg!.lengthInBytes, greaterThan(500));
    expect(jpeg.lengthInBytes, lessThan(120 * 1024));

    final savedPath = await store.saveRectifiedJpeg(
      examId: 'exam_demo_01',
      submissionId: 'sub_001',
      bytes: jpeg,
    );
    expect(File(savedPath).existsSync(), isTrue);

    final loaded = await store.readRectifiedJpeg(savedPath);
    expect(loaded, isNotNull);
    expect(loaded, jpeg);

    await store.deleteExamImages('exam_demo_01');
    expect(File(savedPath).existsSync(), isFalse);
    expect(await store.readRectifiedJpeg(savedPath), isNull);
  });
}
