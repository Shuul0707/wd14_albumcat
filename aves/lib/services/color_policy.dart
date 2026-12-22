import 'dart:math' as math;
import 'dart:typed_data';

enum SubjectColor { pink, yellow }

SubjectColor? subjectColor(String text) {
  final match = RegExp(r'^(粉红色|粉色|黄色)(?:的)?(?:生物|动物|角色|卡通人物|小动物|小怪物)?$').firstMatch(text.replaceAll(RegExp(r'\s+'), ''));
  if (match == null) return null;
  return match[1] == '黄色' ? SubjectColor.yellow : SubjectColor.pink;
}

// A coarse color cue, not a segmentation mask. Count a central pixel twice.
double colorCoverage(Uint8List rgba, int width, int height, SubjectColor target) {
  var count = 0;
  var total = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      if (rgba[i + 3] < 128) continue;
      final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
      final weight = x * 4 >= width && x * 4 < 3 * width && y * 4 >= height && y * 4 < 3 * height ? 2 : 1;
      total += weight;
      final matches = target == SubjectColor.pink ? r >= 145 && r - g >= 24 && b >= 85 && b >= g - 12 && r >= b - 8 && r - b <= 115 : r >= 135 && g >= 110 && (r - g).abs() <= 85 && g - b >= 40 && r - b >= 50;
      if (matches) count += weight;
    }
  }
  return total == 0 ? 0 : count / total;
}

bool wantsSubject(String text) => subjectColor(text) != null && !const {'粉色', '粉红色', '黄色'}.contains(text.trim().replaceAll(RegExp(r'\s+'), ''));

String subjectPrompt(String text) => text.contains('角色') || text.contains('人物') ? '卡通人物、动漫角色或玩偶' : '可爱的小动物、卡通小精灵或动物玩偶';

double subjectRank(double cosine, double? evidence, double? objectCosine) => colorRank(objectCosine == null ? cosine : .50 * cosine + .50 * objectCosine, evidence);

const colorPoolSize = 64;
const colorFloor = .025;
const balancedColor = .06;
const strictColor = .12;

double colorRank(double cosine, double? evidence) => cosine + .06 * ((evidence ?? 0) / .2).clamp(0, 1);

// Connected color regions are evidence, not a semantic segmentation mask.
// Suppress edge-spanning backgrounds and tiny disconnected decorations.
// Work on a bounded thumbnail and reuse the queue for every component.
double subjectEvidence(Uint8List pixels, int width, int height, SubjectColor target) {
  final size = width * height;
  if (size == 0 || pixels.length != 4 * size) return 0;
  final mask = Uint8List(size);
  final queue = Int32List(size);
  var visible = 0;
  int centerCount = 0, detail = 0;
  for (int i = 0; i < size; i++) {
    final k = i * 4;
    if (pixels[k + 3] < 128) continue;
    visible++;
    final r = pixels[k], g = pixels[k + 1], b = pixels[k + 2];
    final x = i % width, y = i ~/ width;
    if (x * 5 >= width && x * 5 < 4 * width && y * 5 >= height && y * 5 < 4 * height) {
      centerCount++;
      if (x > 0 && pixels[k - 1] >= 128) {
        final diff = (r + g + b - pixels[k - 4] - pixels[k - 3] - pixels[k - 2]).abs();
        if (diff > 75) detail++;
      }
    }
    final pink = r >= 120 && r - g >= 19 && b >= 75 && b >= g - 9 && r >= b - 12 && r - b <= 110;
    final yellow = r >= 120 && g >= 95 && r - g <= 76 && g - r <= 18 && g - b >= 34 && r - b >= 45;
    if (target == SubjectColor.pink ? pink : yellow) mask[i] = 1;
  }
  if (visible == 0) return 0;
  double best = 0, total = 0;
  int largest = 0;
  for (int start = 0; start < size; start++) {
    if (mask[start] == 0) continue;
    var end = 1, central = 0, border = 0, sides = 0;
    queue[0] = start;
    mask[start] = 0;
    for (int head = 0; head < end; head++) {
      final pos = queue[head], x = pos % width, y = pos ~/ width;
      if (x == 0 || y == 0 || x == width - 1 || y == height - 1) border++;
      if (x == 0) sides |= 1;
      if (x == width - 1) sides |= 2;
      if (y == 0) sides |= 4;
      if (y == height - 1) sides |= 8;
      if (x * 5 >= width && x * 5 < 4 * width && y * 5 >= height && y * 5 < 4 * height) central++;
      for (int ny = math.max(0, y - 1); ny <= math.min(height - 1, y + 1); ny++) {
        for (int nx = math.max(0, x - 1); nx <= math.min(width - 1, x + 1); nx++) {
          final n = ny * width + nx;
          if (mask[n] == 1) {
            mask[n] = 0;
            queue[end++] = n;
          }
        }
      }
    }
    if (end < math.max(2, size * .003)) continue;
    largest = math.max(largest, end);
    final edgeShare = border / math.max(1, 2 * (width + height) - 4);
    final background = sides == 15 || edgeShare > .40 || (edgeShare > .16 && central == 0);
    final value = end / size * (0.85 + 1.05 * central / end) * (background ? .04 : 1);
    best = math.max(best, value);
    total += value;
  }
  // A close-up can touch all four sides. Frequent local brightness changes
  // near the centre distinguish it from a flat wash of background colour.
  final contrast = largest >= size * .08 && detail > centerCount * .10;
  final fallback = contrast ? .23 * colorCoverage(pixels, width, height, target) : 0.0;
  return math.max(fallback, 1.10 * (best + .45 * (total - best))).clamp(0.0, 1.0);
}
