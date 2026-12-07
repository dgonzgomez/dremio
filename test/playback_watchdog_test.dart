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

  test('a seek gets the startup allowance and a keyframe landing short of it counts as progress', () {
    final watch = PlaybackWatchdog()..reset(Duration.zero);
    watch.stalled(const Duration(seconds: 2), const Duration(seconds: 1), playing: true, started: true);
    watch.seeking(const Duration(seconds: 10), const Duration(minutes: 80));
    expect(watch.stalled(const Duration(seconds: 50), const Duration(minutes: 80), playing: true, started: true), isFalse);
    // Lands 4 s before the target on a keyframe and plays on from there.
    expect(watch.stalled(const Duration(seconds: 52), const Duration(minutes: 79, seconds: 56), playing: true, started: true), isFalse);
    expect(watch.stalled(const Duration(seconds: 80), const Duration(minutes: 79, seconds: 57), playing: true, started: true), isFalse);
    expect(watch.stalled(const Duration(seconds: 111), const Duration(minutes: 79, seconds: 57), playing: true, started: true), isTrue);
  });

  test('a resume or seek jump is not mistaken for frames playing', () {
    const tick = Duration(seconds: 2);
    final steady = SteadyPlayback();
    bool at(int seconds, {bool playing = true, bool buffering = false}) =>
        steady.sample(Duration(seconds: seconds), tick, playing: playing, buffering: buffering);
    // Opens at 0, then lands at the saved spot an hour in and buffers there.
    expect(at(0), isFalse);
    expect(at(3600, buffering: true), isFalse);
    expect(at(3600, buffering: true), isFalse);
    // Two ticks of normal-speed playback confirm it.
    expect(at(3602), isFalse);
    expect(at(3604), isTrue);
    // A seek breaks the streak again.
    steady.reset();
    expect(at(10), isFalse);
    expect(at(12), isFalse);
    expect(at(600), isFalse);
    expect(at(602), isFalse);
    expect(at(604, playing: false), isFalse);
  });
}
