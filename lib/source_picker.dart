import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'main.dart';
import 'store.dart';
import 'streams.dart';
import 'theme.dart';
import 'widgets.dart';

/// The light green a focused control turns, as on keys and pills.
const _focused = Color(0xffd5ff91);

String sizeText(double gb) => gb >= 1 ? '${gb.toStringAsFixed(gb >= 10 ? 0 : 1)} GB' : '${(gb * 1024).round()} MB';

/// The order quality filters appear in, best first.
const _qualities = ['4K', '1080p', '720p', '480p', '360p', 'Auto'];

/// A panel over the right side of the player listing every source, best match first, with what each file
/// is. Up/Down move through it, Select switches, Back (handled by the player) closes it.
class SourcePanel extends StatefulWidget {
  const SourcePanel({super.key, required this.choices, required this.current, required this.status, required this.onPick, required this.onClose});
  final List<StreamChoice> choices;

  /// The source playing or being tried, and what to call it ("Playing", "Starting…").
  final int current;
  final String status;
  final void Function(int index) onPick;
  final VoidCallback onClose;

  @override
  State<SourcePanel> createState() => _SourcePanelState();
}

class _SourcePanelState extends State<SourcePanel> {
  String filter = 'All';
  final rowFocus = <int, FocusNode>{};
  final chipFocus = <String, FocusNode>{};
  final list = ScrollController();

  FocusNode row(int i) => rowFocus.putIfAbsent(i, () => FocusNode(debugLabel: 'Source $i'));
  FocusNode chip(String q) => chipFocus.putIfAbsent(q, () => FocusNode(debugLabel: 'Source filter $q'));

  List<String> get filters {
    final present = widget.choices.map((c) => c.quality).toSet();
    final found = _qualities.where(present.contains).toList();
    return found.length > 1 ? ['All', ...found] : const [];
  }

  List<int> get shown => [
    for (var i = 0; i < widget.choices.length; i++)
      if (filter == 'All' || widget.choices[i].quality == filter) i,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final start = widget.current >= 0 && widget.current < widget.choices.length ? widget.current : 0;
      _show(row(start));
    });
  }

  @override
  void dispose() {
    list.dispose();
    for (final n in [...rowFocus.values, ...chipFocus.values]) {
      n.dispose();
    }
    super.dispose();
  }

  /// Focuses a row, scrolling only as far as needed to show it whole.
  void _show(FocusNode node, {bool down = true}) {
    node.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = node.context;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 160),
        alignmentPolicy: down ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    });
  }

  /// Arrows stay inside the panel: the player's own controls would otherwise take them as seeks.
  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final arrows = {LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight};
    if (!arrows.contains(k)) return KeyEventResult.ignored;
    final rows = shown.map(row).toList(), chips = filters.map(chip).toList();
    final at = rows.indexWhere((n) => n.hasPrimaryFocus), onChip = chips.indexWhere((n) => n.hasPrimaryFocus);
    if (onChip >= 0) {
      if (k == LogicalKeyboardKey.arrowLeft && onChip > 0) chips[onChip - 1].requestFocus();
      if (k == LogicalKeyboardKey.arrowRight && onChip < chips.length - 1) chips[onChip + 1].requestFocus();
      if (k == LogicalKeyboardKey.arrowDown && rows.isNotEmpty) _show(rows.first);
    } else if (at >= 0) {
      if (k == LogicalKeyboardKey.arrowDown && at < rows.length - 1) _show(rows[at + 1]);
      if (k == LogicalKeyboardKey.arrowUp) {
        if (at > 0) {
          _show(rows[at - 1], down: false);
        } else if (chips.isNotEmpty) {
          chip(filter).requestFocus();
        }
      }
    } else if (rows.isNotEmpty) {
      _show(rows.first);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = (size.width * .5).clamp(380.0, 560.0);
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: widget.onClose,
            child: const ColoredBox(color: Color(0x8c000000)),
          ),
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
              padding: const EdgeInsets.fromLTRB(20, 26, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const SizedBox(width: 6),
                      Text('Sources', style: text(24, weight: FontWeight.w500, spacing: -.4)),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Text('${widget.choices.length}', style: text(14, color: muted)),
                      ),
                      const Spacer(),
                      if (desktop) Pill(icon: Icons.close_rounded, tooltip: 'Close  (Esc)', height: 38, onTap: widget.onClose),
                    ],
                  ),
                  if (filters.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const SizedBox(width: 6),
                        for (final q in filters) ...[
                          _FilterChip(label: q, on: q == filter, focusNode: chip(q), onTap: () {
                            chip(q).requestFocus();
                            setState(() => filter = q);
                          }),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  Expanded(
                    // Clipped so rows don't scroll over the filters; the inset leaves room for a focused row to grow.
                    // At most 20 rows, all built (not a lazy list), so the source in use can take focus wherever it is.
                    child: SingleChildScrollView(
                      controller: list,
                      padding: const EdgeInsets.fromLTRB(6, 6, 8, 26),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final i in shown)
                            SourceRow(
                              key: ValueKey('source-$i'),
                              choice: widget.choices[i],
                              focusNode: row(i),
                              tag: i == widget.current
                                  ? widget.status
                                  : i == 0
                                  ? 'Best match'
                                  : null,
                              current: i == widget.current,
                              onTap: () => widget.onPick(i),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Store get store => Store.instance;
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.on, required this.focusNode, required this.onTap});
  final String label;
  final bool on;
  final FocusNode focusNode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    onTap: onTap,
    builder: (context, active) => AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active
            ? _focused
            : on
            ? green
            : const Color(0xcc202b23),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: text(13, color: active || on ? ink : const Color(0xffcdd8cd), weight: FontWeight.w500),
      ),
    ),
  );
}

/// One source: quality on the left, then what the file is, quick facts, and the release name.
class SourceRow extends StatelessWidget {
  const SourceRow({super.key, required this.choice, required this.focusNode, required this.onTap, this.tag, this.current = false});
  final StreamChoice choice;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final String? tag;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final info = choice.info;
    final headline = info.summary.isNotEmpty ? info.summary : (info.release.isNotEmpty ? info.release : choice.label);
    final from = [info.addon, info.tracker].where((s) => s.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Lift(
        focusNode: focusNode,
        onTap: onTap,
        scale: 1.015,
        builder: (context, active) {
          final fg = active ? ink : white, soft = active ? const Color(0xff2c3a2f) : muted;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            decoration: BoxDecoration(
              color: active ? _focused : const Color(0xff19241c),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: current && !active ? const Color(0x8096e072) : Colors.transparent),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _QualityBadge(quality: choice.quality, hdr: info.hdr, active: active),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              headline,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text(15, color: fg, weight: FontWeight.w500),
                            ),
                          ),
                          if (tag != null) ...[const SizedBox(width: 8), _Tag(label: tag!, strong: current, active: active)],
                        ],
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        children: [
                          if (info.instant) _Fact(icon: Icons.bolt_rounded, label: 'Instant', active: active, accent: true),
                          if (info.risky) _Fact(icon: Icons.videocam_off_outlined, label: 'Camera copy', active: active),
                          if (choice.sizeGb != null) _Fact(label: sizeText(choice.sizeGb!), active: active),
                          if (info.seeders != null) _Fact(icon: Icons.person_outline_rounded, label: '${info.seeders}', active: active),
                          if (info.languages.isNotEmpty) _Fact(label: info.languages.join(' '), active: active),
                          if (from.isNotEmpty) _Fact(label: from, active: active),
                        ],
                      ),
                      if (info.release.isNotEmpty && info.release != headline) ...[
                        const SizedBox(height: 7),
                        Text(
                          info.release,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text(11.5, color: soft),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _QualityBadge extends StatelessWidget {
  const _QualityBadge({required this.quality, required this.hdr, required this.active});
  final String quality, hdr;
  final bool active;

  @override
  Widget build(BuildContext context) => Container(
    width: 62,
    padding: const EdgeInsets.symmetric(vertical: 9),
    decoration: BoxDecoration(color: active ? const Color(0x1f070c09) : const Color(0xff0e1711), borderRadius: BorderRadius.circular(10)),
    child: Column(
      children: [
        Text(
          quality,
          style: text(quality.length > 3 ? 14 : 17, color: active ? ink : white, weight: FontWeight.w700, spacing: -.2),
        ),
        if (hdr.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            hdr,
            style: text(9.5, color: active ? ink : green, weight: FontWeight.w600, spacing: .6),
          ),
        ],
      ],
    ),
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.strong, required this.active});
  final String label;
  final bool strong, active;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: active
          ? const Color(0x24070c09)
          : strong
          ? green
          : const Color(0x26bdff59),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label.toUpperCase(),
      style: text(9.5, color: active || strong ? ink : green, weight: FontWeight.w700, spacing: .8),
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.active, this.icon, this.accent = false});
  final String label;
  final IconData? icon;
  final bool active, accent;

  @override
  Widget build(BuildContext context) {
    final color = active ? ink : (accent ? green : const Color(0xffcdd8cd));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: active ? const Color(0x1a070c09) : const Color(0xff243027), borderRadius: BorderRadius.circular(7)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 3)],
          Text(
            label,
            style: text(11.5, color: color, weight: accent ? FontWeight.w600 : FontWeight.w400),
          ),
        ],
      ),
    );
  }
}
