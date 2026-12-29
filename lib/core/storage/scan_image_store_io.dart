import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'scan_image_store.dart';

/// Implementação em disco local (`<appDocs>/gabarito_scans/<examId>/<subId>.jpg`)
/// para Android, iOS e testes unitários.
class IoScanImageStore implements ScanImageStore {
  IoScanImageStore({Directory? baseDir}) : this._(baseDir);
  IoScanImageStore._(this._baseDir);

  final Directory? _baseDir;

  Future<Directory> _resolveBaseDir() async {
    if (_baseDir != null) {
      if (!await _baseDir.exists()) {
        await _baseDir.create(recursive: true);
      }
      return _baseDir;
    }
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'gabarito_scans'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _sanitizeSegment(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

  @override
  Future<String> saveRectifiedJpeg({
    required String examId,
    required String submissionId,
    required Uint8List bytes,
  }) async {
    final base = await _resolveBaseDir();
    final examDir = Directory(p.join(base.path, _sanitizeSegment(examId)));
    if (!await examDir.exists()) {
      await examDir.create(recursive: true);
    }
    final file = File(p.join(examDir.path, '${_sanitizeSegment(submissionId)}.jpg'));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<Uint8List?> readRectifiedJpeg(String path) async {
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> deleteExamImages(String examId) async {
    final base = await _resolveBaseDir();
    final examDir = Directory(p.join(base.path, _sanitizeSegment(examId)));
    if (await examDir.exists()) {
      await examDir.delete(recursive: true);
    }
  }

  @override
  Future<void> deleteImage(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
