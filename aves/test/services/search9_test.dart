import 'package:aves/model/app/permissions.dart';
import 'package:aves/model/app_tags.dart';
import 'package:aves/model/filters/covered/tag.dart';
import 'package:aves/model/filters/query.dart';
import 'package:aves/model/settings/settings.dart';
import 'package:aves/model/source/collection_lens.dart';
import 'package:aves/model/source/media_store_source.dart';
import 'package:aves/widgets/search/collection_search_delegate.dart';
import 'package:aves/widgets/search/semantic_results.dart';
import 'package:aves/services/palette_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';

import '../common.dart';
import '../fake/media_store_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setUpAllServices);
  setUp(setUpServices);
  tearDownAll(tearDownAllServices);
  test('partial gallery access is readable, denial is not', () {
    expect(Permissions.canReadSelection([PermissionStatus.limited]), isTrue);
    expect(Permissions.canReadSelection([PermissionStatus.denied]), isFalse);
    expect(Permissions.canReadSelection([]), isFalse);
  });
  test('palette ranking excludes minor accents', () {
    expect(paletteVisible(.088, 4, false), isFalse);
    expect(paletteVisible(.11375, 2, false), isTrue);
    expect(paletteVisible(.14, 2, true), isFalse);
    expect(paletteVisible(.14, 1, true), isTrue);
    expect(palettePixel(255, 180, 210), PaletteColor.pink);
    expect(palettePixel(255, 225, 0), PaletteColor.yellow);
  });
  final photo = FakeMediaStoreService.newImage('/storage/emulated/0/Pictures/test', 'photo', id: 1, contentId: 1);
  testWidgets('tag and query suggestions open scoped results offline', (tester) async {
    await appTags.setTagsById({
      1: {'猫', '截图'},
      2: {'猫'},
    });
    final source = MediaStoreSource();
    final lens = CollectionLens(source: source, fixedSelection: [photo], fixedSort: true, listenToSource: false);
    addTearDown(lens.dispose);
    final delegate = CollectionSearchDelegate(searchFieldLabel: '搜索', searchFieldStyle: const TextStyle(), source: source, parentCollection: lens);
    addTearDown(delegate.dispose);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final context = tester.element(find.byType(Scaffold));
    SemanticResults page() => delegate.buildResults(context) as SemanticResults;
    expect(delegate.query, isEmpty);
    for (final color in ['黄色', '粉色']) {
      expect(delegate.prepareSuggestion(QueryFilter(color, settings.avesLocale.calendar)), isTrue);
      expect(page().text, color);
      expect(lens.filters, isEmpty);
    }
    expect(delegate.prepareSuggestion(TagFilter('猫')), isTrue);
    expect(page().exactTag, isTrue);
    expect((await page().load()).hits.single.entry.id, 1);
    expect(delegate.prepareSuggestion(TagFilter('截图')), isTrue);
    expect(page().exactTag, isFalse);
    expect((await page().load()).hits.single.entry.id, 1);
    expect(delegate.prepareSuggestion(QueryFilter('截图', settings.avesLocale.calendar)), isTrue);
    expect((await page().load()).hits.single.entry.id, 1);
    expect(delegate.prepareSuggestion(TagFilter('小猫')), isTrue);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: page())));
    await tester.pumpAndSettle();
    expect(find.textContaining('当前范围内没有标签'), findsOneWidget);
  });
}
