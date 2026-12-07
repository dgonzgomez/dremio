import 'package:dremio/playback_watchdog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('startup with dimensions but no advancing playback times out', () {
    final watch = PlaybackWatchdog()..reset(Duration.zero);
    expect(
      watch.stalled(
        const Duration(seconds: 44),
        Duration.zero,
        playing: true,
        started: true,
      ),
      isFalse,
    );
    expect(
      watch.stalled(
        const Duration(seconds: 45),
        Duration.zero,
        playing: true,
        started: true,
      ),
      isTrue,
    );
  });

  test('a stream that stalls after starting recovers after thirty seconds', () {
    final watch = PlaybackWatchdog()..reset(Duration.zero);
    expect(
      watch.stalled(
        const Duration(seconds: 2),
        const Duration(seconds: 1),
        playing: true,
        started: true,
      ),
      isFalse,
    );
    expect(
      watch.stalled(
        const Duration(seconds: 31),
        const Duration(seconds: 1),
        playing: true,
        started: true,
      ),
      isFalse,
    );
    expect(
      watch.stalled(
        const Duration(seconds: 32),
        const Duration(seconds: 1),
        playing: true,
        started: true,
      ),
      isTrue,
    );
  });

  test('pauses and seeks receive a fresh grace period', () {
    final watch = PlaybackWatchdog()..reset(Duration.zero);
    watch.stalled(
      const Duration(seconds: 1),
      const Duration(seconds: 1),
      playing: true,
      started: true,
    );
    expect(
      watch.stalled(
        const Duration(minutes: 5),
        const Duration(seconds: 1),
        playing: false,
        started: true,
      ),
      isFalse,
    );
    expect(
      watch.stalled(
        const Duration(minutes: 5, seconds: 2),
        const Duration(seconds: 1),
        playing: true,
        started: true,
      ),
      isFalse,
    );
    watch.seeking(const Duration(minutes: 6), const Duration(minutes: 10));
    expect(
      watch.stalled(
        const Duration(minutes: 6, seconds: 10),
        const Duration(minutes: 10),
        playing: true,
        started: true,
      ),
      isFalse,
    );
    watch.reset(const Duration(minutes: 7));
    expect(
      watch.stalled(
        const Duration(minutes: 7, seconds: 40),
        Duration.zero,
        playing: false,
        started: false,
      ),
      isFalse,
    );
  });
}
