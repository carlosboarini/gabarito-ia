import 'dart:typed_data';

import 'scan_image_store.dart';

/// Implementação em memória para Web e testes de widget.
class MemoryScanImageStore implements ScanImageStore {
  MemoryScanImageStore();

  final Map<String, Uint8List> _store = {};

  @override
  Future<String> saveRectifiedJpeg({
    required String examId,
    required String submissionId,
    required Uint8List bytes,
  }) async {
    final key = 'mem://$examId/$submissionId.jpg';
    _store[key] = Uint8List.fromList(bytes);
    return key;
  }

  @override
  Future<Uint8List?> readRectifiedJpeg(String path) async => _store[path];

  @override
  Future<void> deleteExamImages(String examId) async {
    final prefix = 'mem://$examId/';
    _store.removeWhere((k, _) => k.startsWith(prefix));
  }

  @override
  Future<void> deleteImage(String path) async {
    _store.remove(path);
  }
}
