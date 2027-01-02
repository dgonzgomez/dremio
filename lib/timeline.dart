import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'skip_segments.dart';
import 'theme.dart';

String clockText(Duration d) {
  final s = d.inSeconds.abs();
  return s >= 3600
      ? '${s ~/ 3600}:${(s ~/ 60 % 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}'
      : '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Seek steps that grow the longer you keep going: quick taps or holding a direction ramp from 10 s up to 5 min.
class SeekRamp {
  Duration? _lastPress, _holdStart, _lastApplied;
  int _count = 0, _direction = 0;

  void reset() {
    _count = 0;
    _direction = 0;
    _lastPress = _holdStart = _lastApplied = null;
  }

  /// Seconds to move for one key event, or 0 when a held key's repeat is throttled.
  int step(int direction, {required bool repeat, required Duration now, int floor = 10}) {
    if (direction != _direction) {
      reset();
      _direction = direction;
    }
    if (repeat && _holdStart != null) {
      // Remotes repeat ~20×/s; apply ~9 steps a second so holding stays controllable.
      if (_lastApplied != null && now - _lastApplied! < const Duration(milliseconds: 110)) return 0;
      _lastApplied = now;
      _lastPress = now;
      final held = now - _holdStart!;
      final s = held < const Duration(milliseconds: 1500)
          ? 10
          : held < const Duration(seconds: 3)
          ? 30
          : held < const Duration(seconds: 5)
          ? 60
          : 120;
      return math.max(s, floor);
    }
    if (_lastPress == null || now - _lastPress! > const Duration(milliseconds: 900)) _count = 0;
    _count++;
    _lastPress = _holdStart = _lastApplied = now;
    final s = _count <= 2
        ? 10
        : _count <= 4
        ? 30
        : _count <= 7
        ? 60
        : _count <= 11
        ? 120
        : 300;
    return math.max(s, floor);
  }
}

/// The player's progress bar. While scrubbing it previews where you'll land (time, jump size, and Intro/Credits)
/// without seeking, so the stream only rebuffers once.
class Timeline extends StatefulWidget {
  const Timeline({
    super.key,
    required this.position,
    required this.duration,
    this.buffered = Duration.zero,
    this.target,
    this.focused = false,
    this.segments = const [],
    this.onScrub,
    this.onSeek,
  });
  final Duration position, duration, buffered;
  final Duration? target;
  final bool focused;
  final List<Segment> segments;
  final ValueChanged<Duration>? onScrub, onSeek;

  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> {
  static const inset = 8.0, height = 22.0;
  Duration? hover;

  /// Where a drag is now. Kept here because a quick drag can end before the player rebuilds with its new target.
  Duration? drag;

  void _drag(double dx, double width) {
    final t = drag = _at(dx, width);
    widget.onScrub?.call(t);
  }

  @override
  void didUpdateWidget(Timeline oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Cancelled with Escape mid-drag: letting go shouldn't seek.
    if (oldWidget.target != null && widget.target == null) drag = null;
  }

  Duration _at(double dx, double width) {
    final total = widget.duration.inMilliseconds;
    final f = ((dx - inset) / math.max(1, width - inset * 2)).clamp(0.0, 1.0);
    return Duration(milliseconds: (total * f).round());
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth, total = widget.duration.inMilliseconds;
      final preview = widget.target ?? hover;
      double x(Duration d) => inset + (width - inset * 2) * (total > 0 ? (d.inMilliseconds / total).clamp(0.0, 1.0) : 0);
      return MouseRegion(
        onHover: total > 0 ? (e) => setState(() => hover = _at(e.localPosition.dx, width)) : null,
        onExit: (_) => setState(() => hover = null),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // Not the trackpad: a two-finger scroll here is for the volume, not a seek to the pointer.
          supportedDevices: const {PointerDeviceKind.mouse, PointerDeviceKind.touch, PointerDeviceKind.stylus},
          onTapUp: total > 0 ? (e) => widget.onSeek?.call(_at(e.localPosition.dx, width)) : null,
          onHorizontalDragStart: total > 0 ? (e) => _drag(e.localPosition.dx, width) : null,
          onHorizontalDragUpdate: total > 0 ? (e) => _drag(e.localPosition.dx, width) : null,
          onHorizontalDragEnd: total > 0
              ? (_) {
                  final t = drag;
                  drag = null;
                  if (t != null) widget.onSeek?.call(t);
                }
              : null,
          child: SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _TrackPainter(
                        fraction: (d) => (x(d) - inset) / math.max(1, width - inset * 2),
                        position: widget.position,
                        buffered: widget.buffered,
                        target: widget.target,
                        focused: widget.focused,
                      ),
                    ),
                  ),
                ),
                if (preview != null && total > 0)
                  _Bubble(
                    x: x(preview),
                    width: width,
                    time: preview,
                    delta: widget.target == null ? null : preview - widget.position,
                    segment: widget.segments.where((s) => s.contains(preview, widget.duration)).firstOrNull,
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// A small label over the marker: where you'll land, and the part of the show it's in.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.x, required this.width, required this.time, this.delta, this.segment});
  final double x, width;
  final Duration time;
  final Duration? delta;
  final Segment? segment;

  static const bubbleWidth = 120.0;

  @override
  Widget build(BuildContext context) {
    final left = (x - bubbleWidth / 2).clamp(0.0, math.max(0.0, width - bubbleWidth)).toDouble();
    return Positioned(
      left: left,
      bottom: _TimelineState.height / 2 + 10,
      width: bubbleWidth,
      child: IgnorePointer(
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xe6070c09), borderRadius: BorderRadius.circular(8)),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: clockText(time)),
                  if (segment != null) TextSpan(text: '  ${segment!.label}', style: text(11, color: green, weight: FontWeight.w600)),
                ],
              ),
              maxLines: 1,
              style: text(13, weight: FontWeight.w600, spacing: .2),
            ),
          ),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  _TrackPainter({required this.fraction, required this.position, required this.buffered, required this.target, required this.focused});
  final double Function(Duration) fraction;
  final Duration position, buffered;
  final Duration? target;
  final bool focused;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = _TimelineState.inset;
    final w = size.width - inset * 2, cy = size.height / 2, h = focused || target != null ? 4.0 : 3.0;
    double px(Duration d) => inset + w * fraction(d).clamp(0.0, 1.0);
    RRect bar(double from, double to) => RRect.fromLTRBR(from, cy - h / 2, math.max(from, to), cy + h / 2, Radius.circular(h / 2));

    canvas.drawRRect(bar(inset, inset + w), Paint()..color = const Color(0x40f4f8f1));
    canvas.drawRRect(bar(inset, px(buffered)), Paint()..color = const Color(0x40f4f8f1));
    final now = px(position), t = target;
    // Scrubbing back dims the part you'd rewind over; scrubbing forward tints the part you'd skip.
    canvas.drawRRect(bar(inset, t == null ? now : math.min(now, px(t))), Paint()..color = green);
    if (t == null) {
      if (focused) canvas.drawCircle(Offset(now, cy), 10, Paint()..color = green.withValues(alpha: .3));
      canvas.drawCircle(Offset(now, cy), focused ? 6 : 4.5, Paint()..color = green);
      return;
    }
    // Scrubbing: the stretch you're about to jump over, a tick where you are, and the thumb where you'll land.
    final to = px(t);
    canvas.drawRRect(bar(math.min(now, to), math.max(now, to)), Paint()..color = green.withValues(alpha: .45));
    canvas.drawRRect(RRect.fromLTRBR(now - 1, cy - 5, now + 1, cy + 5, const Radius.circular(1)), Paint()..color = white);
    canvas.drawCircle(Offset(to, cy), 10, Paint()..color = green.withValues(alpha: .3));
    canvas.drawCircle(Offset(to, cy), 6, Paint()..color = green);
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.position != position || old.buffered != buffered || old.target != target || old.focused != focused;
}
