/// Detects a source that stops advancing, while allowing pauses and seeks.
class PlaybackWatchdog {
  Duration _lastProgress = Duration.zero;
  Duration _position = Duration.zero;
  bool _advanced = false;

  void reset(Duration now, {Duration position = Duration.zero}) {
    _lastProgress = now;
    _position = position;
    _advanced = false;
  }

  /// A seek restarts the clock with the startup allowance: far seeks on a remote file can take a while to
  /// fill, and keyframe seeks land a little before the target, so any movement counts as progress.
  void seeking(Duration now, Duration position) {
    _lastProgress = now;
    _position = position;
    _advanced = false;
  }

  bool stalled(
    Duration now,
    Duration position, {
    required bool playing,
    required bool started,
  }) {
    if (position != _position) {
      _advanced = true;
      _lastProgress = now;
    } else if (started && !playing) {
      // Pausing is intentional; resume gets a fresh grace period.
      _lastProgress = now;
    }
    _position = position;
    return now - _lastProgress >= Duration(seconds: _advanced ? 30 : 45);
  }
}

/// Tells real playback from a jump. media_kit reports "playing" as soon as a file starts opening, and a
/// resume or seek moves the position by minutes at once, so neither proves frames are coming out.
class SteadyPlayback {
  Duration? _last;
  int _ticks = 0;

  /// Called on a fixed tick; true once the position has moved at about normal speed for [needed] ticks in a row.
  bool sample(Duration position, Duration interval, {required bool playing, required bool buffering, int needed = 2}) {
    final last = _last;
    _last = position;
    final moved = last == null ? Duration.zero : position - last;
    final normal = playing && !buffering && moved >= interval * .5 && moved <= interval * 1.75;
    _ticks = normal ? _ticks + 1 : 0;
    return _ticks >= needed;
  }

  void reset() {
    _last = null;
    _ticks = 0;
  }
}
