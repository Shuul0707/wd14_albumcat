import 'package:aves/services/palette_search.dart';
import 'package:aves/services/foreground_color.dart';

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:aves/model/entry/entry.dart';
import 'package:aves/services/ai_tagging_service.dart';

import 'package:aves/services/color_policy.dart';
export 'package:aves/services/color_policy.dart';

typedef ColorReading = ({double spatial, double foreground, int rank, Uint8List? signature});

Future<ColorReading?> _measure(AvesEntry entry, SubjectColor? color, PaletteColor? palette) async {
  try {
    final bytes = await AiTaggingService.colorThumbnail(entry);
    if (bytes == null) return null;
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 40, targetHeight: 40);
    try {
      final image = (await codec.getNextFrame()).image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
        if (data == null) return null;
        final rgba = Uint8List.sublistView(data);
        final signature = colorSignature(rgba);
        if (palette != null) {
          final reading = measurePalette(rgba, palette);
          return (spatial: reading.fraction, foreground: reading.fraction, rank: reading.rank, signature: signature);
        }
        if (color == null) return null;
        return (
          spatial: subjectEvidence(rgba, image.width, image.height, color),
          foreground: foregroundColor(rgba, image.width, image.height, color),
          rank: 0,
          signature: signature,
        );
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  } catch (_) {
    // An unavailable thumbnail should not erase an existing semantic hit.
    return null;
  }
}

Future<Map<int, ColorReading>> measureColors(List<AvesEntry> entries, SubjectColor? color, {PaletteColor? palette}) async {
  final result = <int, ColorReading>{};
  var next = 0;
  Future<void> worker() async {
    while (next < entries.length) {
      final entry = entries[next++];
      final value = await _measure(entry, color, palette).timeout(const Duration(seconds: 3), onTimeout: () => null);
      if (value != null) result[entry.id] = value;
    }
  }

  await Future.wait(List.generate(4, (_) => worker()));
  return result;
}
