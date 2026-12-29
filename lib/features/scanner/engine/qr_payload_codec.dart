import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Codec para o payload compacto do QR Code conforme docs/02-template-spec-contrato.md:
/// `v1|<examId8>|<tplHash6>|<paperSet>|<studentRef>`
class QrPayload {
  const QrPayload({
    required this.version,
    required this.examId8,
    required this.tplHash6,
    required this.paperSet,
    required this.studentRef,
  });

  final String version;
  final String examId8;
  final String tplHash6;
  final String paperSet;
  final String studentRef;

  String encode() => '$version|$examId8|$tplHash6|$paperSet|$studentRef';

  bool get hasPreprintedStudent => studentRef.isNotEmpty;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QrPayload &&
          other.version == version &&
          other.examId8 == examId8 &&
          other.tplHash6 == tplHash6 &&
          other.paperSet == paperSet &&
          other.studentRef == studentRef;

  @override
  int get hashCode =>
      Object.hash(version, examId8, tplHash6, paperSet, studentRef);

  @override
  String toString() => encode();
}

class QrPayloadCodec {
  const QrPayloadCodec._();

  static const String currentVersion = 'v1';

  static String encode({
    required String examId8,
    required String tplHash6,
    required String paperSet,
    String studentRef = '',
  }) {
    final normalizedExam = examId8.trim();
    final normalizedHash = tplHash6.trim();
    final normalizedSet = paperSet.trim().toUpperCase();
    final normalizedStudent = studentRef.trim();

    if (normalizedExam.length != 8) {
      throw ArgumentError('examId8 deve ter exatamente 8 caracteres.');
    }
    if (normalizedHash.length != 6) {
      throw ArgumentError('tplHash6 deve ter exatamente 6 caracteres.');
    }
    if (!RegExp(r'^[A-F]$').hasMatch(normalizedSet)) {
      throw ArgumentError('paperSet deve ser uma letra entre A e F.');
    }
    if (normalizedStudent.contains('|') || normalizedStudent.length > 8) {
      throw ArgumentError('studentRef inválido (máx. 8 chars sem "|").');
    }

    return QrPayload(
      version: currentVersion,
      examId8: normalizedExam,
      tplHash6: normalizedHash,
      paperSet: normalizedSet,
      studentRef: normalizedStudent,
    ).encode();
  }

  static QrPayload? tryDecode(String raw) {
    final parts = raw.trim().split('|');
    if (parts.length != 5) return null;
    if (parts[0] != currentVersion) return null;
    if (parts[1].length != 8) return null;
    if (parts[2].length != 6) return null;
    if (!RegExp(r'^[A-F]$').hasMatch(parts[3])) return null;
    if (parts[4].length > 8) return null;

    return QrPayload(
      version: parts[0],
      examId8: parts[1],
      tplHash6: parts[2],
      paperSet: parts[3],
      studentRef: parts[4],
    );
  }

  /// Gera os 6 caracteres hexadecimais iniciais do SHA-256 do snapshot.
  static String computeTemplateHash6(String templateSnapshotJson) {
    final digest = sha256.convert(utf8.encode(templateSnapshotJson));
    return digest.toString().substring(0, 6);
  }

  /// Gera um código curto de 8 caracteres hexadecimais a partir do ID da prova.
  static String deriveExamCode8(String examId) {
    final digest = sha256.convert(utf8.encode(examId));
    return digest.toString().substring(0, 8);
  }
}
