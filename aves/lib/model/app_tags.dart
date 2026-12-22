import 'package:aves/services/search_policy.dart';
import 'package:synchronized/synchronized.dart';
import 'package:aves/services/common/services.dart';
import 'package:flutter/foundation.dart';

final AppTags appTags = AppTags._private();

/// Tags the app derives by itself - typically from an AI tagger - kept
/// deliberately *out* of the media files.
///
/// Aves has no tag store of its own: [AvesEntry.fileTags] is parsed from the
/// file's `dc:subject`, and the tag editor writes any change straight back into
/// the file (see `metadata_edition.dart`). That is exactly what this class
/// avoids. App tags live in their own DB table, are unioned in for display and
/// filtering, and are never part of what gets written back - so tagging a photo
/// leaves its bytes, its mtime and its inode untouched.
class AppTags with ChangeNotifier {
  /// the separator Aves itself uses for `dc:subject`
  static const separator = ';';

  Map<int, Set<String>> _byEntry = {};
  final _memeScores = <int, double>{};
  final _manual = <int, String>{};
  final _lock = Lock();
  String? manualKind(int id) => _manual[id];
  Set<String> aiKinds(int id) => (_byEntry[id] ?? const <String>{}).intersection(pictureKinds);
  double? memeScore(int id) => _manual.containsKey(id) ? null : _memeScores[id];

  /// bumped on every change, so an [AvesEntry] can tell whether the tags it
  /// cached are still valid without having to listen to this store
  int _generation = 0;

  int get generation => _generation;

  new _private() {
    if (kFlutterMemoryAllocationsEnabled) ChangeNotifier.maybeDispatchObjectCreation(this);
  }

  Future<void> init() async {
    _memeScores.clear();
    _manual.clear();
    _byEntry = (await localMediaDb.loadAppTags(memeScores: _memeScores, manualKinds: _manual)).map((id, tags) => MapEntry(id, tags.split(separator).where((v) => v.isNotEmpty).toSet()));
    _manual.removeWhere((_, kind) => !pictureKinds.contains(kind));
    _generation++;
  }

  int get entryCount => _byEntry.length;

  /// every tag in the store, for the tag filter grid
  Set<String> get allTags => Set.unmodifiable(_byEntry.keys.expand(tagsOf).toSet());

  Set<String> tagsOf(int entryId) {
    final tags = _byEntry[entryId] ?? const <String>{};
    final kind = _manual[entryId];
    return kind == null ? tags : {...tags.difference(pictureKinds), kind};
  }

  // Keep raw model output so unlocking immediately restores the latest result.
  Future<void> setManualKind(int id, String? kind) => _lock.synchronized(() async {
    if (id <= 0 || (kind != null && !pictureKinds.contains(kind))) throw ArgumentError('分类或图片无效');
    if (kind == _manual[id]) return;
    final raw = _byEntry[id] ?? const <String>{};
    if (kind == null && raw.isEmpty) {
      await localMediaDb.removeAppTags({id});
      _byEntry.remove(id);
    } else {
      await localMediaDb.saveAppTags({id: (raw.toList()..sort()).join(separator)}, memeScores: _memeScores, manualKinds: {if (kind != null) id: kind});
      _byEntry[id] = raw;
    }
    if (kind == null) {
      _manual.remove(id);
    } else {
      _manual[id] = kind;
    }
    _generation++;
    notifyListeners();
  });

  bool anyOf(int entryId) => _manual.containsKey(entryId) || (_byEntry[entryId]?.isNotEmpty ?? false);

  Future<void> setTags(int entryId, Set<String> tags) => setTagsById({entryId: tags});

  Future<void> addTags(int entryId, Set<String> tags) => addTagsById({entryId: tags});

  /// Batch variant, used by the tagger so a whole run commits as few times as
  /// possible. An empty set removes the row.
  Future<void> setTagsById(Map<int, Set<String>> tagsById, {Map<int, double>? memeScores}) => _lock.synchronized(() async {
    final toSave = <int, String>{};
    final toRemove = <int>{};
    tagsById.forEach((id, tags) {
      final cleaned = tags.where((v) => v.isNotEmpty).toSet();
      final score = memeScores == null ? _memeScores[id] : memeScores[id];
      if (score != null && cleaned.contains('梗图')) {
        _memeScores[id] = score;
      } else {
        _memeScores.remove(id);
      }
      if (cleaned.isEmpty && !_manual.containsKey(id)) {
        if (_byEntry.remove(id) != null) {
          toRemove.add(id);
        }
      } else {
        _byEntry[id] = cleaned;
        toSave[id] = (cleaned.toList()..sort()).join(separator);
      }
    });
    if (toSave.isEmpty && toRemove.isEmpty) return;

    if (toSave.isNotEmpty) {
      await localMediaDb.saveAppTags(
        toSave,
        manualKinds: _manual,
        memeScores: {
          for (final id in toSave.keys)
            if (_memeScores.containsKey(id)) id: _memeScores[id]!,
        },
      );
    }
    if (toRemove.isNotEmpty) {
      await localMediaDb.removeAppTags(toRemove);
    }

    _generation++;
    notifyListeners();
  });

  Future<void> addTagsById(Map<int, Set<String>> tagsById) => setTagsById(tagsById.map((id, tags) => MapEntry(id, {...?_byEntry[id], ...tags})));

  Future<void> removeEntries(Iterable<int> entryIds) => removeIds(entryIds.toSet());

  Future<void> removeIds(Set<int> entryIds) => _lock.synchronized(() async {
    final removed = entryIds.where(_byEntry.containsKey).toSet();
    if (removed.isEmpty) return;

    await localMediaDb.removeAppTags(removed);
    removed.forEach(_byEntry.remove);
    removed.forEach(_memeScores.remove);
    removed.forEach(_manual.remove);

    _generation++;
    notifyListeners();
  });

  Future<void> clear() => _lock.synchronized(() async {
    await localMediaDb.clearAppTags();
    _byEntry.clear();
    _manual.clear();
    _memeScores.clear();

    _generation++;
    notifyListeners();
  });
}
