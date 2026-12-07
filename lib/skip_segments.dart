import 'dart:convert';

import 'package:http/http.dart' as http;

import 'net.dart';
import 'store.dart';

/// Parts of a video the player offers to skip: intros and recaps get "Skip Intro", credits bring up the next episode.
enum SegmentKind { intro, recap, credits }

class Segment {
  const Segment(this.kind, this.start, [this.end]);
  final SegmentKind kind;
  final Duration start;

  /// Null means it runs to the end of the video.
  final Duration? end;

  Duration endIn(Duration length) => end ?? length;
  bool contains(Duration t, Duration length) => t >= start && t < endIn(length);

  String get label => switch (kind) {
    SegmentKind.intro => 'Intro',
    SegmentKind.recap => 'Recap',
    SegmentKind.credits => 'Credits',
  };

  Map<String, dynamic> toJson() => {'k': kind.name, 's': start.inMilliseconds, if (end != null) 'e': end!.inMilliseconds};

  static Segment? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = SegmentKind.values.where((k) => k.name == json['k']).firstOrNull;
    final start = json['s'], end = json['e'];
    if (kind == null || start is! int) return null;
    return Segment(kind, Duration(milliseconds: start), end is int ? Duration(milliseconds: end) : null);
  }

  @override
  bool operator ==(Object other) => other is Segment && other.kind == kind && other.start == start && other.end == end;
  @override
  int get hashCode => Object.hash(kind, start, end);
}

/// `tt0903747` for a movie, `tt0903747:1:2` for season 1 episode 2.
({String imdb, int? season, int? episode})? parseVideoId(String video) {
  final m = RegExp(r'^(tt\d{7,8})(?::(\d+):(\d+))?$').firstMatch(video);
  if (m == null) return null;
  return (imdb: m.group(1)!, season: int.tryParse(m.group(2) ?? ''), episode: int.tryParse(m.group(3) ?? ''));
}

/// Reads a TheIntroDB `/media` body. Times are milliseconds; 0 or a missing end means "no segment".
List<Segment> segmentsFromIntroDb(Object? body) {
  if (body is! Map) return const [];
  final out = <Segment>[];
  for (final (key, kind) in [('intro', SegmentKind.intro), ('recap', SegmentKind.recap), ('credits', SegmentKind.credits)]) {
    final list = body[key];
    if (list is! List) continue;
    for (final item in list.whereType<Map>()) {
      final start = (item['start_ms'] as num?)?.toInt(), end = (item['end_ms'] as num?)?.toInt();
      if (kind == SegmentKind.credits) {
        if (start == null || start <= 0 || end == 0) continue;
        if (end != null && end - start < 5000) continue;
        out.add(Segment(kind, Duration(milliseconds: start), end == null ? null : Duration(milliseconds: end)));
      } else {
        // An intro's start may be null when it opens the video.
        final from = start ?? 0;
        if (end == null || end <= 0 || end - from < 5000) continue;
        out.add(Segment(kind, Duration(milliseconds: from), Duration(milliseconds: end)));
      }
    }
  }
  return out..sort((a, b) => a.start.compareTo(b.start));
}

final _introChapter = RegExp(r'^(intro|opening|op|opening (credits|titles?|theme)|title sequence|main titles?|theme song)\b|\bintro\b');
final _recapChapter = RegExp(r'^(recap|previously)');
final _creditsChapter = RegExp(r'\b(credits|ending|outro|ed|end titles?)\b');

/// Many releases (especially anime and web rips) name their chapters; those match the file exactly.
List<Segment> segmentsFromChapters(List<({String title, Duration time})> chapters, Duration length) {
  if (length <= Duration.zero) return const [];
  final out = <Segment>[];
  for (var i = 0; i < chapters.length; i++) {
    final title = chapters[i].title.trim().toLowerCase(), start = chapters[i].time;
    final end = i + 1 < chapters.length ? chapters[i + 1].time : length;
    if (end <= start) continue;
    if (_creditsChapter.hasMatch(title) && !title.contains('opening') && start >= length * .5) {
      out.add(Segment(SegmentKind.credits, start, i + 1 < chapters.length ? end : null));
    } else if (_recapChapter.hasMatch(title) && end - start <= const Duration(minutes: 20)) {
      out.add(Segment(SegmentKind.recap, start, end));
    } else if (_introChapter.hasMatch(title) && end - start <= const Duration(minutes: 5) && start < length * .5) {
      out.add(Segment(SegmentKind.intro, start, end));
    }
  }
  return out;
}

/// Where the end credits begin: the first credits segment in the second half, or [fallback] before the end.
Duration creditsStart(List<Segment> segments, Duration length) {
  for (final s in segments) {
    if (s.kind == SegmentKind.credits && s.start >= length * .5) return s.start;
  }
  final tail = length * .015;
  return length - (tail > const Duration(seconds: 30) ? tail : const Duration(seconds: 30));
}

bool _aired(Map v, DateTime now) {
  final r = DateTime.tryParse('${v['released'] ?? v['firstAired'] ?? ''}');
  return r == null || !r.isAfter(now);
}

/// The aired episode after [current] in a series' `videos`. Specials (season 0) only follow other specials.
Map? nextEpisode(Object? videos, String current, {DateTime? now}) {
  if (videos is! List) return null;
  final today = now ?? DateTime.now();
  int n(Map v, String k) => (v[k] as num?)?.toInt() ?? int.tryParse('${v[k]}') ?? 0;
  final all = videos.whereType<Map>().where((v) => '${v['id'] ?? ''}'.isNotEmpty).toList();
  final here = all.where((v) => '${v['id']}' == current).firstOrNull;
  if (here == null) return null;
  final special = n(here, 'season') == 0;
  final list = all.where((v) => (n(v, 'season') == 0) == special).toList()
    ..sort((a, b) {
      final s = n(a, 'season').compareTo(n(b, 'season'));
      return s != 0 ? s : n(a, 'episode').compareTo(n(b, 'episode'));
    });
  final at = list.indexOf(here);
  if (at < 0 || at + 1 >= list.length) return null;
  final next = list[at + 1];
  return _aired(next, today) ? next : null;
}

const _fresh = Duration(days: 14), _retry = Duration(days: 2);

/// Community timestamps from TheIntroDB (no key needed), cached per video.
Future<List<Segment>> introDbSegments(String video) async {
  final id = parseVideoId(video);
  if (id == null) return const [];
  final store = Store.instance, key = 'segments:$video';
  try {
    final cached = jsonDecode(store.getString(key, '{}'));
    if (cached is Map && cached['t'] is int && cached['v'] is List) {
      final list = (cached['v'] as List).map(Segment.fromJson).whereType<Segment>().toList();
      final age = Duration(milliseconds: store.now() - (cached['t'] as int));
      if (age < (list.isEmpty ? _retry : _fresh)) return list;
    }
  } catch (_) {}
  final query = StringBuffer('https://api.theintrodb.org/v4/media?imdb_id=${id.imdb}');
  if (id.season != null && id.episode != null) query.write('&season=${id.season}&episode=${id.episode}');
  List<Segment> found;
  try {
    found = segmentsFromIntroDb(await getJson(query.toString(), timeout: const Duration(seconds: 8)));
  } on http.ClientException catch (e) {
    // 404 is the normal "nothing submitted yet" answer; anything else (rate limit, outage) isn't cached.
    if (!e.message.contains('HTTP 404')) return const [];
    found = const [];
  } catch (_) {
    return const [];
  }
  store.setString(key, jsonEncode({'t': store.now(), 'v': [for (final s in found) s.toJson()]}));
  return found;
}
