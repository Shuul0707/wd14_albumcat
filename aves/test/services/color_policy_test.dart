import 'dart:typed_data';

import 'package:aves/services/color_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pink = [245, 155, 190, 255], blue = [35, 105, 190, 255], yellow = [245, 209, 36, 255];
  Uint8List scene(List<int> Function(int x, int y) sample) => Uint8List.fromList([for (var i = 0; i < 1600; i++) ...sample(i % 40, i ~/ 40)]);
  double score(Uint8List data) => subjectEvidence(data, 40, 40, SubjectColor.pink);

  test('only a named subject enables spatial and semantic checks', () {
    expect(wantsSubject('粉 色'), isFalse);
    expect(wantsSubject('黄色的动物'), isTrue);
    expect(wantsSubject('粉红色角色'), isTrue);
    expect(wantsSubject('粉色背景'), isFalse);
    expect(subjectPrompt('粉色角色'), isNot(subjectPrompt('粉色生物')));
  });
  test('reverse foreground and background without rewarding a pink backdrop', () {
    bool center(int x, int y) => x >= 12 && x < 28 && y >= 12 && y < 28;
    final a = scene((x, y) => center(x, y) ? pink : blue);
    final b = scene((x, y) => center(x, y) ? blue : pink);
    expect(score(a), greaterThan(strictColor));
    expect(score(b), lessThan(balancedColor));
    expect(colorCoverage(b, 40, 40, SubjectColor.pink), greaterThan(.5));
    expect(score(scene((x, y) => pink)), lessThan(balancedColor));
  });
  test('disconnected specks lose to a compact off-center patch', () {
    expect(score(scene((x, y) => x % 3 == 0 && y % 3 == 0 ? pink : blue)), lessThan(colorFloor));
    expect(score(scene((x, y) => x >= 2 && x < 14 && y >= 12 && y < 24 ? pink : blue)), greaterThan(balancedColor));
  });
  test('yellow does not score as pink and transparent pixels are ignored', () {
    final image = scene((x, y) => x >= 12 && x < 28 && y >= 12 && y < 28 ? yellow : [245, 155, 190, 0]);
    expect(score(image), 0);
    expect(subjectEvidence(image, 40, 40, SubjectColor.yellow), greaterThan(strictColor));
    expect(score(Uint8List(0)), 0);
  });
  test('additional cue is optional and can reorder near ties', () {
    expect(subjectRank(.35, .2, null), colorRank(.35, .2));
    expect(subjectRank(.35, .2, .42), greaterThan(subjectRank(.36, .2, .26)));
  });
}
