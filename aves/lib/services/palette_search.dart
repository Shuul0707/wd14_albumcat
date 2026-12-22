import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aves/services/foreground_color.dart';
import 'package:aves/services/color_policy.dart';

enum PaletteColor { red, orange, yellow, green, blue, purple, pink, brown, black, white, grey }

const _names = {
  '红色': PaletteColor.red,
  '橙色': PaletteColor.orange,
  '黄色': PaletteColor.yellow,
  '绿色': PaletteColor.green,
  '蓝色': PaletteColor.blue,
  '紫色': PaletteColor.purple,
  '粉色': PaletteColor.pink,
  '粉红色': PaletteColor.pink,
  '棕色': PaletteColor.brown,
  '褐色': PaletteColor.brown,
  '黑色': PaletteColor.black,
  '白色': PaletteColor.white,
  '灰色': PaletteColor.grey,
};

PaletteColor? paletteQuery(String text) => _names[text.replaceAll(RegExp(r'\s+'), '')];

PaletteColor palettePixel(int r, int g, int b) {
  final v = math.max(r, math.max(g, b)), d = v - math.min(r, math.min(g, b));
  if (v <= 42) return PaletteColor.black;
  if (d < 16 || d / v < .13) return v >= 215 ? PaletteColor.white : PaletteColor.grey;
  final shared = pixelColor(r, g, b);
  if (shared == SubjectColor.yellow) return PaletteColor.yellow;
  if (shared == SubjectColor.pink) return PaletteColor.pink;
  final hue =
      (60 *
          (v == r
              ? (g - b) / d
              : v == g
              ? 2 + (b - r) / d
              : 4 + (r - g) / d)) %
      360;
  if (hue < 14 || hue >= 345) return PaletteColor.red;
  if (hue < 39) return v < 200 || d / v < .45 ? PaletteColor.brown : PaletteColor.orange;
  if (hue < 69) return PaletteColor.grey;
  if (hue < 170) return PaletteColor.green;
  if (hue < 255) return PaletteColor.blue;
  return PaletteColor.purple;
}

typedef PaletteReading = ({double fraction, int rank});

PaletteReading measurePalette(Uint8List pixels, PaletteColor target) {
  final counts = List.filled(PaletteColor.values.length, 0);
  var total = 0;
  for (int i = 0; i + 3 < pixels.length; i += 4) {
    if (pixels[i + 3] < 128) continue;
    counts[palettePixel(pixels[i], pixels[i + 1], pixels[i + 2]).index]++;
    total++;
  }
  final count = counts[target.index];
  if (total == 0 || count == 0) return (fraction: 0.0, rank: 0);
  final rank = 1 + PaletteColor.values.where((c) => counts[c.index] > count && (target.index >= PaletteColor.black.index || c.index < PaletteColor.black.index)).length;
  return (fraction: count / total, rank: rank);
}

bool paletteVisible(double fraction, int rank, bool strict) => rank > 0 && rank <= (strict ? 1 : 2) && fraction >= (strict ? strictColor : balancedColor);
