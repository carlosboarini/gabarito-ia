import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

Future<String> platformExportBinaryFile({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'gabarito_exports'));
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final file = File(p.join(dir.path, safeName));
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
