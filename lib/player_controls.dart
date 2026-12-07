import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';
import 'theme.dart';
import 'widgets.dart';

/// The light green a focused control turns, as on keys and pills.
const _focused = Color(0xffd5ff91);

/// A compact player control: an icon, optionally with a short label. Clear until focused, then light green,
/// so the row under the timeline stays quiet over the picture.
class PlayerButton extends StatelessWidget {
  const PlayerButton({super.key, required this.icon, required this.onTap, this.label, this.focusNode, this.onKey, this.tooltip, this.badge = false});
  final IconData icon;
  final String? label, tooltip;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final KeyEventResult Function(KeyEvent event)? onKey;

  /// A small green dot in the corner, for a setting that's on (Dialogue boost on the volume button).
  final bool badge;

  @override
  Widget build(BuildContext context) {
    final button = Lift(
      focusNode: focusNode,
      onTap: onTap,
      onKey: onKey,
      scale: 1.06,
      builder: (context, active) => Stack(
        clipBehavior: Clip.none,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            height: 34,
            constraints: const BoxConstraints(minWidth: 34),
            padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: active ? _focused : Colors.transparent, borderRadius: BorderRadius.circular(17)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 19, color: active ? ink : white),
                if (label != null) ...[
                  const SizedBox(width: 7),
                  Text(label!, style: text(13, color: active ? ink : white, weight: FontWeight.w500)),
                ],
              ],
            ),
          ),
          if (badge)
            Positioned(
              top: 3,
              right: label == null ? 3 : 6,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: green, shape: BoxShape.circle, border: Border.all(color: ink, width: 1.5)),
              ),
            ),
        ],
      ),
    );
    return desktop && tooltip != null ? Tooltip(message: tooltip!, child: button) : button;
  }
}

/// Audio and subtitle tracks side by side in a panel over the right of the picture. Up/Down move in a
/// column, Left/Right switch columns, Select picks (the panel stays open), Back closes it (the player handles Back).
class TrackPanel extends StatefulWidget {
  const TrackPanel({
    super.key,
    required this.audio,
    required this.audioSelected,
    required this.subtitles,
    required this.subtitleSelected,
    required this.onAudio,
    required this.onSubtitle,
    required this.onClose,
  });
  final List<String> audio, subtitles;
  final int audioSelected, subtitleSelected;
  final ValueChanged<int> onAudio, onSubtitle;
  final VoidCallback onClose;

  @override
  State<TrackPanel> createState() => _TrackPanelState();
}

class _TrackPanelState extends State<TrackPanel> {
  late final audioFocus = List.generate(widget.audio.length, (i) => FocusNode(debugLabel: 'Audio $i'));
  late final subtitleFocus = List.generate(widget.subtitles.length, (i) => FocusNode(debugLabel: 'Subtitle $i'));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final start = audioFocus.isNotEmpty ? audioFocus[widget.audioSelected.clamp(0, audioFocus.length - 1)] : subtitleFocus.firstOrNull;
      start?.requestFocus();
    });
  }

  @override
  void dispose() {
    for (final n in [...audioFocus, ...subtitleFocus]) {
      n.dispose();
    }
    super.dispose();
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final inAudio = audioFocus.any((n) => n.hasPrimaryFocus);
    final column = inAudio ? audioFocus : subtitleFocus;
    final at = column.indexWhere((n) => n.hasPrimaryFocus);
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      if (at >= 0) {
        final next = (at + (k == LogicalKeyboardKey.arrowUp ? -1 : 1)).clamp(0, column.length - 1);
        column[next].requestFocus();
        final ctx = column[next].context;
        if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 120), alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft && !inAudio && audioFocus.isNotEmpty) {
      audioFocus[widget.audioSelected.clamp(0, audioFocus.length - 1)].requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight && inAudio && subtitleFocus.isNotEmpty) {
      subtitleFocus[widget.subtitleSelected.clamp(0, subtitleFocus.length - 1)].requestFocus();
      return KeyEventResult.handled;
    }
    return k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  Widget _column(String title, List<String> names, int selected, List<FocusNode> nodes, ValueChanged<int> pick) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 12, bottom: 10),
          child: Text(title, style: text(17, weight: FontWeight.w500)),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(2, 2, 6, 20),
            children: [
              for (var i = 0; i < names.length; i++)
                _TrackRow(name: names[i], selected: i == selected, focusNode: nodes[i], onTap: () => pick(i)),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = (size.width * .52).clamp(400.0, 620.0);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(onTap: widget.onClose, child: const ColoredBox(color: Color(0x8c000000))),
        ),
        Positioned(
          top: 0,
          bottom: 0,
          right: 0,
          width: width,
          child: Focus(
            onKeyEvent: _key,
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xf5121c15),
                border: Border(left: BorderSide(color: Color(0x1ff4f8f1))),
              ),
              padding: const EdgeInsets.fromLTRB(18, 30, 16, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _column('Audio', widget.audio, widget.audioSelected, audioFocus, widget.onAudio),
                  const SizedBox(width: 14),
                  _column('Subtitles', widget.subtitles, widget.subtitleSelected, subtitleFocus, widget.onSubtitle),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({required this.name, required this.selected, required this.focusNode, required this.onTap});
  final String name;
  final bool selected;
  final FocusNode focusNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    onTap: onTap,
    scale: 1.02,
    builder: (context, active) => AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: 40,
      margin: const EdgeInsets.only(bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: active ? _focused : Colors.transparent, borderRadius: BorderRadius.circular(11)),
      child: Row(
        children: [
          SizedBox(width: 24, child: selected ? Icon(Icons.check_rounded, size: 17, color: active ? ink : green) : null),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text(13.5, color: active ? ink : (selected ? green : white), weight: selected ? FontWeight.w600 : FontWeight.w400),
            ),
          ),
        ],
      ),
    ),
  );
}
