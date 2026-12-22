import 'dart:io';
import 'dart:convert';

import 'package:aves/services/palette_search.dart';
import 'package:aves/services/foreground_color.dart';
import 'package:aves/services/color_policy.dart';

Future<void> main(List<String> args) async {
  final rows = (jsonDecode(await File(args.first).readAsString())['pixels'] as List).cast<String>().map(base64Decode).toList();
  for (final (i, b) in rows.indexed) {
    final old = colorCoverage(b, 40, 40, SubjectColor.yellow);
    final m = measurePalette(b, PaletteColor.yellow);
    print('$i $old $m ${paletteVisible(m.fraction, m.rank, false)}');
  }
  print('near copy 0/4: ${nearCopy(colorSignature(rows[0]), colorSignature(rows[4]))}');
}
