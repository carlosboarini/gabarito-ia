import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

/// Gera os ícones oficiais "Caderno & Caneta Bic" do Gabarito IA em PNG RGB
/// opaco (sem canal alpha, exigido pela App Store Connect) para Android, iOS
/// e Web/PWA.
void main() {
  final standard = _renderMasterIcon(size: 1024, maskable: false);
  final maskable = _renderMasterIcon(size: 1024, maskable: true);

  final androidIcons = <String, int>{
    'android/app/src/main/res/mipmap-mdpi/ic_launcher.png': 48,
    'android/app/src/main/res/mipmap-hdpi/ic_launcher.png': 72,
    'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png': 96,
    'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png': 144,
    'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png': 192,
  };

  final iosIcons = <String, int>{
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@1x.png': 20,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png': 40,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@3x.png': 60,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@1x.png': 29,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@2x.png': 58,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@3x.png': 87,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@1x.png': 40,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@2x.png': 80,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@3x.png': 120,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@2x.png': 120,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png': 180,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@1x.png': 76,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@2x.png': 152,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-83.5x83.5@2x.png':
        167,
    'ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png':
        1024,
  };

  final webStandard = <String, int>{
    'web/favicon.png': 32,
    'web/icons/Icon-192.png': 192,
    'web/icons/Icon-512.png': 512,
  };

  final webMaskable = <String, int>{
    'web/icons/Icon-maskable-192.png': 192,
    'web/icons/Icon-maskable-512.png': 512,
  };

  var written = 0;

  void writeAll(Map<String, int> targets, img.Image master) {
    for (final entry in targets.entries) {
      final resized = entry.value == master.width
          ? master
          : img.copyResize(
              master,
              width: entry.value,
              height: entry.value,
              interpolation: img.Interpolation.cubic,
            );
      final file = File(entry.key);
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync(img.encodePng(resized));
      written++;
    }
  }

  writeAll(androidIcons, standard);
  writeAll(iosIcons, standard);
  writeAll(webStandard, standard);
  writeAll(webMaskable, maskable);

  stdout.writeln('Generated $written Gabarito IA brand icon files.');
}

img.Image _renderMasterIcon({required int size, required bool maskable}) {
  final canvas = img.Image(width: size, height: size, numChannels: 3);

  // Fundo gradiente sutil Azul Bic (#1A4BD6 -> #1439A8), totalmente opaco.
  for (var y = 0; y < size; y++) {
    final t = y / (size - 1);
    final r = (0x1A + (0x14 - 0x1A) * t).round();
    final g = (0x4B + (0x39 - 0x4B) * t).round();
    final b = (0xD6 + (0xA8 - 0xD6) * t).round();
    for (var x = 0; x < size; x++) {
      canvas.setPixelRgb(x, y, r, g, b);
    }
  }

  final s = size.toDouble();
  final cardW = s * (maskable ? 0.50 : 0.60);
  final cardH = s * (maskable ? 0.60 : 0.72);
  final cardX = (s - cardW) / 2.0;
  final cardY = (s - cardH) / 2.0 - s * (maskable ? 0.01 : 0.015);
  final cardRadius = s * (maskable ? 0.042 : 0.050);

  // Folha de gabarito branca-papel (#F8F9FB) com borda discreta (#D8DEE8).
  _fillRoundedRect(
    canvas,
    cardX - s * 0.008,
    cardY - s * 0.008,
    cardW + s * 0.016,
    cardH + s * 0.016,
    cardRadius + s * 0.006,
    img.ColorRgb8(0xD8, 0xDE, 0xE8),
  );
  _fillRoundedRect(
    canvas,
    cardX,
    cardY,
    cardW,
    cardH,
    cardRadius,
    img.ColorRgb8(0xF8, 0xF9, 0xFB),
  );

  // 4 fiduciais ArUco minimalistas nos cantos da folha (#101828).
  final ink = img.ColorRgb8(0x10, 0x18, 0x28);
  final fPad = cardW * 0.095;
  final fSize = cardW * 0.088;
  final fCorners = [
    (cardX + fPad, cardY + fPad),
    (cardX + cardW - fPad - fSize, cardY + fPad),
    (cardX + fPad, cardY + cardH - fPad - fSize),
    (cardX + cardW - fPad - fSize, cardY + cardH - fPad - fSize),
  ];
  for (final (fx, fy) in fCorners) {
    img.fillRect(
      canvas,
      x1: fx.round(),
      y1: fy.round(),
      x2: (fx + fSize).round(),
      y2: (fy + fSize).round(),
      color: ink,
    );
    final inner = fSize * 0.28;
    img.fillRect(
      canvas,
      x1: (fx + inner).round(),
      y1: (fy + inner).round(),
      x2: (fx + fSize - inner).round(),
      y2: (fy + fSize - inner).round(),
      color: img.ColorRgb8(0xF8, 0xF9, 0xFB),
    );
    final dot = fSize * 0.40;
    img.fillRect(
      canvas,
      x1: (fx + dot).round(),
      y1: (fy + dot).round(),
      x2: (fx + fSize - dot).round(),
      y2: (fy + fSize - dot).round(),
      color: ink,
    );
  }

  // Barra fina de cabeçalho no topo da folha.
  _fillRoundedRect(
    canvas,
    cardX + cardW * 0.24,
    cardY + fPad + fSize * 0.22,
    cardW * 0.52,
    fSize * 0.56,
    fSize * 0.14,
    img.ColorRgb8(0xCB, 0xD5, 0xE1),
  );

  // 3 linhas de 5 bolhas OMR com marcação Azul Bic (colunas 1, 3 e 2).
  final bubbleOutline = img.ColorRgb8(0x94, 0xA3, 0xB8);
  final bubbleFill = img.ColorRgb8(0x1A, 0x4B, 0xD6);
  const markedCols = [1, 3, 2];
  final gridTop = cardY + cardH * 0.34;
  final rowStep = cardH * 0.165;
  final gridLeft = cardX + cardW * 0.19;
  final colStep = (cardW * 0.62) / 4.0;
  final bubbleR = cardW * 0.056;
  final ringT = math.max(4.0, bubbleR * 0.18);

  for (var r = 0; r < 3; r++) {
    final cy = gridTop + r * rowStep;
    for (var c = 0; c < 5; c++) {
      final cx = gridLeft + c * colStep;
      if (c == markedCols[r]) {
        _fillDisc(canvas, cx, cy, bubbleR, bubbleFill);
      } else {
        _drawRing(canvas, cx, cy, bubbleR, ringT, bubbleOutline);
      }
    }
  }

  // Selo circular esmeralda (#13795B) no canto inferior direito com checkmark branco.
  final badgeR = s * (maskable ? 0.14 : 0.175);
  final badgeCx = cardX + cardW - badgeR * 0.25;
  final badgeCy = cardY + cardH - badgeR * 0.22;
  _fillDisc(
    canvas,
    badgeCx,
    badgeCy,
    badgeR + s * 0.022,
    img.ColorRgb8(0xF8, 0xF9, 0xFB),
  );
  _fillDisc(
    canvas,
    badgeCx,
    badgeCy,
    badgeR,
    img.ColorRgb8(0x13, 0x79, 0x5B),
  );

  final stroke = badgeR * 0.24;
  final white = img.ColorRgb8(0xFF, 0xFF, 0xFF);
  final p1x = badgeCx - badgeR * 0.38;
  final p1y = badgeCy + badgeR * 0.04;
  final p2x = badgeCx - badgeR * 0.10;
  final p2y = badgeCy + badgeR * 0.32;
  final p3x = badgeCx + badgeR * 0.42;
  final p3y = badgeCy - badgeR * 0.26;

  _drawThickSegment(canvas, p1x, p1y, p2x, p2y, stroke, white);
  _drawThickSegment(canvas, p2x, p2y, p3x, p3y, stroke, white);

  return canvas;
}

void _fillRoundedRect(
  img.Image canvas,
  double x,
  double y,
  double w,
  double h,
  double r,
  img.Color color,
) {
  final x0 = math.max(0, x.floor());
  final y0 = math.max(0, y.floor());
  final x1 = math.min(canvas.width - 1, (x + w).ceil());
  final y1 = math.min(canvas.height - 1, (y + h).ceil());
  final r2 = r * r;

  for (var py = y0; py <= y1; py++) {
    for (var px = x0; px <= x1; px++) {
      final dx = px < x + r
          ? (x + r) - px
          : (px > x + w - r ? px - (x + w - r) : 0.0);
      final dy = py < y + r
          ? (y + r) - py
          : (py > y + h - r ? py - (y + h - r) : 0.0);
      if (dx * dx + dy * dy <= r2) {
        canvas.setPixel(px, py, color);
      }
    }
  }
}

void _fillDisc(
  img.Image canvas,
  double cx,
  double cy,
  double r,
  img.Color color,
) {
  final x0 = math.max(0, (cx - r).floor());
  final y0 = math.max(0, (cy - r).floor());
  final x1 = math.min(canvas.width - 1, (cx + r).ceil());
  final y1 = math.min(canvas.height - 1, (cy + r).ceil());
  final r2 = r * r;

  for (var py = y0; py <= y1; py++) {
    final dy = py - cy;
    for (var px = x0; px <= x1; px++) {
      final dx = px - cx;
      if (dx * dx + dy * dy <= r2) {
        canvas.setPixel(px, py, color);
      }
    }
  }
}

void _drawRing(
  img.Image canvas,
  double cx,
  double cy,
  double outerR,
  double thickness,
  img.Color color,
) {
  final x0 = math.max(0, (cx - outerR).floor());
  final y0 = math.max(0, (cy - outerR).floor());
  final x1 = math.min(canvas.width - 1, (cx + outerR).ceil());
  final y1 = math.min(canvas.height - 1, (cy + outerR).ceil());
  final outer2 = outerR * outerR;
  final innerR = math.max(0.0, outerR - thickness);
  final inner2 = innerR * innerR;

  for (var py = y0; py <= y1; py++) {
    final dy = py - cy;
    for (var px = x0; px <= x1; px++) {
      final dx = px - cx;
      final d2 = dx * dx + dy * dy;
      if (d2 <= outer2 && d2 >= inner2) {
        canvas.setPixel(px, py, color);
      }
    }
  }
}

void _drawThickSegment(
  img.Image canvas,
  double x1,
  double y1,
  double x2,
  double y2,
  double diameter,
  img.Color color,
) {
  final radius = diameter / 2.0;
  final dx = x2 - x1;
  final dy = y2 - y1;
  final len = math.sqrt(dx * dx + dy * dy);
  final steps = math.max(1, len.ceil() * 2);
  for (var i = 0; i <= steps; i++) {
    final t = i / steps;
    _fillDisc(canvas, x1 + dx * t, y1 + dy * t, radius, color);
  }
}
