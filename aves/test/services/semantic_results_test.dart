import 'dart:typed_data';
import 'package:aves/model/entry/entry.dart';
import 'package:aves/services/common/services.dart';
import 'package:aves/services/media/media_fetch_service.dart';
import 'package:aves/services/hybrid_ranking.dart';
import 'package:aves/services/semantic_search_service.dart';
import 'package:aves/widgets/search/semantic_results.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fake/media_fetch_service.dart';

class _Media extends FakeMediaFetchService {
  @override
  Future<T>? resumeLoading<T>(Object taskKey) => null;
}

void main() {
  // The search route does not supply a Scaffold. Adding one here hides InkWell failures.
  testWidgets('ranked items render without a parent Material or date sections', (tester) async {
    getIt.registerSingleton<MediaFetchService>(_Media());
    addTearDown(() => getIt.reset());
    final entry = AvesEntry(
      id: 1, uri: 'content://media/external/images/media/1', path: null,
      contentId: 1, pageId: null, sourceMimeType: 'image/jpeg',
      width: 640, height: 480, sourceRotationDegrees: 0, sizeBytes: 100,
      sourceTitle: null, dateAddedSecs: null, dateModifiedMillis: null,
      sourceDateTakenMillis: null, durationMillis: null, trashed: false, origin: 0,
    );
    await tester.pumpWidget(MaterialApp(home: SemanticResults(
      text: '黄色生物',
      load: () async => HybridResult(const ParsedQuery(text: '黄色生物'), [HybridHit(entry, .4)], compared: 22),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('已比对 22 张'), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });
  testWidgets('query failure remains visible and retry distinguishes a missing index', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(MaterialApp(home: SemanticResults(
      text: '黄色生物',
      load: () async {
        if (++attempts == 1) throw Exception('连接超时');
        return HybridResult(ParsedQuery(text: '黄色生物', vector: Float32List(512)), []);
      },
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('连接超时'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(find.textContaining('0 张可比对'), findsOneWidget);
    expect(attempts, 2);
  });
}
