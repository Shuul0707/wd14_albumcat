import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:aves/services/color_policy.dart';
import 'package:aves/services/foreground_color.dart';
import 'package:aves/services/search_policy.dart';

double dcg(List<int> grades) {
  double score = 0;
  for (int i = 0; i < math.min(10, grades.length); i++) {
    score += (math.pow(2, grades[i]) - 1) * math.ln2 / math.log(i + 2);
  }
  return score;
}

Future<void> main() async {
  final input = jsonDecode(await stdin.transform(utf8.decoder).join());
  final pixels = (input['pixels'] as List).map((s) => base64Decode(s)).toList();
  final results = <Object>[];
  for (final item in input['queries']) {
    final String text = item['text'];
    final target = subjectColor(text)!;
    if (item['prompt'] != subjectPrompt(text)) throw FormatException('Prompt mismatch');
    final objects = List<double>.from(item['objects']);
    final grades = List<int>.from(item['grades']);
    final scores = List<double>.from(item['scores']);
    final order = List.generate(scores.length, (i) => i)..sort((a, b) => scores[b].compareTo(scores[a]));
    final candidates = visualCandidates(scores.asMap(), .15);
    final ideal = List.of(grades)..sort((a, b) => b.compareTo(a));
    final positives = grades.where((g) => g == 2).length;
    if (positives == 0 || scores.length != pixels.length || scores.length != grades.length) throw FormatException(text);
    for (final version in [7, 8]) {
      final measure = version == 7 ? subjectEvidence : foregroundColor;
      final evidence = {for (final i in order.where((i) => scores[i] >= .15).take(colorPoolSize)) i: measure(pixels[i], 40, 40, target)};
      final spatial = version == 7 ? evidence : {for (final i in evidence.keys) i: subjectEvidence(pixels[i], 40, 40, target)};
      if (version == 8) evidence.updateAll((i, value) => boundColorScore(value, scores[i], objects[i], spatial[i]!));
      final keep = order.where((i) => candidates.contains(i) || (evidence[i] ?? 0) >= colorFloor).toList();
      double rank(int i) => subjectRank(scores[i], spatial[i], objects[i]);
      keep.sort((a, b) => rank(b).compareTo(rank(a)));
      List<int> visible(double floor) {
        final shown = <int>[];
        final prints = <Uint8List>[];
        for (final i in keep.take(120)) {
          if ((evidence[i] ?? 0) < floor) continue;
          final sig = colorSignature(pixels[i]);
          if (version == 8 && prints.any((p) => nearCopy(sig, p))) continue;
          shown.add(i);
          prints.add(sig);
        }
        return shown;
      }

      final hits = visible(balancedColor);
      final relevance = hits.map((i) => grades[i]).toList();
      int tp(int k) => relevance.take(k).where((g) => g == 2).length;
      results.add({
        'query': text,
        'version': version,
        'P@10': tp(10) / 10,
        'R@20': tp(20) / positives,
        'nDCG@10': dcg(relevance) / dcg(ideal),
        'positives': positives,
        'hits': hits,
        'strict': visible(strictColor),
        'missed': order.where((i) => grades[i] == 2 && !hits.contains(i)).toList(),
        'irrelevant': hits.where((i) => grades[i] == 0).toList(),
        'color': evidence.map((i, v) => MapEntry('$i', v)),
      });
    }
  }
  stdout.write(jsonEncode(results));
}
