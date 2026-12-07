import 'dart:math' as math;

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
  static const inset = 14.0, height = 30.0;
  Duration? hover;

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
          onTapUp: total > 0 ? (e) => widget.onSeek?.call(_at(e.localPosition.dx, width)) : null,
          onHorizontalDragUpdate: total > 0 ? (e) => widget.onScrub?.call(_at(e.localPosition.dx, width)) : null,
          onHorizontalDragEnd: total > 0
              ? (_) {
                  final t = widget.target;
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

class _Bubble extends StatelessWidget {
  const _Bubble({required this.x, required this.width, required this.time, this.delta, this.segment});
  final double x, width;
  final Duration time;
  final Duration? delta;
  final Segment? segment;

  static const bubbleWidth = 138.0;

  @override
  Widget build(BuildContext context) {
    final left = (x - bubbleWidth / 2).clamp(0.0, math.max(0.0, width - bubbleWidth)).toDouble();
    final sign = (delta ?? Duration.zero).isNegative ? '−' : '+';
    return Positioned(
      left: left,
      bottom: _TimelineState.height / 2 + 14,
      width: bubbleWidth,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: const Color(0xeb121c15),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0x33bdff59)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(clockText(time), style: text(22, weight: FontWeight.w500, spacing: .3)),
              if (delta != null || segment != null) const SizedBox(height: 3),
              if (delta != null || segment != null)
                Text(
                  [if (delta != null) '$sign${clockText(delta!)}', if (segment != null) segment!.label].join('  ·  '),
                  maxLines: 1,
                  style: text(12.5, color: delta != null ? green : muted, weight: FontWeight.w500),
                ),
            ],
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
    final w = size.width - inset * 2, cy = size.height / 2, h = focused || target != null ? 5.0 : 3.0;
    double px(Duration d) => inset + w * fraction(d).clamp(0.0, 1.0);
    RRect bar(double from, double to) => RRect.fromLTRBR(from, cy - h / 2, math.max(from, to), cy + h / 2, Radius.circular(h / 2));

    canvas.drawRRect(bar(inset, inset + w), Paint()..color = const Color(0x40f4f8f1));
    canvas.drawRRect(bar(inset, px(buffered)), Paint()..color = const Color(0x40f4f8f1));
    final now = px(position), t = target;
    // Scrubbing back dims the part you'd rewind over; scrubbing forward tints the part you'd skip.
    canvas.drawRRect(bar(inset, t == null ? now : math.min(now, px(t))), Paint()..color = green);
    if (t == null) {
      if (focused) canvas.drawCircle(Offset(now, cy), 14, Paint()..color = green.withValues(alpha: .3));
      canvas.drawCircle(Offset(now, cy), focused ? 8 : 6, Paint()..color = green);
      return;
    }
    // Scrubbing: the stretch you're about to jump over, a tick where you are, and the thumb where you'll land.
    final to = px(t);
    canvas.drawRRect(bar(math.min(now, to), math.max(now, to)), Paint()..color = green.withValues(alpha: .45));
    canvas.drawRRect(RRect.fromLTRBR(now - 1.5, cy - 7, now + 1.5, cy + 7, const Radius.circular(1.5)), Paint()..color = white);
    canvas.drawLine(Offset(to, cy - 14), Offset(to, cy), Paint()
      ..color = const Color(0x66bdff59)
      ..strokeWidth = 2);
    canvas.drawCircle(Offset(to, cy), 14, Paint()..color = green.withValues(alpha: .3));
    canvas.drawCircle(Offset(to, cy), 8, Paint()..color = green);
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.position != position || old.buffered != buffered || old.target != target || old.focused != focused;
}
