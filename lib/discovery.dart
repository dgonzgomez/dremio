import 'store.dart';

// A missing count is different from a confirmed small audience. Catalogs
// without counts need a top-half placement in popular, trending or weekly.
int? audienceVotes(Meta m) {
  for (final key in ['imdbVotes', 'imdb_votes', 'numVotes', 'vote_count', 'votes']) {
    final count = int.tryParse(str(m, key).replaceAll(',', ''));
    if (count != null && count >= 0) return count;
  }
  return null;
}

bool featuredAudience(int? votes, double popularity) =>
    votes == null ? popularity >= .5 : votes >= 5000;

double ratingLift(double rating, int? votes, double popularity) {
  final confidence = votes == null ? .2 + .6 * popularity : votes / (votes + 5000);
  return (rating - 7) * confidence;
}

// Prefer conservative series stems over matching arbitrary shared first words.
final _series = RegExp(r'^(harry potter|fantastic beasts|star wars|the lord of the rings|the hobbit|mission: impossible|pirates of the caribbean|the hunger games|jurassic (?:park|world)|spider-man|the fast and the furious|fast & furious)(?:\b|$)');
final _sequel = RegExp(r' (?:part |chapter )?(?:[2-9]|10|ii|iii|iv|v|vi|vii|viii|ix|x)$');
String seriesKey(Meta m) {
  final name = str(m, 'name').trim().toLowerCase();
  final stem = _series.firstMatch(name)?.group(1) ?? name.split(': ').first.replaceFirst(_sequel, '');
  return stem.isEmpty ? '' : 'series:$stem';
}

void reserveTitle(Set<String> used, Meta m) {
  used.add(str(m, 'id'));
  final key = seriesKey(m);
  if (key.isNotEmpty) used.add(key);
}

/// Only displayed picks consume a slot. Keep scanning past skipped titles.
Iterable<Meta> distinctPicks(Iterable<Meta> items, Set<String> used) sync* {
  for (final m in items) {
    final id = str(m, 'id');
    if (id.isEmpty || used.contains(id)) continue;
    final key = seriesKey(m);
    if (key.isNotEmpty && !used.add(key)) continue;
    used.add(id);
    yield m;
  }
}
