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

  void seeking(Duration now, Duration position) {
    _lastProgress = now;
    _position = position;
  }

  bool stalled(
    Duration now,
    Duration position, {
    required bool playing,
    required bool started,
  }) {
    if (position > _position) {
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
