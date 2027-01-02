import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'subtitle_sync.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:window_manager/window_manager.dart';

import 'dialogue_boost.dart';
import 'fullscreen.dart';

import 'main.dart';
import 'net.dart';
import 'remote_navigation.dart';
import 'playback_watchdog.dart';
import 'player_controls.dart';
import 'skip_segments.dart';
import 'source_picker.dart';
import 'store.dart';
import 'streams.dart';
import 'theme.dart';
import 'timeline.dart';
import 'volume_card.dart';
import 'widgets.dart';

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, required this.meta, required this.video});
  final Meta meta;
  final String video;
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

/// Re-maximizes once the window has actually left full screen; on macOS that's after the exit animation.
class _PlayerPageState extends State<PlayerPage> with WindowListener, SingleTickerProviderStateMixin {
  /// Set once this session when a file can't use the TV's direct hardware output; later videos then use the copy-back path.
  static bool compatVideo = false;
  static const autoplayDelay = Duration(seconds: 10);

  late Player player;
  late VideoController controller;
  late Future<void> configured;
  /// mpv's own audio settings, put back when Dialogue boost is turned off.
  final audioDefaults = <String, String>{};
  final store = Store.instance;
  final focus = FocusNode(debugLabel: 'Video'),
      controls = FocusNode(debugLabel: 'Play/pause');
  final backFocus = FocusNode(debugLabel: 'Player back'),
      volumeFocus = FocusNode(debugLabel: 'Volume slider'),
      progressFocus = FocusNode(debugLabel: 'Progress bar');
  final tracksFocus = FocusNode(debugLabel: 'Audio & Subtitles'),
      sourcesFocus = FocusNode(debugLabel: 'Sources'),
      nextEpisodeFocus = FocusNode(debugLabel: 'Next episode button'),
      muteFocus = FocusNode(debugLabel: 'Volume'),
      fullscreenFocus = FocusNode();
  final skipFocus = FocusNode(debugLabel: 'Skip intro'),
      nextFocus = FocusNode(debugLabel: 'Next episode'),
      creditsFocus = FocusNode(debugLabel: 'Watch credits');
  /// The row under the timeline, left to right; buttons that aren't showing are skipped.
  List<FocusNode> get bottomNodes => [
    controls,
    tracksFocus,
    sourcesFocus,
    nextEpisodeFocus,
    muteFocus,
    if (desktop) volumeFocus,
    if (desktop) fullscreenFocus,
  ].where((n) => n.context?.mounted ?? false).toList();
  List<FocusNode> get overlayNodes => [skipFocus, nextFocus, creditsFocus];

  /// Whether the open menu was opened from its focused button (remote or keyboard) rather than by mouse.
  /// After a mouse click focus goes back to the video, so Space, arrows and F don't land on the button.
  bool fromButton = true;
  FocusNode _opener(FocusNode button) => fromButton ? button : focus;

  void _focusHud(FocusNode target) {
    _poke();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && target.context != null) target.requestFocus();
    });
  }

  final subs = <StreamSubscription>[];
  List<StreamChoice> choices = [];
  int index = 0, attempt = 0, resumeMs = 0, lastSaved = 0;
  /// Sources tried in a row without one playing; automatic fallback stops after [maxFallbacks].
  int fallbacks = 0;
  static const maxFallbacks = 8;
  bool showSources = false, showVolume = false, showTracks = false;
  /// Scrubbing pauses and shows the real frame: where it started, whether to play again after, and the last spot shown.
  Duration? scrubFrom, previewed;
  bool scrubResume = false;
  Timer? previewTimer;
  final muteRow = FocusNode(debugLabel: 'Mute row'), boostRow = FocusNode(debugLabel: 'Dialogue boost row');
  final loadingSourcesFocus = FocusNode(debugLabel: 'Choose source');
  final errorFocus = FocusNode(debugLabel: 'Error back');
  bool completed = false;
  bool ready = false,
      hadPlayed = false,
      // Frames have actually played (see [SteadyPlayback]); hadPlayed only means the file started opening.
      confirmed = false,
      closed = false,
      hud = true,
      fullscreen = false,
      enteredFullscreen = false,
      buffering = false,
      progressFocused = false;
  String? error;
  Timer? hideTimer, stallTimer, scrubTimer;
  final playbackClock = Stopwatch()..start();
  final watchdog = PlaybackWatchdog();
  final steady = SteadyPlayback();
  Duration position = Duration.zero, duration = Duration.zero;

  /// The HUD listens to this instead of rebuilding the whole page on every frame's position update.
  final tick = ValueNotifier<Duration>(Duration.zero);
  bool playing = false;
  double volume = 100, unmuted = 100;

  /// The episode or movie playing now; Next Episode swaps it without leaving the player.
  late String video = widget.video;

  final ramp = SeekRamp();
  Duration? scrubTarget;

  List<Segment> segments = [];
  final dismissed = <Segment>{};
  Segment? skipping;
  Map? upNext;
  bool showNext = false, nextDismissed = false;
  late final AnimationController countdown;

  String get type => str(widget.meta, 'type');
  String get title => str(widget.meta, 'name');
  String get subtitle {
    if (type != 'series') return '';
    final p = store.progress(widget.meta, video: video);
    return p.episodeNumber == null ? '' : p.episodeLabel;
  }

  @override
  void initState() {
    super.initState();
    resumeMs = store.getInt('position:$video');
    volume = store.getInt('volume', 100).clamp(0, 100).toDouble();
    if (volume > 0) unmuted = volume;
    countdown = AnimationController(vsync: this, duration: autoplayDelay)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed && showNext) _playNext();
      });
    if (desktop) {
      windowManager.addListener(this);
      windowManager.isFullScreen().then((f) {
        if (mounted) setState(() => fullscreen = f);
      });
    }
    focus.addListener(() {
      if (mounted) setState(() {});
    });
    _createPlayer();
    stallTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (closed || error != null || choices.isEmpty || index >= choices.length) {
        return;
      }
      if (!confirmed && hadPlayed && steady.sample(position, const Duration(seconds: 2), playing: playing, buffering: buffering)) {
        _onConfirmed();
      }
      if (watchdog.stalled(
        playbackClock.elapsed,
        position,
        playing: playing,
        started: hadPlayed,
      )) {
        _savePosition();
        _next();
      }
    });
    _findNext();
    _resolve();
  }

  /// On Android the decoder renders straight into the video surface (no copying frames through the CPU),
  /// which is what keeps playback smooth on Fire TV hardware.
  bool get directVideo => Platform.isAndroid && !compatVideo;

  void _createPlayer() {
    player = Player(
      configuration: PlayerConfiguration(
        title: 'Dremio',
        bufferSize: (Platform.isAndroid ? 64 : 96) * 1024 * 1024,
      ),
    );
    controller = VideoController(
      player,
      configuration: directVideo
          ? const VideoControllerConfiguration(vo: 'mediacodec_embed', hwdec: 'mediacodec')
          : const VideoControllerConfiguration(),
    );
    player.setVolume(volume);
    configured = _configure();
    subs.addAll([
      player.stream.playing.listen((p) {
        if (closed) return;
        setState(() => playing = p);
        if (showNext) _runCountdown();
        if (p) _onPlaying();
        if (!p && ready) _savePosition();
        _poke();
      }),
      player.stream.position.listen((p) {
        position = p;
        if (!ready) return;
        if (store.now() - lastSaved > 10000) _savePosition();
        if (hud && (p - tick.value).abs() >= const Duration(milliseconds: 250)) tick.value = p;
        _updateOverlays();
      }),
      player.stream.duration.listen((d) {
        duration = d;
        if (ready && mounted) setState(() {});
      }),
      // media_kit reports passing mpv complaints here too (a network hiccup, a decoder resyncing after a
      // seek). They only mean "try another source" while this one is still starting; once it has played,
      // a real failure shows up as an early end of file or a stall, which are handled elsewhere.
      player.stream.error.listen((_) {
        if (closed || confirmed) return;
        _next();
      }),
      player.stream.completed.listen((done) {
        if (!done || closed) return;
        final length = duration.inMilliseconds;
        if (!hadPlayed ||
            (length > 0 &&
                resumeMs < length - 120000 &&
                position.inMilliseconds < length - 120000)) {
          _next();
          return;
        }
        completed = true;
        store.saveProgress(video, 0, 0);
        if (type == 'movie') store.setString('lb:finished', video);
        upNext != null && store.autoplayNext ? _playNext() : _exit();
      }),
      player.stream.buffering.listen((b) {
        if (!closed && mounted && b != buffering) setState(() => buffering = b);
      }),
      player.stream.track.listen((_) {
        if (!closed && showTracks) setState(() {});
      }),
      player.stream.tracks.listen((_) {
        if (mounted) setState(() {});
      }),
    ]);
  }

  Future<void> _configure() async {
    final native = player.platform;
    if (native is NativePlayer) {
      await native.setProperty('alang', 'en,eng,es');
      await native.setProperty('slang', 'en,eng');
      await native.setProperty('user-agent', userAgent);
      await native.setProperty('network-timeout', '30');
      await native.setProperty('cache', 'yes');
      await native.setProperty(
        'demuxer-max-back-bytes',
        Platform.isAndroid ? '16777216' : '67108864',
      );
      if (Platform.isAndroid) {
        // Keyframe seeks land instantly instead of decoding up to the exact frame on the TV's slow CPU.
        await native.setProperty('hr-seek', 'no');
        // When the cache runs dry, refill a few seconds before resuming rather than stuttering second by second.
        await native.setProperty('cache-pause-initial', 'yes');
        await native.setProperty('cache-pause-wait', '3');
      }
      for (final key in dialogueBoostOn.keys) {
        audioDefaults[key] = await native.getProperty(key);
      }
      if (store.dialogueBoost) await _applyDialogueBoost(reload: false);
    }
  }

  /// Switches Dialogue boost to match the setting. Mid-playback the audio track restarts so the new
  /// downmix and decoder settings take effect (a brief gap, no seek).
  Future<void> _applyDialogueBoost({bool reload = true}) async {
    final native = player.platform;
    if (native is! NativePlayer || audioDefaults.isEmpty) return;
    final on = store.dialogueBoost;
    for (final MapEntry(:key, :value) in dialogueBoostOn.entries) {
      await native.setProperty(key, on ? value : audioDefaults[key] ?? '');
    }
    if (!reload) return;
    final aid = await native.getProperty('aid');
    if (aid.isEmpty || aid == 'no') return;
    await native.setProperty('aid', 'no');
    await native.setProperty('aid', aid);
  }

  /// Swaps in a fresh player on the copy-back video path and restarts the current source where it was.
  Future<void> _rebuildPlayer() async {
    if (closed) return;
    if (position.inMilliseconds > 1000) resumeMs = position.inMilliseconds;
    for (final s in subs) {
      s.cancel();
    }
    subs.clear();
    _stopSync();
    final old = player;
    _createPlayer();
    setState(() {});
    unawaited(old.dispose());
    _start();
  }

  /// If the hardware decoder rejected this file, direct output shows nothing; fall back to the copy-back path.
  /// Only asked once frames are really playing: right after opening, resuming or seeking, the decoder may not
  /// exist yet, and mistaking that for a rejection would switch the whole session to the slow path.
  Future<void> _checkDecoder(int current) async {
    if (!directVideo) return;
    final native = player.platform;
    if (native is! NativePlayer) return;
    final hasVideo = player.state.tracks.video.any((t) => t.id != 'auto' && t.id != 'no');
    if (!hasVideo) return;
    var hw = '';
    try {
      hw = await native.getProperty('hwdec-current');
    } catch (_) {}
    if (closed || current != attempt || !directVideo) return;
    if (hw.isNotEmpty && hw != 'no') return;
    compatVideo = true;
    _rebuildPlayer();
  }

  Future<void> _resolve() async {
    final current = attempt;
    try {
      final found = await resolveStreams(type, video);
      if (closed || current != attempt) return;
      choices = found;
      index = 0;
      fallbacks = 0;
      if (found.isEmpty) {
        if (type == 'movie') {
          store.setInt('nostreams:$video', store.now());
        }
        _fail('No streams found.');
      } else {
        _start();
      }
    } on NoConnection {
      if (current == attempt) _fail('Connect a source in Settings.');
    } catch (_) {
      if (current == attempt) {
        _fail('Couldn’t reach ${sourceById(store.defaultSource).name}.');
      }
    }
  }

  Future<void> _start() async {
    if (closed) return;
    if (index >= choices.length) {
      _fail('Couldn’t play this title.');
      return;
    }
    final current = ++attempt;
    final choice = choices[index];
    _stopSync();
    _endScrub();
    delayMs = 0;
    selectedSid = null;
    addedCaptions.clear();
    fetchingCaptions = false;
    showTracks = showVolume = false;
    setState(() {
      ready = false;
      hadPlayed = false;
      confirmed = false;
      completed = false;
      position = Duration.zero;
      duration = Duration.zero;
      buffering = false;
      playing = false;
      error = null;
      scrubTarget = null;
    });
    final resumeAt = resumeMs > 1000 ? Duration(milliseconds: resumeMs) : null;
    watchdog.reset(playbackClock.elapsed, position: resumeAt ?? Duration.zero);
    steady.reset();
    // While a source starts, the remote can reach "Choose source" right away.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!desktop && mounted && !ready && !showSources && loadingSourcesFocus.context != null && (focus.hasPrimaryFocus || errorFocus.hasFocus)) {
        loadingSourcesFocus.requestFocus();
      }
    });
    try {
      await configured;
      if (closed || current != attempt) return;
      await player.stop();
      if (closed || current != attempt) return;
      final native = player.platform;
      if (native is NativePlayer) await native.setProperty('sub-delay', '0');
      if (closed || current != attempt) return;
      final address = await preflight(choice);
      if (closed || current != attempt) return;
      await player.open(
        Media(
          address,
          httpHeaders: {'User-Agent': userAgent, ...choice.headers},
          // mpv opens straight at the saved spot: one request there, instead of buffering the opening
          // minutes and then seeking away from them.
          start: resumeAt,
        ),
        play: true,
      );
    } catch (_) {
      if (!closed && current == attempt) _next();
    }
  }

  void _next() {
    if (closed) return;
    ready = false;
    if (++fallbacks >= maxFallbacks) {
      _fail('Couldn’t play this title.');
      return;
    }
    index++;
    _start();
  }

  void _onPlaying() {
    if (hadPlayed) return;
    hadPlayed = true;
    ready = true;
    if (loadingSourcesFocus.hasFocus) focus.requestFocus();
    store.recordPlayback(widget.meta, video);
    setState(() {});
    _poke();
    _addOnlineSubtitles(attempt);
    _loadSegments(attempt);
  }

  void _onConfirmed() {
    confirmed = true;
    fallbacks = 0;
    _checkDecoder(attempt);
  }

  /// Fills in subtitles when the source has no English track (common with 4K remuxes); they're listed, not switched on.
  Future<void> _addOnlineSubtitles(int current, {bool requested = false}) async {
    if (fetchingCaptions || addedCaptions.isNotEmpty) return;
    final native = player.platform;
    if (native is! NativePlayer) return;
    if (!requested && player.state.tracks.subtitle.any(
      (t) =>
          t.id != 'auto' &&
          t.id != 'no' &&
          (t.language ?? '').toLowerCase().startsWith('en'),
    )) {
      return;
    }
    fetchingCaptions = true;
    try {
      for (final s in await onlineSubtitles(type, video)) {
        if (closed || current != attempt) return;
        addedCaptions.add(s.name);
        await native.command(['sub-add', s.url, 'auto', s.name, s.language]);
      }
    } catch (_) {
      // Downloaded captions are optional.
    } finally {
      if (current == attempt) fetchingCaptions = false;
    }
  }

  /// Intro and credits times: the file's own chapters when they're named, otherwise TheIntroDB.
  Future<void> _loadSegments(int current) async {
    final native = player.platform;
    final chapters = <({String title, Duration time})>[];
    if (native is NativePlayer) {
      try {
        final count = int.tryParse(await native.getProperty('chapter-list/count')) ?? 0;
        for (var i = 0; i < count && i < 64; i++) {
          final seconds = double.tryParse(await native.getProperty('chapter-list/$i/time'));
          if (seconds == null) continue;
          chapters.add((
            title: await native.getProperty('chapter-list/$i/title'),
            time: Duration(milliseconds: (seconds * 1000).round()),
          ));
        }
      } catch (_) {}
    }
    for (var i = 0; i < 20 && duration == Duration.zero; i++) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (closed || current != attempt) return;
    }
    var found = segmentsFromChapters(chapters, duration);
    final remote = await introDbSegments(video);
    if (closed || current != attempt) return;
    // Fill whichever kinds the chapters didn't name.
    final kinds = found.map((s) => s.kind == SegmentKind.recap ? SegmentKind.intro : s.kind).toSet();
    found = [
      ...found,
      ...remote.where((s) => !kinds.contains(s.kind == SegmentKind.recap ? SegmentKind.intro : s.kind)),
    ]..sort((a, b) => a.start.compareTo(b.start));
    setState(() => segments = found);
    _updateOverlays();
  }

  void _findNext() {
    upNext = type == 'series'
        ? nextEpisode(widget.meta['videos'], video) ??
              nextEpisode(store.recalled(str(widget.meta, 'id'))?['videos'], video)
        : null;
  }

  /// Shows Skip Intro inside an intro or recap, and the next-episode card once the credits roll.
  void _updateOverlays() {
    if (closed || !mounted) return;
    final t = position, length = duration;
    Segment? skip;
    var next = false;
    if (ready && scrubTarget == null && length > Duration.zero) {
      for (final s in store.skipIntroButton ? segments : const <Segment>[]) {
        if (s.kind != SegmentKind.credits &&
            !dismissed.contains(s) &&
            s.contains(t, length) &&
            s.endIn(length) - t > const Duration(seconds: 2)) {
          skip = s;
          break;
        }
      }
      next = upNext != null &&
          !nextDismissed &&
          t >= creditsStart(segments, length) &&
          length - t > const Duration(seconds: 3);
    }
    if (skip == skipping && next == showNext) return;
    final focusWasOnOverlay = overlayNodes.any((n) => n.hasFocus);
    setState(() {
      skipping = skip;
      showNext = next;
    });
    if (next) {
      _runCountdown();
    } else {
      countdown
        ..stop()
        ..value = 0;
    }
    // On the remote, the button that just appeared takes focus (Select presses it), unless you're in the controls.
    final target = next ? nextFocus : (skip != null ? skipFocus : null);
    if (!desktop && target != null && (focus.hasPrimaryFocus || focusWasOnOverlay)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && target.context != null) target.requestFocus();
      });
    } else if (target == null && focusWasOnOverlay) {
      focus.requestFocus();
    }
  }

  /// Autoplay waits while paused, and while a menu covers the next-episode card.
  void _runCountdown() {
    if (showNext && store.autoplayNext && playing && !showTracks && !showSources) {
      if (!countdown.isAnimating) countdown.forward();
    } else {
      countdown.stop();
    }
  }

  void _skip() {
    final s = skipping;
    if (s == null) return;
    dismissed.add(s);
    _seekTo(s.endIn(duration));
    _updateOverlays();
  }

  void _dismissOverlays() {
    if (skipping != null) dismissed.add(skipping!);
    if (showNext) nextDismissed = true;
    focus.requestFocus();
    _updateOverlays();
  }

  /// Moves to the next episode without leaving the player.
  void _playNext() {
    final next = upNext;
    if (closed || next == null) return;
    if (!completed) store.saveProgress(video, 0, 0);
    _endScrub();
    countdown
      ..stop()
      ..value = 0;
    _stopSync();
    attempt++;
    setState(() {
      showTracks = showSources = showVolume = false;
      video = '${next['id']}';
      resumeMs = store.getInt('position:$video');
      choices = [];
      index = 0;
      ready = false;
      hadPlayed = false;
      confirmed = false;
      completed = false;
      segments = [];
      dismissed.clear();
      skipping = null;
      showNext = false;
      nextDismissed = false;
      scrubTarget = null;
      position = Duration.zero;
      duration = Duration.zero;
      error = null;
    });
    focus.requestFocus();
    player.stop();
    _findNext();
    _resolve();
  }

  void _fail(String message) {
    if (closed) return;
    _stopSync();
    attempt++;
    player.stop();
    setState(() {
      ready = false;
      showVolume = showTracks = false;
      error = message;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !showSources && errorFocus.context != null) errorFocus.requestFocus();
    });
  }

  void _savePosition({bool notify = false}) {
    if (!ready || completed) return;
    final t = position.inMilliseconds, length = duration.inMilliseconds;
    if (t > 0) {
      resumeMs = t;
      store.saveProgress(video, t, length, notify: notify);
    }
    lastSaved = store.now();
  }

  void _poke() {
    if (!mounted || showSources || showTracks) return;
    tick.value = position;
    if (!hud) setState(() => hud = true);
    hideTimer?.cancel();
    hideTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && ready && scrubTarget == null && !showVolume && !showTracks && !showSources) _hideHud();
    });
  }

  void _hideHud() {
    hideTimer?.cancel();
    if (inControls && !overlayNodes.any((n) => n.hasFocus)) {
      final overlay = showNext ? nextFocus : (skipping != null ? skipFocus : null);
      (!desktop && overlay?.context != null ? overlay! : focus).requestFocus();
    }
    setState(() => hud = false);
  }

  void _toggle() {
    if (!ready) return;
    if (scrubTarget != null) return _commitScrub();
    player.playOrPause();
    _poke();
  }

  void _seekTo(Duration target) {
    if (!ready) return;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);
    position = clamped;
    tick.value = clamped;
    watchdog.seeking(playbackClock.elapsed, clamped);
    player.seek(clamped);
    _poke();
  }

  /// One press (or held repeat) of a seek key. Moves a preview marker; the real seek happens once you pause on it.
  void _nudge(int direction, {bool repeat = false, int floor = 10}) {
    if (!ready) return;
    final seconds = ramp.step(direction, repeat: repeat, now: playbackClock.elapsed, floor: floor);
    if (seconds == 0) return;
    if (duration <= Duration.zero) {
      _seekTo(position + Duration(seconds: seconds * direction));
      return;
    }
    var target = (scrubTarget ?? position) + Duration(seconds: seconds * direction);
    if (target < Duration.zero) target = Duration.zero;
    if (target > duration) target = duration;
    _scrub(target);
    scrubTimer = Timer(Duration(milliseconds: desktop ? 1000 : 1500), _commitScrub);
  }

  /// Moves the marker. Playback pauses, and once the marker rests the video itself jumps there (paused) so
  /// you see the frame you'd land on; Select or a short wait plays from it, Back returns to where you were.
  void _scrub(Duration target) {
    scrubTimer?.cancel();
    previewTimer?.cancel();
    final starting = scrubTarget == null;
    if (starting) {
      scrubFrom = position;
      scrubResume = playing;
      previewed = null;
      if (playing) player.pause();
    }
    setState(() => scrubTarget = target);
    if (starting) _updateOverlays();
    previewTimer = Timer(const Duration(milliseconds: 350), () => _preview(target));
    _poke();
  }

  void _preview(Duration target) {
    if (!mounted || scrubTarget == null) return;
    // Showing the very end would count as finishing the video; only go there once the spot is chosen.
    if (duration - target < const Duration(seconds: 3)) return;
    previewed = target;
    watchdog.seeking(playbackClock.elapsed, target);
    player.seek(target);
  }

  void _endScrub() {
    scrubTimer?.cancel();
    previewTimer?.cancel();
    ramp.reset();
    scrubResume = false;
    scrubFrom = null;
    previewed = null;
  }

  void _commitScrub() {
    final target = scrubTarget;
    if (target == null || !mounted) return;
    final resume = scrubResume, shown = previewed;
    _endScrub();
    setState(() => scrubTarget = null);
    if (shown != target) _seekTo(target);
    if (resume) player.play();
    _updateOverlays();
    _poke();
  }

  void _cancelScrub() {
    final from = scrubFrom, resume = scrubResume, shown = previewed;
    _endScrub();
    setState(() => scrubTarget = null);
    if (shown != null && from != null) _seekTo(from);
    if (resume) player.play();
    _updateOverlays();
    _poke();
  }

  /// Leaving the player only undoes full screen it turned on itself, not full screen forced from the main UI.
  Future<void> _setFullscreen(bool value) async {
    if (!desktop) return;
    enteredFullscreen = value && (enteredFullscreen || !fullscreen);
    await FullScreen.set(value);
    if (mounted) setState(() => fullscreen = value);
  }

  @override
  void onWindowEnterFullScreen() {
    if (mounted) setState(() => fullscreen = true);
  }

  @override
  void onWindowLeaveFullScreen() {
    if (mounted) setState(() => fullscreen = false);
  }

  /// Wheel or two-finger scroll over the video changes the volume; up is louder.
  void _scrollVolume(double dy) {
    if (!ready || showTracks || showSources || dy == 0) return;
    _setVolume(volume - (dy / 4).clamp(-8, 8));
    _poke();
  }

  void _exit() {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (showVolume && !completed) return _closeVolume();
    if (enteredFullscreen) _setFullscreen(false);
    final nav = navigatorKey.currentState;
    if (nav != null && nav.canPop()) nav.pop();
  }

  String _trackName(dynamic t, bool captions) {
    if (t.id == 'auto') return 'Auto';
    if (t.id == 'no') return captions ? 'Off' : 'None';
    final parts = [
      t.title,
      t.language,
    ].where((s) => s != null && '$s'.isNotEmpty).join(' · ');
    return parts.isEmpty ? 'Track ${t.id}' : parts;
  }

  List<AudioTrack> get _audioTracks => player.state.tracks.audio.where((t) => t.id != 'no').toList();
  List<SubtitleTrack> get _subtitleTracks => player.state.tracks.subtitle.where((t) => t.id != 'auto').toList();

  int delayMs = 0;
  /// The timing to go back to when an auto-sync is cancelled or fails.
  int syncFrom = 0;
  String? selectedSid;
  String syncLabel = 'Auto-sync';
  SubtitleMatch? matching;
  Timer? syncTimeout;
  StreamSubscription<List<String>>? cueListener;
  bool fetchingCaptions = false;
  final addedCaptions = <String>{};

  void _stopSync() {
    syncTimeout?.cancel();
    cueListener?.cancel();
    cueListener = null;
    final native = player.platform;
    if (matching != null && native is NativePlayer) {
      unawaited(native.setProperty('secondary-sid', 'no'));
    }
    matching = null;
    syncLabel = 'Auto-sync';
  }

  void _timing(int ms, {String label = 'Auto-sync'}) {
    final native = player.platform;
    if (native is! NativePlayer || closed) return;
    _stopSync();
    setState(() {
      delayMs = ms.clamp(-60000, 60000);
      syncLabel = label;
    });
    unawaited(native.setProperty('sub-delay', (delayMs / 1000).toString()));
  }

  void _selectSubtitle(SubtitleTrack track) {
    if (track.id == selectedSid) return;
    _timing(0);
    setState(() => selectedSid = track.id);
    player.setSubtitleTrack(track);
  }

  // Use an embedded text track as the clock. Comparing two unverified
  // downloads can't tell us which one matches the video.
  SubtitleTrack? _reference(SubtitleTrack selected) {
    if (!addedCaptions.contains(selected.title)) return null;
    final languages = switch (selected.language?.toLowerCase()) {
      'eng' || 'en' => const {'en', 'eng'},
      'spa' || 'es' => const {'es', 'spa'},
      _ => const <String>{},
    };
    return _subtitleTracks.where((t) =>
      t.id != selected.id && !addedCaptions.contains(t.title) &&
      languages.contains((t.language ?? '').toLowerCase().split('-').first) &&
      !const {'hdmv_pgs_subtitle', 'dvd_subtitle', 'dvb_subtitle'}.contains(t.codec) &&
      !(t.title ?? '').toLowerCase().contains('forced')).firstOrNull;
  }

  Future<void> _sync(SubtitleTrack reference) async {
    final native = player.platform;
    if (native is! NativePlayer) return;
    if (matching != null) {
      _timing(syncFrom);
      return;
    }
    // Match against the file's own times: with a delay already applied the result would be off by it.
    syncFrom = delayMs;
    if (delayMs != 0) _timing(0);
    final match = SubtitleMatch();
    setState(() {
      matching = match;
      syncLabel = 'Cancel sync';
    });
    void fail() {
      if (closed || matching != match) return;
      _timing(syncFrom, label: 'Retry sync');
    }
    syncTimeout = Timer(const Duration(seconds: 90), fail);
    try {
      await native.setProperty('secondary-sid', reference.id);
      if (matching != match || closed) return;
      if (await native.getProperty('secondary-sid') != reference.id) return fail();
      if (matching != match || closed) return;
      cueListener = player.stream.subtitle.listen((lines) async {
        try {
          for (var i = 0; i < 2 && i < lines.length; i++) {
            if (lines[i].isEmpty || closed || matching != match) continue;
            final prefix = i == 0 ? '' : 'secondary-';
            final time = double.tryParse(await native.getProperty('${prefix}sub-start'));
            if (closed || matching != match || time == null || !time.isFinite || player.state.subtitle[i] != lines[i]) continue;
            final result = match.add(lines[i], (time * 1000).round(), reference: i == 1);
            if (result != null) {
              _timing(result, label: 'Synced');
              return;
            }
          }
        } catch (_) { fail(); }
      });
      if (!playing) player.play();
    } catch (_) { fail(); }
  }

  Future<void> _tracks() async {
    if (!ready) return;
    hideTimer?.cancel();
    menuOpened = playbackClock.elapsed;
    fromButton = !desktop || tracksFocus.hasFocus;
    setState(() {
      showVolume = false;
      showTracks = true;
    });
    _runCountdown();
    final native = player.platform;
    if (native is! NativePlayer) return;
    final current = attempt;
    final before = selectedSid;
    final id = await native.getProperty('sid');
    if (closed || current != attempt || !showTracks) return;
    if (selectedSid == before && id.isNotEmpty) setState(() => selectedSid = id);
    _addOnlineSubtitles(current, requested: true);
  }

  void _closeTracks() {
    if (!showTracks) return;
    setState(() => showTracks = false);
    _runCountdown();
    _focusHud(_opener(tracksFocus));
  }

  Widget _trackPanel() {
    final audio = _audioTracks, subtitles = _subtitleTracks;
    final selected = subtitles.indexWhere((t) => t.id == (selectedSid ?? player.state.track.subtitle.id));
    final active = selected >= 0 && subtitles[selected].id != 'no';
    final reference = active ? _reference(subtitles[selected]) : null;
    return TrackPanel(
      audio: [for (final t in audio) _trackName(t, false)],
      audioSelected: audio.indexOf(player.state.track.audio),
      subtitles: [for (final t in subtitles) _trackName(t, true)],
      subtitleSelected: selected,
      delayMs: delayMs,
      onDelay: active ? _timing : null,
      syncLabel: syncLabel,
      onSync: reference == null ? null : () => _sync(reference),
      onAudio: (i) => player.setAudioTrack(audio[i]),
      onSubtitle: (i) => _selectSubtitle(subtitles[i]),
      onClose: () => _clickAway(_closeTracks),
    );
  }

  /// The second click of a double-click on a menu's button lands on the backdrop that just opened; ignore it.
  Duration menuOpened = Duration.zero;
  void _clickAway(VoidCallback close) {
    if (playbackClock.elapsed - menuOpened > kDoubleTapTimeout) close();
  }

  void _sources() {
    if (choices.isEmpty) return;
    hideTimer?.cancel();
    menuOpened = playbackClock.elapsed;
    fromButton = !desktop || sourcesFocus.hasFocus || loadingSourcesFocus.hasFocus;
    setState(() {
      showVolume = false;
      showSources = true;
    });
    _runCountdown();
  }

  void _closeSources() {
    if (!showSources) return;
    setState(() => showSources = false);
    _runCountdown();
    if (ready) {
      _focusHud(_opener(sourcesFocus));
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        (fromButton && loadingSourcesFocus.context != null ? loadingSourcesFocus : focus).requestFocus();
      });
    }
  }

  /// Switches to the chosen source where playback was; choosing the one already playing just closes.
  void _pickSource(int i) {
    final same = i == index && ready && error == null;
    setState(() => showSources = false);
    if (same) {
      _runCountdown();
      _focusHud(_opener(sourcesFocus));
      return;
    }
    _savePosition();
    index = i;
    fallbacks = 0;
    focus.requestFocus();
    _start();
  }

  /// The volume card above the volume button: mute and Dialogue boost.
  void _openVolume() {
    hideTimer?.cancel();
    fromButton = !desktop || muteFocus.hasFocus;
    setState(() => showVolume = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && muteRow.context != null) muteRow.requestFocus();
    });
  }

  void _closeVolume() {
    if (!showVolume) return;
    setState(() => showVolume = false);
    _focusHud(_opener(muteFocus));
  }

  void _toggleDialogueBoost() {
    setState(() => store.dialogueBoost = !store.dialogueBoost);
    _applyDialogueBoost();
  }

  /// Up/Down move between the card's rows (Down from the bottom one returns to the button); the player's
  /// own control navigation never sees these arrows.
  KeyEventResult _volumeKey(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowUp) {
      boostRow.requestFocus();
    } else if (k == LogicalKeyboardKey.arrowDown) {
      boostRow.hasFocus ? muteRow.requestFocus() : _closeVolume();
    } else if (k != LogicalKeyboardKey.arrowLeft && k != LogicalKeyboardKey.arrowRight) {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _setVolume(double v) {
    v = v.clamp(0, 100).roundToDouble();
    if (v > 0) unmuted = v;
    player.setVolume(v);
    store.setInt('volume', v.round());
    setState(() => volume = v);
  }

  void _mute() => _setVolume(volume > 0 ? 0 : unmuted);

  bool get inControls => ready && focus.hasFocus && !focus.hasPrimaryFocus;
  bool get onOverlay => overlayNodes.any((n) => n.hasFocus);

  bool _isSelect(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.select ||
      k == LogicalKeyboardKey.enter ||
      k == LogicalKeyboardKey.gameButtonA;

  /// Keys that switch something: holding them down must not switch it back and forth.
  static final _switches = {
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.keyK,
    LogicalKeyboardKey.keyF,
    LogicalKeyboardKey.keyM,
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.gameButtonA,
    LogicalKeyboardKey.mediaPlayPause,
    LogicalKeyboardKey.mediaPlay,
    LogicalKeyboardKey.mediaPause,
  };

  static final _letters = {
    LogicalKeyboardKey.keyF,
    LogicalKeyboardKey.keyK,
    LogicalKeyboardKey.keyM,
    LogicalKeyboardKey.keyJ,
    LogicalKeyboardKey.keyL,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyN,
  };

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey, repeat = e is KeyRepeatEvent;
    if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.browserBack || k == LogicalKeyboardKey.goBack) {
      if (repeat) return KeyEventResult.handled;
      if (showTracks || showSources || showVolume) {
        goBack();
        return KeyEventResult.handled;
      }
    }
    if (showTracks || showSources) return KeyEventResult.ignored;
    if (repeat && _switches.contains(k)) return KeyEventResult.handled;
    if (k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause) {
      _toggle();
      return KeyEventResult.handled;
    }
    // The remote's ⏪/⏩ buttons work from anywhere and start at bigger jumps.
    if (k == LogicalKeyboardKey.mediaFastForward) {
      _nudge(1, repeat: repeat, floor: 30);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.mediaRewind) {
      _nudge(-1, repeat: repeat, floor: 30);
      return KeyEventResult.handled;
    }
    // The letter shortcuts work wherever focus is; nothing in the player takes typing.
    if (!focus.hasPrimaryFocus && !(desktop && _letters.contains(k))) {
      if (desktop || !inControls) return KeyEventResult.ignored;
      return playerControlStep(
        k,
        back: backFocus,
        play: controls,
        progress: progressFocus,
        video: focus,
        bottom: bottomNodes,
        request: _focusHud,
      );
    }
    if (!desktop && _isSelect(k)) {
      _toggle();
    } else if (!desktop && k == LogicalKeyboardKey.arrowDown) {
      if (!ready) return KeyEventResult.ignored;
      _focusHud(controls);
    } else if (!desktop && k == LogicalKeyboardKey.arrowUp) {
      if (ready) _focusHud(progressFocus);
    } else if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.keyK) {
      _toggle();
    } else if (k == LogicalKeyboardKey.arrowLeft ||
        k == LogicalKeyboardKey.keyJ) {
      _nudge(-1, repeat: repeat);
    } else if (k == LogicalKeyboardKey.arrowRight ||
        k == LogicalKeyboardKey.keyL) {
      _nudge(1, repeat: repeat);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _setVolume(volume + 10);
      _poke();
    } else if (k == LogicalKeyboardKey.arrowDown) {
      _setVolume(volume - 10);
      _poke();
    } else if (k == LogicalKeyboardKey.keyF) {
      _setFullscreen(!fullscreen);
    } else if (k == LogicalKeyboardKey.keyM) {
      _mute();
      _poke();
    } else if (k == LogicalKeyboardKey.keyS && skipping != null) {
      _skip();
    } else if (k == LogicalKeyboardKey.keyN && showNext) {
      _playNext();
    } else if (k == LogicalKeyboardKey.enter && scrubTarget != null) {
      _commitScrub();
    } else if (k == LogicalKeyboardKey.escape) {
      if (scrubTarget != null) {
        _cancelScrub();
      } else {
        fullscreen ? _setFullscreen(false) : _exit();
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// Left/Right on the progress bar scrub with the same acceleration as on the video.
  KeyEventResult _progressKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
      _nudge(k == LogicalKeyboardKey.arrowLeft ? -1 : 1, repeat: e is KeyRepeatEvent);
      return KeyEventResult.handled;
    }
    if (_isSelect(k) || k == LogicalKeyboardKey.space) {
      if (e is KeyDownEvent) _toggle();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Remote keys on Skip Intro / Next Episode: sideways moves between the card's buttons or scrubs, Up/Down open the controls.
  KeyEventResult _overlayKey(KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final k = e.logicalKey;
    final left = k == LogicalKeyboardKey.arrowLeft, right = k == LogicalKeyboardKey.arrowRight;
    if (left || right) {
      if (showNext && right && nextFocus.hasFocus) {
        creditsFocus.requestFocus();
      } else if (showNext && left && creditsFocus.hasFocus) {
        nextFocus.requestFocus();
      } else if (skipFocus.hasFocus) {
        focus.requestFocus();
        _nudge(left ? -1 : 1, repeat: e is KeyRepeatEvent);
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _focusHud(progressFocus);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      _focusHud(controls);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _stopSync();
    closed = true;
    attempt++;
    _savePosition();
    // Posters behind the player skipped the quiet saves; redraw them once, after the tree is unlocked.
    scheduleMicrotask(() => store.playbackChanges.value++);
    hideTimer?.cancel();
    loadingSourcesFocus.dispose();
    muteRow.dispose();
    boostRow.dispose();
    errorFocus.dispose();
    stallTimer?.cancel();
    scrubTimer?.cancel();
    previewTimer?.cancel();
    countdown.dispose();
    for (final s in subs) {
      s.cancel();
    }
    if (desktop) windowManager.removeListener(this);
    if (enteredFullscreen) FullScreen.set(false);
    player.dispose();
    tick.dispose();
    focus.dispose();
    controls.dispose();
    backFocus.dispose();
    volumeFocus.dispose();
    progressFocus.dispose();
    for (final node in [
      tracksFocus,
      nextEpisodeFocus,
      sourcesFocus,
      muteFocus,
      fullscreenFocus,
      ...overlayNodes,
    ]) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showHud = ready && hud && !showSources && !showTracks;
    return PopScope(
      // On the remote, Back first cancels a scrub, then dismisses Skip Intro/Next Episode, then the overlay.
      canPop: showSources || showVolume || showTracks
          ? false
          : desktop
          ? !inControls && scrubTarget == null
          : !showHud && scrubTarget == null && !onOverlay,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (showSources) {
          _closeSources();
        } else if (showTracks) {
          _closeTracks();
        } else if (showVolume) {
          _closeVolume();
        } else if (scrubTarget != null) {
          _cancelScrub();
        } else if (desktop) {
          focus.requestFocus();
          _poke();
        } else if (onOverlay) {
          _dismissOverlays();
        } else {
          _hideHud();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          focusNode: focus,
          autofocus: true,
          onKeyEvent: _key,
          child: MouseRegion(
            cursor: playbackCursor(
              playing: playing && ready, hud: hud, buffering: buffering || duration == Duration.zero,
              tracks: showTracks, sources: showSources, volume: showVolume,
              overlay: showNext || skipping != null || scrubTarget != null,
            ),
            onHover: (_) => _poke(),
            child: Listener(
              onPointerDown: (_) => _poke(),
              onPointerSignal: (e) {
                if (e is PointerScrollEvent) _scrollVolume(e.scrollDelta.dy);
              },
              onPointerPanZoomUpdate: (e) => _scrollVolume(-e.localPanDelta.dy),
              child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Only the picture itself takes clicks and double-clicks. Around the controls, its double-click
                    // would delay every button by 300 ms and turn two quick presses into a full-screen switch.
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: showVolume ? _closeVolume : _toggle,
                      onDoubleTap: showVolume ? null : () => _setFullscreen(!fullscreen),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          RepaintBoundary(
                            child: Video(
                              key: ObjectKey(controller),
                              controller: controller,
                              controls: NoVideoControls,
                              subtitleViewConfiguration: const SubtitleViewConfiguration(visible: false),
                              fill: Colors.black,
                            ),
                          ),
                          // The secondary track is a timing reference, never a second visible caption.
                          IgnorePointer(child: _PrimaryCaptions(player: player, key: ObjectKey(player))),
                          if (!ready) const ColoredBox(color: Color(0xf0070c09)),
                        ],
                      ),
                    ),
                    if (!ready) _loading(),
                    // Big files can take a while to fill mpv's cache after playback has nominally started.
                    if (ready && (buffering || duration == Duration.zero))
                      _buffering(),
                    RepaintBoundary(
                      child: AnimatedOpacity(
                        opacity: showHud ? 1 : 0,
                        duration: const Duration(milliseconds: 220),
                        child: ExcludeFocus(
                          excluding: !showHud,
                          child: IgnorePointer(ignoring: !showHud, child: _hud()),
                        ),
                      ),
                    ),
                    if (ready && !showSources && !showTracks) _overlays(showHud),
                    if (showTracks) Positioned.fill(child: _trackPanel()),
                    if (showHud && showVolume) Positioned(right: 36, bottom: 100, child: _volumeCard()),
                    if (showSources)
                      Positioned.fill(
                        child: SourcePanel(
                          choices: choices,
                          current: index,
                          status: error != null
                              ? 'Failed'
                              : ready
                              ? 'Playing'
                              : 'Starting',
                          onPick: _pickSource,
                          onClose: () => _clickAway(_closeSources),
                        ),
                      ),
                  ],
                ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _loading() => Container(
    alignment: Alignment.center,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Logo(size: 40),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: text(22, weight: FontWeight.w500),
          ),
        ),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(subtitle, textAlign: TextAlign.center, style: text(13.5, color: muted)),
        ],
        const SizedBox(height: 28),
        if (error == null) ...[
          const Swirl(),
          if (choices.length > 1 && index < choices.length) ...[
            const SizedBox(height: 18),
            Text(
              'Trying ${[choices[index].quality, choices[index].info.summary, if (choices[index].sizeGb != null) sizeText(choices[index].sizeGb!)].where((s) => s.isNotEmpty).join('  ·  ')}',
              style: text(13, color: muted),
            ),
            const SizedBox(height: 16),
            Pill(icon: Icons.layers_outlined, label: 'Choose source', focusNode: loadingSourcesFocus, height: 42, onTap: _sources),
          ],
        ] else ...[
          Text(error!, style: text(15, color: green)),
          const SizedBox(height: 22),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Pill(
                icon: Icons.arrow_back_rounded,
                label: 'Back',
                focusNode: errorFocus,
                autofocus: true,
                onTap: _exit,
              ),
              if (choices.isNotEmpty) ...[
                const SizedBox(width: 12),
                Pill(icon: Icons.layers_outlined, label: 'Choose source', focusNode: loadingSourcesFocus, onTap: _sources),
              ],
            ],
          ),
        ],
      ],
    ),
  );

  Widget _buffering() => IgnorePointer(
    child: Center(
      child: Container(
        padding: const EdgeInsets.fromLTRB(26, 22, 26, 18),
        decoration: BoxDecoration(
          color: const Color(0xb3070c09),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Swirl(size: 40),
            const SizedBox(height: 12),
            Text('Buffering…', style: text(14, color: muted)),
          ],
        ),
      ),
    ),
  );

  /// Skip Intro and the next-episode card sit bottom right, above the controls when they're showing.
  Widget _overlays(bool showHud) {
    final card = showNext && upNext != null
        ? _nextCard(upNext!)
        : skipping != null
        ? Pill(
            key: const ValueKey('skip'),
            icon: Icons.skip_next_rounded,
            label: skipping!.kind == SegmentKind.recap ? 'Skip Recap' : 'Skip Intro',
            focusNode: skipFocus,
            height: 38,
            tooltip: desktop ? 'Skip  (S)' : null,
            onKey: _overlayKey,
            onTap: _skip,
          )
        : null;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      right: 40,
      bottom: showHud ? 116 : 44,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(animation),
            child: child,
          ),
        ),
        child: card ?? const SizedBox.shrink(),
      ),
    );
  }

  Widget _nextCard(Map next) {
    var thumb = '${next['thumbnail'] ?? ''}';
    if (!thumb.startsWith('https://')) thumb = str(widget.meta, 'background');
    final label = store.progress(widget.meta, video: '${next['id']}').episodeLabel;
    return Container(
      key: const ValueKey('next'),
      width: 340,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xeb121c15),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x1ff4f8f1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 104,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: thumb.isEmpty ? const ColoredBox(color: artwork) : Artwork(thumb, width: 104),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('NEXT EPISODE', style: text(10, color: green, weight: FontWeight.w600, spacing: 1.1)),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text(13, weight: FontWeight.w500, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _CountdownPill(
                  focusNode: nextFocus,
                  progress: countdown,
                  onKey: _overlayKey,
                  onTap: _playNext,
                ),
              ),
              const SizedBox(width: 10),
              Pill(
                label: 'Watch credits',
                height: 38,
                focusNode: creditsFocus,
                onKey: _overlayKey,
                onTap: _dismissOverlays,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _volumeCard() => VolumeCard(
    boost: store.dialogueBoost,
    muted: volume == 0,
    boostFocus: boostRow,
    muteFocus: muteRow,
    onBoost: _toggleDialogueBoost,
    onMute: _mute,
    onKey: _volumeKey,
  );

  /// Netflix-style controls: a small title at the top, and at the bottom a thin timeline with the time left
  /// and one quiet row of buttons. Left/Right on the timeline (or the video) scrub; Down reaches the buttons.
  Widget _hud() {
    final lead = desktop && !fullscreen ? 90.0 : 36.0;
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 90,
          child: const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99070c09), Color(0x00070c09)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 90,
          child: Container(
            alignment: Alignment.topLeft,
            padding: EdgeInsets.fromLTRB(desktop ? lead - 8 : lead, 20, 36, 0),
            child: Row(
              children: [
                // The remote's Back button leaves the player on TV, so only the desktop shows one.
                if (desktop) ...[
                  PlayerButton(icon: Icons.arrow_back_rounded, focusNode: backFocus, tooltip: 'Back  (Esc)', onTap: _exit),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: title),
                        if (subtitle.isNotEmpty) TextSpan(text: '   $subtitle', style: text(13, color: const Color(0xffbac6bb))),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text(15, weight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (ready)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(28, 36, 28, 16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00070c09), Color(0xa6070c09), Color(0xe0070c09)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<Duration>(
                    valueListenable: tick,
                    builder: (context, now, _) {
                      final at = scrubTarget ?? now;
                      final left = duration > at ? duration - at : Duration.zero;
                      return Row(
                        children: [
                          Expanded(
                            child: Focus(
                              focusNode: progressFocus,
                              onFocusChange: (f) => setState(() => progressFocused = f),
                              onKeyEvent: _progressKey,
                              child: Timeline(
                                // While scrubbing the video shows the preview spot, so "now" stays where you started.
                                position: scrubFrom ?? now,
                                duration: duration,
                                buffered: player.state.buffer,
                                target: scrubTarget,
                                focused: progressFocused,
                                segments: segments,
                                onScrub: (t) {
                                  _scrub(t);
                                  hideTimer?.cancel();
                                },
                                onSeek: (t) {
                                  scrubTarget = t;
                                  _commitScrub();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: 62,
                            child: Text(
                              duration > Duration.zero ? clockText(left) : '',
                              textAlign: TextAlign.right,
                              style: text(12.5, color: const Color(0xffcbd6cb)),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  FocusTraversalGroup(
                    child: Row(
                      children: [
                        PlayerButton(
                          icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          focusNode: controls,
                          tooltip: playing ? 'Pause  (Space)' : 'Play  (Space)',
                          onTap: _toggle,
                        ),
                        const SizedBox(width: 6),
                        PlayerButton(icon: Icons.subtitles_outlined, label: 'Audio & Subtitles', focusNode: tracksFocus, onTap: _tracks),
                        if (choices.length > 1) ...[
                          const SizedBox(width: 6),
                          PlayerButton(icon: Icons.layers_outlined, label: 'Sources', focusNode: sourcesFocus, onTap: _sources),
                        ],
                        if (upNext != null) ...[
                          const SizedBox(width: 6),
                          PlayerButton(
                            icon: Icons.skip_next_rounded,
                            label: 'Next Episode',
                            focusNode: nextEpisodeFocus,
                            tooltip: showNext ? 'Next episode  (N)' : 'Next episode',
                            onTap: _playNext,
                          ),
                        ],
                        const Spacer(),
                        PlayerButton(
                          icon: volume == 0
                              ? Icons.volume_off_rounded
                              : volume < 50
                              ? Icons.volume_down_rounded
                              : Icons.volume_up_rounded,
                          focusNode: muteFocus,
                          tooltip: 'Volume',
                          badge: store.dialogueBoost,
                          onTap: () => showVolume ? _closeVolume() : _openVolume(),
                        ),
                        // TV remotes have their own volume buttons, so the slider is desktop-only.
                        if (desktop)
                          SizedBox(
                            width: 96,
                            child: RemoteVolumeKeys(
                              focusNode: volumeFocus,
                              onActivate: _mute,
                              value: volume,
                              onChanged: (v) {
                                _setVolume(v);
                                _poke();
                              },
                              child: SliderTheme(
                                data: SliderTheme.of(context).copyWith(
                                  trackHeight: 3,
                                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                                ),
                                child: Slider(
                                  value: volume,
                                  max: 100,
                                  onChanged: (v) {
                                    _setVolume(v);
                                    hideTimer?.cancel();
                                  },
                                  onChangeEnd: (_) => _poke(),
                                ),
                              ),
                            ),
                          ),
                        if (desktop)
                          PlayerButton(
                            icon: fullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                            focusNode: fullscreenFocus,
                            tooltip: 'Full screen  (F)',
                            onTap: () => _setFullscreen(!fullscreen),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The Next Episode button: a Pill whose fill sweeps across as the autoplay countdown runs.
class _CountdownPill extends StatelessWidget {
  const _CountdownPill({required this.focusNode, required this.progress, required this.onTap, this.onKey});
  final FocusNode focusNode;
  final Animation<double> progress;
  final VoidCallback onTap;
  final KeyEventResult Function(KeyEvent event)? onKey;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    onTap: onTap,
    onKey: onKey,
    builder: (context, active) {
      final fg = active ? ink : white;
      return ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: SizedBox(
          height: 38,
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                color: active ? const Color(0xffd5ff91) : const Color(0xcc202b23),
              ),
              AnimatedBuilder(
                animation: progress,
                builder: (context, _) => FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: progress.value,
                  child: ColoredBox(color: active ? green : const Color(0x59bdff59)),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.play_arrow_rounded, size: 18, color: fg),
                  const SizedBox(width: 8),
                  Text('Next episode', style: text(13, color: fg, weight: FontWeight.w500)),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}


class _PrimaryCaptions extends StatelessWidget {
  const _PrimaryCaptions({required this.player, super.key});
  final Player player;

  @override
  Widget build(BuildContext context) => StreamBuilder<String>(
    stream: player.stream.subtitle.map((v) => v.firstOrNull ?? '').distinct(),
    initialData: player.state.subtitle.firstOrNull,
    builder: (_, snap) {
      final line = snap.data?.trim() ?? '';
      if (line.isEmpty) return const SizedBox.shrink();
      const style = SubtitleViewConfiguration();
      return LayoutBuilder(builder: (_, size) => Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: style.padding,
          child: Text(line, style: style.style, textAlign: style.textAlign,
            textScaler: TextScaler.linear(math.sqrt((size.maxWidth * size.maxHeight / (1920 * 1080)).clamp(0.0, 1.0)))),
        ),
      ));
    },
  );
}
