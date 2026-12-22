import 'dart:math' as math;

const pictureKinds = {'截图', '插画', '梗图', '照片'};

String? pictureKind(String text) {
  final word = text.trim();
  if (word == '屏幕截图' || word == '截屏') return '截图';
  if (word == '表情包' || word == '表情图') return '梗图';
  if (word == '实拍') return '照片';
  return pictureKinds.contains(word) ? word : null;
}

// CLIP cosines have a query-dependent baseline. Only compare visible images.
Set<int> visualCandidates(Map<int, double> scores, double floor) {
  final rows = scores.entries.where((e) => e.value.isFinite).toList()..sort((a, b) => b.value.compareTo(a.value));
  if (rows.isEmpty) return {};
  final mean = rows.fold<double>(0, (s, e) => s + e.value) / rows.length;
  final variance = rows.fold<double>(0, (s, e) => s + (e.value - mean) * (e.value - mean)) / rows.length;
  final peak = rows.first.value;
  final relative = rows.length < 4 ? peak - .012 : mean + math.max(.012, math.sqrt(variance) * 1.4);
  // Several close leaders can raise mean + 1.4σ above the best score.
  // Relax it only across a distinct gap within the existing peak window.
  var cutoff = math.max(floor, math.max(peak - .03, relative));
  if (rows.length >= 4 && cutoff > peak && peak >= floor) {
    for (var i = 1; i < rows.length; i++) {
      final upper = rows[i - 1].value;
      if (upper < peak - .03 || upper < floor) break;
      if (upper - rows[i].value >= .02) {
        cutoff = upper;
        break;
      }
    }
  }
  return rows.where((e) => e.value >= cutoff).map((e) => e.key).toSet();
}
