/// Resultado da identificação de um marcador ArUco `DICT_4X4_50`.
class ArucoMatch {
  const ArucoMatch({
    required this.id,
    required this.rotationSteps,
    required this.hammingDistance,
  });

  /// ID do marcador (0..3).
  final int id;

  /// Quantidade de rotações horárias de 90° necessárias para alinhar a amostra
  /// com a orientação canônica (`0` = 0°, `1` = 90°, `2` = 180°, `3` = 270°).
  final int rotationSteps;

  /// Distância de Hamming encontrada no miolo 4×4.
  final int hammingDistance;
}

/// Renderizador e decodificador vetorial determinístico para os 4 marcadores
/// fiduciais oficiais OpenCV `DICT_4X4_50` (IDs 0..3) em matriz 6×6
/// (borda preta de 1 bit + miolo 4×4).
///
/// Extraído diretamente de `DICT_4X4_1000_BYTES` em
/// `opencv/modules/objdetect/src/aruco/predefined_dictionaries.hpp`
/// (no OpenCV bit `1` = branco e `0` = preto; aqui `1` = preto e `0` = branco):
/// - ID 0: `[181, 50]`
/// - ID 1: `[15, 154]`
/// - ID 2: `[51, 45]`
/// - ID 3: `[153, 70]`
class ArucoRenderer {
  const ArucoRenderer._();

  static final Map<int, List<List<int>>> _canonicalMatrices = _buildCanonical();

  static Map<int, List<List<int>>> _buildCanonical() {
    const rawBytes = <int, List<int>>{
      0: [181, 50],
      1: [15, 154],
      2: [51, 45],
      3: [153, 70],
    };
    final result = <int, List<List<int>>>{};
    for (final entry in rawBytes.entries) {
      final value = (entry.value[0] << 8) | entry.value[1];
      final grid = List.generate(
        6,
        (r) => List.generate(6, (c) {
          if (r == 0 || r == 5 || c == 0 || c == 5) return 1;
          final bitIndex = 15 - ((r - 1) * 4 + (c - 1));
          final isWhite = ((value >> bitIndex) & 1) == 1;
          return isWhite ? 0 : 1;
        }),
      );
      result[entry.key] = grid;
    }
    return result;
  }

  static List<List<int>> matrixFor(int id) {
    final matrix = _canonicalMatrices[id];
    if (matrix == null) {
      throw ArgumentError('ID ArUco não suportado: $id (esperado 0..3).');
    }
    return matrix;
  }

  static bool isBlack(int id, int row, int col) =>
      matrixFor(id)[row][col] == 1;

  /// Identifica uma amostra binária 6×6 (1 = preto, 0 = branco) comparando
  /// contra os IDs 0..3 do dicionário `DICT_4X4_50` nas 4 rotações.
  static ArucoMatch? identifyMarker(
    List<List<int>> sampled6x6, {
    int maxCorrectionBits = 1,
  }) {
    if (sampled6x6.length != 6 || sampled6x6.any((row) => row.length != 6)) {
      return null;
    }

    // Valida borda externa preta (20 células; exige >= 18 pretas).
    var blackBorder = 0;
    for (var i = 0; i < 6; i++) {
      if (sampled6x6[0][i] == 1) blackBorder++;
      if (sampled6x6[5][i] == 1) blackBorder++;
    }
    for (var r = 1; r < 5; r++) {
      if (sampled6x6[r][0] == 1) blackBorder++;
      if (sampled6x6[r][5] == 1) blackBorder++;
    }
    if (blackBorder < 18) return null;

    var inner = List.generate(
      4,
      (r) => List.generate(4, (c) => sampled6x6[r + 1][c + 1]),
    );

    ArucoMatch? best;
    for (var rot = 0; rot < 4; rot++) {
      for (var id = 0; id < 4; id++) {
        final ref = matrixFor(id);
        var dist = 0;
        for (var r = 0; r < 4; r++) {
          for (var c = 0; c < 4; c++) {
            if (inner[r][c] != ref[r + 1][c + 1]) dist++;
          }
        }
        if (dist <= maxCorrectionBits &&
            (best == null || dist < best.hammingDistance)) {
          best = ArucoMatch(
            id: id,
            rotationSteps: rot,
            hammingDistance: dist,
          );
          if (dist == 0) return best;
        }
      }
      inner = _rotate90Cw(inner);
    }
    return best;
  }

  static List<List<int>> _rotate90Cw(List<List<int>> m) {
    final n = m.length;
    return List.generate(
      n,
      (r) => List.generate(n, (c) => m[n - 1 - c][r]),
    );
  }
}
