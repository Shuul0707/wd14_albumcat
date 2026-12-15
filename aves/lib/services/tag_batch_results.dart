/// Match by ID before saving anything. Ambiguous rows cannot safely supply tags.
List<Map> matchTagResults(Iterable<int> requested, List<dynamic> results) {
  final rows = <String, Map?>{for (final id in requested) '$id': null};
  for (final row in results) {
    if (row is! Map) continue;
    final id = '${row['id']}';
    if (!rows.containsKey(id)) continue;
    rows[id] = rows[id] == null ? row : {'id': id, 'ok': false, 'error': '电脑端返回了重复的图片编号'};
  }
  return [
    for (final entry in rows.entries)
      entry.value ?? {'id': entry.key, 'ok': false, 'error': '电脑端没有返回这张图片的结果'},
  ];
}
