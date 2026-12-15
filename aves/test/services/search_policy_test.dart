import 'package:aves/model/app_tags.dart';
import 'package:aves/model/entry/entry.dart';
import 'package:aves/services/search_policy.dart';
import 'package:aves/services/semantic_search_service.dart';
import 'package:flutter_test/flutter_test.dart';
import '../common.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setUpAllServices);
  tearDownAll(tearDownAllServices);
  test('only exact single categories are returned, even offline', () async {
    await setUpServices();
    final entries = List.generate(6, (i) => AvesEntry(
      id: i + 1, uri: 'content://media/external/images/media/${i+1}', path: null,
      contentId: i + 1, pageId: null, sourceMimeType: 'image/jpeg',
      width: 640, height: 480, sourceRotationDegrees: 0, sizeBytes: 100,
      sourceTitle: null, dateAddedSecs: null, dateModifiedMillis: null,
      sourceDateTakenMillis: null, durationMillis: null, trashed: false, origin: 0,
    ));
    await appTags.setTagsById({1:{'截图','蓝色'},2:{'照片'},3:{'插画'},4:{'梗图'},5:{'截图','照片'}});
    for (final pair in {'截图':1,'截屏':1,'照片':2,'插画':3,'梗图':4}.entries) {
      final result = await SemanticSearchService.searchHybrid(pair.key, server:'', token:'', entries:entries);
      expect(result.compared,4);
      expect(result.hits.single.entry.id,pair.value);
    }
    expect(pictureKind('黄色生物截图'),isNull);
  });
  test('flat scores never fill a 22-image grid', () {
    final scores = {for (var i=0;i<22;i++) i:.32};
    expect(visualCandidates(scores,.15),isEmpty);
    scores[3]=.405;
    expect(visualCandidates(scores,.15),{3});
  });
}
