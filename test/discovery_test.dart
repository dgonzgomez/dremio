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

  test('five overlapping shelves keep one Potter and scan beyond the cap', () {
    final used = <String>{};
    reserveTitle(used, {'id': 'hero', 'name': 'Harry Potter and the Goblet of Fire'});
    final pool = <Meta>[
      {'id': 'hero', 'name': 'Localized name'},
      {'id': 'sequel', 'name': 'Harry Potter and the Deathly Hallows: Part 1'},
      for (var i = 0; i < 100; i++) {'id': 'id-$i', 'name': 'Film #$i'},
    ];
    final rows = List.generate(5, (_) => distinctPicks(pool, used).take(20).toList());
    expect(rows.every((row) => row.length == 20), isTrue);
    expect(rows.expand((row) => row).map((m) => m['id']).toSet(),
        {for (var i = 0; i < 100; i++) 'id-$i'});
  });
}
