/// Compare dialogue to the file's own timed captions. Require several unique
/// lines to agree. Never guess from a single phrase or repeated dialogue.
class SubtitleMatch {
  final _primary = <String, int>{}, _reference = <String, int>{};
  final _duplicates = <String>{};

  int? add(String line, int timeMs, {required bool reference}) {
    final key = line
        .toLowerCase()
        .replaceAll(RegExp(r'<[^>]*>|\[[^\]]*\]'), '')
        .replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
    if (key.length < 6 || _duplicates.contains(key)) return null;
    final target = reference ? _reference : _primary;
    if (target.containsKey(key) && target[key] != timeMs) {
      _duplicates.add(key);
      return null;
    }
    target[key] = timeMs;
    final offsets = <int>[
      for (final entry in _primary.entries)
        if (_reference.containsKey(entry.key) &&
            !_duplicates.contains(entry.key))
          _reference[entry.key]! - entry.value,
    ]..sort();
    if (offsets.length < 3) return null;
    final middle = offsets[offsets.length ~/ 2];
    final close = offsets.where((x) => (x - middle).abs() <= 200).length;
    if (middle.abs() > 30000 || close < 3 || close * 4 < offsets.length * 3) {
      return null;
    }
    return middle;
  }
}
