import 'package:aves/model/app_tags.dart';
import 'package:aves/services/semantic_search_service.dart';
import 'package:aves/widgets/dialogs/manual_kind.dart';
import 'package:aves/widgets/search/semantic_results.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../common.dart';
import '../fake/media_store_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setUpAllServices);
  setUp(() async {
    await setUpServices();
    await appTags.clear();
  });
  tearDownAll(tearDownAllServices);
  test('manual kind survives AI reruns and reload, reset reveals latest prediction', () async {
    await appTags.setTags(1, {'插画', '猫'});
    await appTags.setManualKind(1, '照片');
    expect(appTags.tagsOf(1), {'照片', '猫'});
    await appTags.setTagsById(
      {
        1: {'梗图', '白猫'},
      },
      memeScores: {1: .82},
    );
    await appTags.init();
    expect(appTags.tagsOf(1), {'照片', '白猫'});
    expect(appTags.allTags, {'照片', '白猫'});
    expect(appTags.memeScore(1), isNull);
    await appTags.setManualKind(1, null);
    await appTags.init();
    expect(appTags.tagsOf(1), {'梗图', '白猫'});
    expect(appTags.memeScore(1), .82);
  });
  test('manual-only rows can be released or deleted', () async {
    await appTags.setManualKind(1, '截图');
    await appTags.init();
    expect(appTags.tagsOf(1), {'截图'});
    await appTags.setManualKind(1, null);
    expect(appTags.entryCount, 0);
    await appTags.setManualKind(1, '照片');
    await appTags.removeIds({1});
    await appTags.init();
    expect(appTags.manualKind(1), isNull);
    await expectLater(appTags.setManualKind(1, '猫'), throwsArgumentError);
  });
  test('strict meme search includes manual decisions without fake scores', () async {
    final photo = FakeMediaStoreService.newImage('/storage/emulated/0/Pictures/test', 'photo', id: 1, contentId: 1);
    await Future.wait([
      appTags.setManualKind(1, '梗图'),
      appTags.setTags(1, {'插画'}),
    ]);
    final result = await SemanticSearchService.searchHybrid('梗图', server: '', token: '', entries: [photo]);
    expect(visibleHits(result, MatchMode.precise).single.memeScore, isNull);
    expect((await SemanticSearchService.searchHybrid('插画', server: '', token: '', entries: [photo])).hits, isEmpty);
  });
  testWidgets('details lets user cancel, change and restore classification', (tester) async {
    await appTags.setTags(1, {'插画', '猫'});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: PictureKindTile(id: 1))));
    Future<void> tap(String label) async {
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await tap('修改分类');
    await tap('取消');
    expect(appTags.manualKind(1), isNull);
    await tap('修改分类');
    await tap('梗图');
    expect(find.text('手动分类 · 梗图'), findsOneWidget);
    await tap('修改分类');
    await tap('恢复 AI 分类');
    expect(find.text('AI 分类 · 插画'), findsOneWidget);
  });
}
