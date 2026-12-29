import 'dart:typed_data';

import 'scan_image_store_factory_web.dart'
    if (dart.library.io) 'scan_image_store_factory_io.dart';

/// Contrato para armazenar e limpar imagens retificadas (JPEG < 120 KB)
/// vinculadas às leituras de cada prova (`US-04`).
abstract class ScanImageStore {
  Future<String> saveRectifiedJpeg({
    required String examId,
    required String submissionId,
    required Uint8List bytes,
  });

  Future<Uint8List?> readRectifiedJpeg(String path);

  Future<void> deleteExamImages(String examId);

  Future<void> deleteImage(String path);
}

ScanImageStore createDefaultScanImageStore() => createPlatformScanImageStore();
