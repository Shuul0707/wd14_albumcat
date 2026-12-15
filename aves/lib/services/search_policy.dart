import 'dart:math' as math;

const pictureKinds = {'截图', '插画', '梗图', '照片'};

String? pictureKind(String text) {
  final word = text.trim();
  if (word == '屏幕截图' || word == '截屏') return '截图';
  if (word == '实拍') return '照片';
  return pictureKinds.contains(word) ? word : null;
}

// CLIP cosines have a query-dependent baseline. Only compare visible images.
Set<int> visualCandidates(Map<int, double> scores, double floor) {
  final rows = scores.entries.where((e) => e.value.isFinite).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (rows.isEmpty) return {};
  final mean = rows.fold<double>(0, (s, e) => s + e.value) / rows.length;
  final variance = rows.fold<double>(0, (s, e) => s + (e.value - mean) * (e.value - mean)) / rows.length;
  final peak = rows.first.value;
  final relative = rows.length < 4 ? peak - .012 : mean + math.max(.012, math.sqrt(variance) * 1.4);
  final cutoff = math.max(floor, math.max(peak - .03, relative));
  return rows.where((e) => e.value >= cutoff).take(5).map((e) => e.key).toSet();
}
