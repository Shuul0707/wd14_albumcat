import 'dart:typed_data';

import 'package:aves/services/foreground_color.dart';
import 'package:aves/services/color_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const pink = [241, 150, 166, 255], darkYellow = [106, 100, 51, 255], water = [35, 68, 91, 255], wood = [193, 139, 81, 255];
  Uint8List patch(List<int> center, List<int> background) => Uint8List.fromList([for (int i = 0; i < 1600; i++) ...(i % 40 >= 12 && i % 40 < 28 && i ~/ 40 >= 9 && i ~/ 40 < 28 ? center : background)]);
  double score(Uint8List img, SubjectColor c) => boundColorScore(foregroundColor(img, 40, 40, c), .39, .38, subjectEvidence(img, 40, 40, c));

  test('shadow yellow survives while wood and warm neutral highlights fail', () {
    expect(pixelColor(106, 100, 51), SubjectColor.yellow);
    expect(pixelColor(193, 139, 81), isNull);
    expect(pixelColor(255, 247, 232), isNull);
    expect(score(patch(darkYellow, water), SubjectColor.yellow), greaterThan(strictColor));
  });
  test('pink subject on wood or yellow background stays pink', () {
    for (final background in [wood, darkYellow]) {
      final img = patch(pink, background);
      expect(score(img, SubjectColor.pink), greaterThan(strictColor));
      expect(score(img, SubjectColor.yellow), lessThan(balancedColor));
    }
  });
  test('flat color does not imply a character', () {
    expect(score(patch(darkYellow, darkYellow), SubjectColor.yellow), 0);
    expect(foregroundColor(Uint8List(0), 40, 40, SubjectColor.yellow), 0);
    expect(boundColorScore(.85, .25, .29, .6), lessThan(balancedColor));
  });
  test('missing auxiliary encoding still uses the primary query', () {
    expect(boundColorScore(.2, .4, null, .2), greaterThan(strictColor));
    expect(boundColorScore(0, .4, .4, .5), 0);
  });
  test('similar thumbnail signature allows compression noise but rejects different subjects', () {
    final a = colorSignature(patch(pink, water));
    final b = colorSignature(patch([242, 152, 164, 255], water));
    expect(nearCopy(a, b), isTrue);
    expect(nearCopy(a, colorSignature(patch(darkYellow, water))), isFalse);
  });
}
