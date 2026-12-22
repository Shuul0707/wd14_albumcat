import 'dart:math' as math;
import 'dart:typed_data';

import 'package:aves/services/color_policy.dart';

/// Estimate a foreground mask from the border of a small RGBA thumbnail.
/// A flood cannot walk across a strong local edge or drift far from its seed.
Uint8List _borderBackground(Uint8List p, int w, int h) {
  final n = w * h;
  final bg = Uint8List(n);
  final queue = Int32List(n), origin = Int32List(n);
  int end = 0;
  void seed(int i) {
    if (bg[i] != 0 || p[4 * i + 3] < 128) return;
    bg[i] = 1;
    origin[i] = i;
    queue[end++] = i;
  }

  for (int x = 0; x < w; x++) {
    seed(x);
    seed(n - w + x);
  }
  for (int y = 0; y < h; y++) {
    seed(y * w);
    seed((y + 1) * w - 1);
  }
  int distance(int a, int b) {
    final r = p[4 * a] - p[4 * b], g = p[4 * a + 1] - p[4 * b + 1], b0 = p[4 * a + 2] - p[4 * b + 2];
    return r * r + g * g + b0 * b0;
  }

  void visit(int i, int j) {
    if (bg[j] != 0 || p[4 * j + 3] < 128 || distance(i, j) > 38 * 38 || distance(origin[i], j) > 72 * 72) return;
    bg[j] = 1;
    origin[j] = origin[i];
    queue[end++] = j;
  }

  for (int k = 0; k < end; k++) {
    final i = queue[k];
    if (i % w != 0) visit(i, i - 1);
    if (i % w != w - 1) visit(i, i + 1);
    if (i >= w) visit(i, i - w);
    if (i < n - w) visit(i, i + w);
  }
  return bg;
}

/// HSV in degrees. Keep shaded yellow, exclude wood tones and pale highlights.
SubjectColor? pixelColor(int r, int g, int b) {
  final v = math.max(r, math.max(g, b));
  final d = v - math.min(r, math.min(g, b));
  if (v < 60 || d < 18 || d / v < .16) return null;
  double hue =
      60 *
      (v == r
          ? (g - b) / d
          : v == g
          ? 2 + (b - r) / d
          : 4 + (r - g) / d);
  if (hue < 0) hue += 360;
  if (hue >= 39 && hue <= 68 && d / v >= .23) return SubjectColor.yellow;
  if ((hue >= 311 || hue <= 6) && v >= 117 && b >= 71 && b / r >= .46) return SubjectColor.pink;
  return null;
}

/// Estimate the strength of each color in connected foreground regions.
/// The same foreground mask and weights apply to both competing colors.
double foregroundColor(Uint8List p, int w, int h, SubjectColor target) {
  final n = w * h;
  if (w < 2 || h < 2 || p.length != n * 4) return 0;
  final bg = _borderBackground(p, w, h);
  final mask = Uint8List(n);
  final weight = Float32List(n);
  final counts = [0, 0, 0];
  int inner = 0, rim = 0, blue = 0, blueInside = 0, interiorPixels = 0;
  final queue = Int32List(n);
  for (int i = 0; i < n; i++) {
    if (p[i * 4 + 3] < 128) continue;
    final r = p[4 * i], g = p[4 * i + 1], b = p[4 * i + 2];
    if (bg[i] == 0) interiorPixels++;
    if (b - r > 40 && b - g > 12 && b > 78) {
      blue++;
      if (bg[i] == 0) blueInside++;
    }
    final color = pixelColor(r, g, b);
    if (color == null) continue;
    mask[i] = color == target ? 1 : 2;
    final x = (i % w + .5) / w, y = (i ~/ w + .5) / h;
    final central = x > .20 && x < .80 && y > .14 && y < .78;
    counts[mask[i]]++;
    if (color == target) {
      if (central) inner++;
      if (x < .08 || x > .92 || y < .08 || y > .92) rim++;
    }
    weight[i] =
        (bg[i] == 0 ? 1.0 : .025) *
        (central
            ? 1.75
            : y > .80
            ? .38
            : .85);
  }
  final best = [0.0, 0.0, 0.0], sum = [0.0, 0.0, 0.0];
  for (int start = 0; start < n; start++) {
    final c = mask[start];
    if (c == 0) continue;
    int end = 1;
    queue[0] = start;
    mask[start] = 0;
    double mass = 0;
    for (int k = 0; k < end; k++) {
      final i = queue[k], x = i % w, y = i ~/ w;
      mass += weight[i];
      for (int yy = math.max(0, y - 1); yy <= math.min(h - 1, y + 1); yy++) {
        for (int xx = math.max(0, x - 1); xx <= math.min(w - 1, x + 1); xx++) {
          final j = yy * w + xx;
          if (mask[j] == c) {
            mask[j] = 0;
            queue[end++] = j;
          }
        }
      }
    }
    if (end < math.max(3, n * .003)) continue;
    best[c] = math.max(best[c], mass);
    sum[c] += mass;
  }
  double strength(int c) => (best[c] + .45 * (sum[c] - best[c])) / n;
  // A cropped close-up can cross an edge. Recover it when its color is
  // concentrated inside the frame rather than around the perimeter.
  if (interiorPixels < n * .02 || best[1] == 0 && counts[1] > n * .05) return 0;
  final interior = math.max(0.0, (inner - 1.15 * rim) / n);
  double primary = math.max(strength(1), interior);
  final rival = strength(2);
  if (target == SubjectColor.pink) {
    // Pastel pink often has very little saturation, especially in highlights.
    primary = math.max(primary, .55 * subjectEvidence(p, w, h, target));
    if (blue > 2 * counts[1] && blueInside > n * .05 && blue > n * .15) primary *= .18;
  }
  if (primary == 0) return 0;
  final competition = rival > primary && counts[2] > 2 * counts[1] ? primary / rival : 1.0;
  return (primary * 1.45 * competition).clamp(0.0, 1.0);
}

/// Combine semantic evidence and visible foreground. Weak subject evidence
/// cannot be compensated indefinitely by a larger colored background.
double boundColorScore(double foreground, double cosine, double? objectCosine, double spatial) {
  final meaning = objectCosine == null ? cosine : .65 * cosine + .35 * objectCosine;
  final support = ((meaning - .305) / .065).clamp(0.0, 1.0);
  // Preserve small genuinely multicolored subjects when the visual and
  // semantic cues agree. Never recover a hue missing from the foreground.
  if (foreground > .005 && support > .8 && spatial >= balancedColor) {
    foreground = math.max(foreground, math.min(.06, spatial));
  }
  return math.min(foreground * (.6 + .9 * support), .03 + .97 * support * support);
}

/// Mean RGB for a 10x10 grid. Never used to remove images from the library.
Uint8List colorSignature(Uint8List rgba) {
  const width = 40;
  final out = Uint8List(300);
  for (int cell = 0; cell < 100; cell++) {
    final base = (cell ~/ 10 * 4 * width + cell % 10 * 4) * 4;
    for (int channel = 0; channel < 3; channel++) {
      int sum = 0;
      for (int y = 0; y < 4; y++) {
        for (int x = 0; x < 4; x++) {
          sum += rgba[base + (y * width + x) * 4 + channel];
        }
      }
      out[cell * 3 + channel] = sum ~/ 16;
    }
  }
  return out;
}

bool nearCopy(Uint8List a, Uint8List b) {
  if (a.length != 300 || b.length != 300) return false;
  int delta = 0, large = 0;
  for (int i = 0; i < a.length; i++) {
    final diff = (a[i] - b[i]).abs();
    if (diff > 24) large++;
    delta += diff;
    if (delta > 1500 || large > 9) return false;
  }
  return true;
}
