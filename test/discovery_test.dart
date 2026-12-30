import 'package:dremio/discovery.dart';
import 'package:dremio/store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a tiny sample cannot win Featured, even with a perfect rating', () {
    expect(featuredAudience(37, 1), isFalse);
    expect(featuredAudience(null, 0), isFalse);
    expect(featuredAudience(null, .7), isTrue);
    expect(featuredAudience(audienceVotes({'imdbVotes': '50,000'}), 0), isTrue);
    expect(ratingLift(10, 37, 1), lessThan(ratingLift(8, 50000, 0)));
  });

  test('Comedy and Action share one Cliff Booth, but sequels and remakes stay eligible', () {
    final used = <String>{};
    final cliff = <String, dynamic>{'id': 'tt1', 'type': 'movie', 'name': 'Cliff Booth', 'year': '2026'};
    final comedy = distinctPicks([cliff, {'id': 'a', 'name': 'Harry Potter and the Goblet of Fire'}], used).toList();
    final action = distinctPicks([
      cliff,
      {...cliff, 'id': 'alias', 'name': ' CLIFF  BOOTH '},
      {...cliff, 'id': 'remake', 'year': '2040'},
      {'id': 'b', 'name': 'Harry Potter and the Deathly Hallows: Part 1'},
    ], used);
    expect(comedy.map((m) => m['id']), ['tt1', 'a']);
    expect(action.map((m) => m['id']), ['remake', 'b']);
  });

  test('five overlapping shelves skip duplicate releases and scan beyond the cap', () {
    final used = <String>{};
    reserveTitle(used, {'id': 'hero', 'name': 'Harry Potter and the Goblet of Fire'});
    final pool = <Meta>[
      {'id': 'hero', 'name': 'Localized name'},
      {'id': 'alias', 'name': 'Harry Potter and the Goblet of Fire'},
      for (var i = 0; i < 100; i++) {'id': 'id-$i', 'name': 'Film #$i'},
    ];
    final rows = List.generate(5, (_) => distinctPicks(pool, used).take(20).toList());
    expect(rows.every((row) => row.length == 20), isTrue);
    expect(rows.expand((row) => row).map((m) => m['id']).toSet(),
        {for (var i = 0; i < 100; i++) 'id-$i'});
  });
}
