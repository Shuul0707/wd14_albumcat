import 'dart:convert';
import 'dart:typed_data';

import 'package:aves/model/app_vector.dart';
import 'package:aves/model/app_vectors.dart';
import 'package:aves/model/app_tags.dart';
import 'package:aves/model/entry/entry.dart';
import 'package:aves/services/search_policy.dart';
import 'package:aves/services/semantic_search_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aves/services/tag_batch_results.dart';
import 'package:aves/services/subject_color.dart';
import 'package:aves/services/hybrid_ranking.dart';
import 'package:aves/widgets/search/semantic_results.dart';

import '../common.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setUpAllServices);
  tearDownAll(tearDownAllServices);
  test('only exact single categories are returned, even offline', () async {
    await setUpServices();
    final entries = List.generate(
      6,
      (i) => AvesEntry(
        id: i + 1,
        uri: 'content://media/external/images/media/${i + 1}',
        path: null,
        contentId: i + 1,
        pageId: null,
        sourceMimeType: 'image/jpeg',
        width: 640,
        height: 480,
        sourceRotationDegrees: 0,
        sizeBytes: 100,
        sourceTitle: null,
        dateAddedSecs: null,
        dateModifiedMillis: null,
        sourceDateTakenMillis: null,
        durationMillis: null,
        trashed: false,
        origin: 0,
      ),
    );
    await appTags.setTagsById({
      1: {'截图', '蓝色'},
      2: {'照片'},
      3: {'插画'},
      4: {'梗图'},
      5: {'截图', '照片'},
    });
    for (final pair in {'截图': 1, '截屏': 1, '照片': 2, '插画': 3, '梗图': 4}.entries) {
      final result = await SemanticSearchService.searchHybrid(pair.key, server: '', token: '', entries: entries);
      expect(result.compared, 4);
      expect(result.hits.single.entry.id, pair.value);
    }
    expect(pictureKind('黄色生物截图'), isNull);
    await appTags.setTagsById(
      {
        1: {'梗图'},
        2: {'梗图'},
        3: {'梗图'},
      },
      memeScores: {1: .7, 2: .85, 3: .56},
    );
    await appTags.init();
    final memes = await SemanticSearchService.searchHybrid('表情包', server: '', token: '', entries: entries);
    expect(visibleHits(memes, MatchMode.all).length, 4);
    expect(visibleHits(memes, MatchMode.balanced).map((h) => h.entry.id), [2, 1, 4]);
    expect(visibleHits(memes, MatchMode.precise).single.entry.id, 2);
    expect(appTags.tagsOf(2), {'梗图'});
    await appTags.setTags(2, {'插画'});
    await appTags.init();
    expect(appTags.memeScore(2), isNull);
    final colors = HybridResult(const ParsedQuery(text: '粉色生物'), [HybridHit(entries.first, .3, coverage: .03), HybridHit(entries[1], .28, coverage: .06), HybridHit(entries[2], .25, coverage: .15)], colorSearch: true);
    expect(visibleHits(colors, MatchMode.balanced).length, 2);
    expect(visibleHits(colors, MatchMode.precise).single.entry.id, 3);
    expect(visibleHits(colors, MatchMode.all).length, 3);
  });
  test('flat scores never fill a 22-image grid', () {
    final scores = {for (var i = 0; i < 22; i++) i: .32};
    expect(visualCandidates(scores, .15), isEmpty);
    scores[3] = .405;
    expect(visualCandidates(scores, .15), {3});
  });

  test('retain close leaders only with a clear gap above the floor', () {
    final scores = {1: .401, 2: .4, 3: .302, 4: .301};
    expect(visualCandidates(scores, .15), {1, 2});
    expect(visualCandidates(scores, .405), isEmpty);
    expect(visualCandidates({1: .31, 2: .311, 3: .312, 4: .313}, .15), isEmpty);
  });

  test('seven clear matches survive the visual filter', () {
    final scores = {for (var i = 0; i < 30; i++) i: i < 7 ? .42 : .29};
    expect(visualCandidates(scores, .15), {0, 1, 2, 3, 4, 5, 6});
  });

  test('scope precedes top-k and broken rows do not disable search', () async {
    await setUpServices();
    addTearDown(appVectors.clear);
    AppVector row(List<double> values) => AppVector(model: 'm', dim: values.length, data: base64Encode(Float32List.fromList(values).buffer.asUint8List()), updated: 0);
    await appVectors.saveById({
      1: row([1]),
      2: row([1, 0]),
      3: row([.8, .6]),
      4: row([0, 0]),
      5: const AppVector(model: 'm', dim: 2, data: '!!', updated: 0),
      6: row([double.nan, 1]),
    });
    final q = Float32List.fromList([1, 0]);
    expect(appVectors.nearest(q, model: 'm', limit: 1).single.entryId, 2);
    expect(appVectors.nearest(q, model: 'm', limit: 1, allowedIds: {3}).single.entryId, 3);
    expect(appVectors.nearest(q, model: 'm', minScore: -2).map((h) => h.entryId), [2, 3]);
    expect(appVectors.nearest(q, model: 'm', allowedIds: {}), isEmpty);
    expect(appVectors.nearest(Float32List(2), model: 'm', minScore: -2), isEmpty);
    expect(appVectors.nearest(Float32List.fromList([1]), model: 'm').single.entryId, 1);
  });

  test('only use finite kind scores from the plan response', () {
    Object tag(String source, double score) => {'label': '梗图', 'source': source, 'score': score};
    expect(memeConfidence([tag('wd14', .98), tag('kind', .73)]), .73);
    expect(memeConfidence([tag('kind', double.nan)]), isNull);
    expect(memeConfidence([tag('kind', 1.1)]), isNull);
    expect(memeConfidence(null), isNull);
  });
  test('tiny pink flowers count less than a central pink patch', () {
    expect(subjectColor('粉色生物'), SubjectColor.pink);
    expect(subjectColor('黄色的动物'), SubjectColor.yellow);
    expect(subjectColor('粉色天空'), isNull);
    final pixels = Uint8List.fromList([
      for (var i = 0; i < 100; i++) ...[35, 120, 165, 255],
    ]);
    void pink(int i) => pixels.setRange(4 * i, 4 * i + 4, [243, 161, 180, 255]);
    pink(0);
    pink(1);
    expect(colorCoverage(pixels, 10, 10, SubjectColor.pink), lessThan(.025));
    for (var x = 3; x < 7; x++) {
      for (var y = 3; y < 7; y++) {
        pink(y * 10 + x);
      }
    }
    expect(colorCoverage(pixels, 10, 10, SubjectColor.pink), greaterThan(.12));
    expect(colorCoverage(pixels, 10, 10, SubjectColor.yellow), 0);
  });
}
