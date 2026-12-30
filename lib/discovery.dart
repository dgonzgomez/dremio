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

// Catalog IDs can differ. Keep subtitles and sequel numbers in the fallback.
final _spaces = RegExp(r'\s+');
final _year = RegExp(r'^\d{4}');
String releaseKey(Meta m) {
  final name = str(m, 'name').trim().toLowerCase().replaceAll(_spaces, ' ');
  final year = _year.stringMatch(str(m, 'releaseInfo')) ?? _year.stringMatch(str(m, 'year')) ?? '';
  final type = str(m, 'type');
  return name.isEmpty ? '' : 'title:$type:$year:$name';
}

void reserveTitle(Set<String> used, Meta m) {
  used.add(str(m, 'id'));
  final key = releaseKey(m);
  if (key.isNotEmpty) used.add(key);
}

/// Only displayed picks consume a slot. Keep scanning past skipped titles.
Iterable<Meta> distinctPicks(Iterable<Meta> items, Set<String> used) sync* {
  for (final m in items) {
    final id = str(m, 'id');
    if (id.isEmpty || used.contains(id)) continue;
    final key = releaseKey(m);
    if (key.isNotEmpty && !used.add(key)) continue;
    used.add(id);
    yield m;
  }
}
