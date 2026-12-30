import 'dart:math';

/// Shuffle the full eligible collection once per local calendar day.
List<T> dailyCinemaShelf<T>(Iterable<T> items, {DateTime? now, int limit = 20}) {
  final date = now ?? DateTime.now();
  final day = date.year * 10000 + date.month * 100 + date.day;
  final shuffled = items.toList()..shuffle(Random(day * 10007 + 9601));
  return shuffled.take(limit).toList();
}
