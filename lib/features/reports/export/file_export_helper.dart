import 'dart:typed_data';

import 'file_export_helper_web.dart'
    if (dart.library.io) 'file_export_helper_io.dart';

/// Salva no dispositivo (Android/iOS/desktop) ou dispara download (Web/Wasm).
/// Retorna o caminho local salvo ou o nome do arquivo baixado.
Future<String> exportBinaryFile({
  required String filename,
  required Uint8List bytes,
  required String mimeType,
}) =>
    platformExportBinaryFile(
      filename: filename,
      bytes: bytes,
      mimeType: mimeType,
    );
