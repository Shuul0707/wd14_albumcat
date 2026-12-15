import 'package:aves/services/tag_batch_results.dart';
import 'package:test/test.dart';

void main() {
  test('matches shuffled string and numeric IDs, ignores unrelated rows', () {
    final rows = matchTagResults([3, 2], [
      null,
      {'id': 9},
      {'id': '2', 'ok': true},
      {'id': 3, 'ok': true},
    ]);
    expect(rows.map((row) => row['id']), [3, '2']);
  });

  test('missing results are explicit failures and preserve other errors', () {
    final rows = matchTagResults([1, 2], [
      {'id': '2', 'ok': false, 'error': 'offline'},
    ]);
    expect(rows.first['ok'], isFalse);
    expect(rows.last['error'], 'offline');
  });

  test('duplicate IDs cannot overwrite tags even on a third occurrence', () {
    final rows = matchTagResults([7], [
      for (final id in [7, '7', 7]) {'id': id, 'ok': true, 'flat': ['wrong']},
    ]);
    expect(rows.single['ok'], isFalse);
    expect(rows.single.containsKey('flat'), isFalse);
  });
}
