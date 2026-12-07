import 'package:dremio/skip_segments.dart';
import 'package:dremio/timeline.dart';
import 'package:flutter_test/flutter_test.dart';

Duration s(num seconds) => Duration(milliseconds: (seconds * 1000).round());

void main() {
  group('SeekRamp', () {
    test('quick taps accelerate, a pause starts over', () {
      final ramp = SeekRamp();
      var t = Duration.zero;
      final steps = <int>[];
      for (var i = 0; i < 13; i++) {
        steps.add(ramp.step(1, repeat: false, now: t));
        t += const Duration(milliseconds: 300);
      }
      expect(steps, [10, 10, 30, 30, 60, 60, 60, 120, 120, 120, 120, 300, 300]);
      expect(ramp.step(1, repeat: false, now: t + const Duration(seconds: 2)), 10);
    });

    test('reversing direction starts over', () {
      final ramp = SeekRamp();
      for (var i = 0; i < 6; i++) {
        ramp.step(1, repeat: false, now: Duration(milliseconds: i * 200));
      }
      expect(ramp.step(-1, repeat: false, now: const Duration(milliseconds: 1300)), 10);
    });

    test('holding throttles repeats and grows with time held', () {
      final ramp = SeekRamp();
      expect(ramp.step(1, repeat: false, now: Duration.zero), 10);
      expect(ramp.step(1, repeat: true, now: const Duration(milliseconds: 50)), 0);
      expect(ramp.step(1, repeat: true, now: const Duration(milliseconds: 120)), 10);
      expect(ramp.step(1, repeat: true, now: const Duration(milliseconds: 2000)), 30);
      expect(ramp.step(1, repeat: true, now: const Duration(milliseconds: 4000)), 60);
      expect(ramp.step(1, repeat: true, now: const Duration(milliseconds: 6000)), 120);
    });

    test('media keys start at a bigger floor', () {
      expect(SeekRamp().step(1, repeat: false, now: Duration.zero, floor: 30), 30);
    });
  });

  test('clockText', () {
    expect(clockText(s(75)), '1:15');
    expect(clockText(s(3725)), '1:02:05');
    expect(clockText(-s(90)), '1:30');
  });

  test('parseVideoId', () {
    expect(parseVideoId('tt0903747:2:5'), (imdb: 'tt0903747', season: 2, episode: 5));
    expect(parseVideoId('tt0111161'), (imdb: 'tt0111161', season: null, episode: null));
    expect(parseVideoId('kitsu:123'), isNull);
  });

  test('TheIntroDB bodies: null intro start, open-ended credits, 0 means none', () {
    final segments = segmentsFromIntroDb({
      'intro': [
        {'start_ms': null, 'end_ms': 23000},
        {'start_ms': 100, 'end_ms': 0},
      ],
      'recap': [
        {'start_ms': 30000, 'end_ms': 90000},
      ],
      'credits': [
        {'start_ms': 5801777, 'end_ms': 6371111},
        {'start_ms': 6408000, 'end_ms': null},
        {'start_ms': 0, 'end_ms': 0},
      ],
    });
    expect(segments, [
      Segment(SegmentKind.intro, Duration.zero, s(23)),
      Segment(SegmentKind.recap, s(30), s(90)),
      Segment(SegmentKind.credits, const Duration(milliseconds: 5801777), const Duration(milliseconds: 6371111)),
      Segment(SegmentKind.credits, const Duration(milliseconds: 6408000)),
    ]);
    expect(segmentsFromIntroDb('nope'), isEmpty);
  });

  test('named chapters become segments', () {
    final length = s(1440);
    final segments = segmentsFromChapters([
      (title: 'Prologue', time: Duration.zero),
      (title: 'Opening', time: s(90)),
      (title: 'Part A', time: s(180)),
      (title: 'Ending', time: s(1300)),
      (title: 'Preview', time: s(1390)),
    ], length);
    expect(segments, [
      Segment(SegmentKind.intro, s(90), s(180)),
      Segment(SegmentKind.credits, s(1300), s(1390)),
    ]);
    expect(segmentsFromChapters([(title: 'Chapter 1', time: Duration.zero)], length), isEmpty);
  });

  test('credits start falls back to the last stretch of the video', () {
    expect(creditsStart([Segment(SegmentKind.credits, s(2400))], s(2700)), s(2400));
    expect(creditsStart([Segment(SegmentKind.credits, s(60))], s(2700)), s(2700 - 40.5));
    expect(creditsStart(const [], s(1200)), s(1170));
  });

  test('nextEpisode crosses seasons, skips unaired, keeps specials apart', () {
    final videos = [
      {'id': 'tt1:1:2', 'season': 1, 'episode': 2},
      {'id': 'tt1:0:1', 'season': 0, 'episode': 1},
      {'id': 'tt1:1:1', 'season': 1, 'episode': 1},
      {'id': 'tt1:2:1', 'season': 2, 'episode': 1},
      {'id': 'tt1:2:2', 'season': 2, 'episode': 2, 'released': '2099-01-01T00:00:00Z'},
    ];
    expect(nextEpisode(videos, 'tt1:1:1')?['id'], 'tt1:1:2');
    expect(nextEpisode(videos, 'tt1:1:2')?['id'], 'tt1:2:1');
    expect(nextEpisode(videos, 'tt1:2:1'), isNull);
    expect(nextEpisode(videos, 'tt1:0:1'), isNull);
    expect(nextEpisode(null, 'tt1:1:1'), isNull);
  });
}
