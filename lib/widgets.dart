import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'artwork_cache.dart';
import 'catalog.dart';
import 'main.dart' show currentPage;
import 'remote_navigation.dart';
import 'routes.dart';
import 'store.dart';
import 'show_all.dart';
import 'theme.dart';

/// Focus or hover lifts the child like a hovering UFO: slight scale, gentle bob.
class Lift extends StatefulWidget {
  const Lift({super.key, required this.builder, this.onTap, this.onKey, this.focusNode, this.autofocus = false, this.scale = 1.045, this.onFocus, this.focusOnHover = false, this.focusOnTap = false});
  final Widget Function(BuildContext context, bool active) builder;
  final VoidCallback? onTap;
  final KeyEventResult Function(KeyEvent event)? onKey;
  final FocusNode? focusNode;
  final bool autofocus;
  final double scale;
  final ValueChanged<bool>? onFocus;
  final bool focusOnHover;

  /// Takes focus when clicked, so coming back from what it opened lands here.
  final bool focusOnTap;

  @override
  State<Lift> createState() => _LiftState();
}

class _LiftState extends State<Lift> with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  bool _focused = false, _hovered = false;
  bool get _active => widget.focusOnHover ? _focused : _focused || _hovered;

  void _update() {
    // The bob would keep a TV redrawing every frame for as long as anything has focus, so the TV just lifts.
    if (_active && !Platform.isAndroid) {
      _bob.repeat(reverse: true);
    } else {
      _bob.stop();
      _bob.value = 0;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _bob.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: widget.focusNode,
      autofocus: widget.autofocus,
      onFocusChange: (f) {
        _focused = f;
        widget.onFocus?.call(f);
        _update();
      },
      onKeyEvent: (node, event) {
        final custom = widget.onKey?.call(event);
        if (custom != null && custom != KeyEventResult.ignored) return custom;
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.numpadEnter ||
                event.logicalKey == LogicalKeyboardKey.space)) {
          widget.onTap?.call();
          return widget.onTap == null ? KeyEventResult.ignored : KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Builder(builder: (focusContext) => MouseRegion(
        cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        onEnter: (_) {
          if (widget.focusOnHover) Focus.of(focusContext).requestFocus();
          _hovered = true;
          _update();
        },
        onExit: (_) {
          _hovered = false;
          _update();
        },
        child: GestureDetector(
          onTap: widget.onTap == null
              ? null
              : () {
                  if (widget.focusOnTap) Focus.of(focusContext).requestFocus();
                  widget.onTap!();
                },
          behavior: HitTestBehavior.opaque,
          child: AnimatedBuilder(
            animation: _bob,
            builder: (context, child) => Transform.translate(
              offset: Offset(0, _active ? -2 - 3 * Curves.easeInOut.transform(_bob.value) : 0),
              child: AnimatedScale(scale: _active ? widget.scale : 1, duration: const Duration(milliseconds: 190), child: child),
            ),
            child: widget.builder(context, _active),
          ),
        ),
      )),
    );
  }
}

/// Keep the reflection on the artwork, independent of title and caption height.
class GlassHighlight extends StatelessWidget {
  const GlassHighlight({super.key, required this.active, this.rail = false});
  final bool active, rail;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: AnimatedOpacity(
        opacity: active ? 1 : 0,
        duration: const Duration(milliseconds: 155),
        child: CustomPaint(painter: UfoSpotlight(rail: rail)),
      ),
    ),
  );
}

/// Thin specular edges. No backdrop sampling, blur filter or animation loop.
class UfoSpotlight extends CustomPainter {
  const UfoSpotlight({this.rail = false});
  final bool rail;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    if (w < 4 || h < 4) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(rail ? 14 : 7));
    final paint = Paint();
    canvas.save();
    canvas.clipRRect(shape);
    // A small wash of reflected light fades out before reaching the artwork.
    final band = Rect.fromLTWH(0, 0, w, rail ? h * .45 : 16);
    paint.shader = const LinearGradient(
      begin: Alignment.topCenter, end: Alignment.bottomCenter,
      colors: [Color(0x21efffdf), Color(0x07e9ffdb), Color(0x00ffffff)],
      stops: [0, .22, 1],
    ).createShader(band);
    canvas.drawRect(band, paint);
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..shader = const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0x98f4ffe7), Color(0x40c9ff90), Color(0x24ebffe2), Color(0x68ccff95)],
        stops: [0, .28, .68, 1],
      ).createShader(rect);
    canvas.drawRRect(shape.deflate(.6), paint);
    // A pale glint at the crown and a smaller green reflection at the foot.
    for (final top in [true, false]) {
      final y = top ? .9 : h - .85;
      final half = w * (top ? .32 : .23);
      final start = Offset(w / 2 - half, y), end = Offset(w / 2 + half, y);
      paint
        ..strokeWidth = top ? 1.8 : 1.4
        ..shader = LinearGradient(
          colors: [const Color(0x00bdff59), top ? const Color(0xffefffcd) : const Color(0x9fbdff59), const Color(0x00bdff59)],
        ).createShader(Rect.fromPoints(start, end.translate(0, 1)));
      canvas.drawLine(start, end, paint);
    }
    canvas.restore();
    if (!rail) {
      final foot = Rect.fromCenter(center: Offset(w / 2, h + 1.5), width: w * .61, height: 5);
      paint
        ..style = PaintingStyle.fill
        ..shader = const LinearGradient(colors: [Color(0x00bdff59), Color(0x2cbdff59), Color(0x00bdff59)]).createShader(foot);
      canvas.drawOval(foot, paint);
    }
  }

  @override
  bool shouldRepaint(UfoSpotlight oldDelegate) => oldDelegate.rail != rail;
}

class Pill extends StatelessWidget {
  const Pill({super.key, this.label, this.icon, this.primary = false, required this.onTap, this.focusNode, this.autofocus = false, this.onKey, this.tooltip, this.height = 46, this.focusOnly = false});
  final String? label;
  final IconData? icon;
  final bool primary, autofocus;
  final VoidCallback onTap;
  final FocusNode? focusNode;
  final KeyEventResult Function(KeyEvent event)? onKey;
  final String? tooltip;
  final double height;
  final bool focusOnly;

  @override
  Widget build(BuildContext context) {
    final pill = Lift(
      onTap: onTap,
      focusNode: focusNode,
      autofocus: autofocus,
      onKey: onKey,
      focusOnHover: focusOnly,
      builder: (context, active) {
        final emphasized = active || (primary && !focusOnly);
        final fg = emphasized ? ink : white;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: height,
          width: label == null ? height : null,
          padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 22),
          decoration: BoxDecoration(color: active ? const Color(0xffd5ff91) : (primary && !focusOnly ? green : const Color(0xcc202b23)), borderRadius: BorderRadius.circular(height / 2)),
          child: Row(
            mainAxisSize: label == null ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) Icon(icon, size: label == null ? 24 : 20, color: fg),
              if (icon != null && label != null) const SizedBox(width: 8),
              if (label != null)
                Text(
                  label!,
                  style: text(14, color: fg, weight: FontWeight.w500),
                ),
            ],
          ),
        );
      },
    );
    return tooltip == null ? pill : Tooltip(message: tooltip!, waitDuration: const Duration(milliseconds: 600), child: pill);
  }
}

/// Back, on the page itself, so nobody has to open the sidebar to leave a screen.
class PageBack extends StatelessWidget {
  const PageBack({super.key, this.onTap});

  /// Defaults to closing the screen.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pill(
    icon: Icons.arrow_back_rounded,
    tooltip: 'Back',
    height: 44,
    onTap: onTap ?? () => leavePage(context),
  );
}

class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 27});
  final double size;
  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/dremio-mark.svg', height: size, width: size * 48 / 56);
}

/// The launch logo bobbing and rocking over its glow. Geometry matches the Android launch drawable so the hand-off doesn't jump.
class HoverLogo extends StatefulWidget {
  const HoverLogo({super.key});
  @override
  State<HoverLogo> createState() => _HoverLogoState();
}

class _HoverLogoState extends State<HoverLogo> with SingleTickerProviderStateMixin {
  late final clock = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  final watch = Stopwatch()..start();

  @override
  void dispose() {
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: clock,
    builder: (context, _) {
      final ms = watch.elapsedMilliseconds;
      final bob = math.sin(ms / 1800 * 2 * math.pi), rock = math.sin(ms / 2600 * 2 * math.pi);
      return SizedBox(
        width: 72,
        height: 108,
        child: Stack(
          children: [
            Positioned(
              left: 21,
              right: 21,
              top: 99.3,
              height: 5.4,
              child: Transform.scale(
                scaleX: 1 - .2 * bob,
                child: const DecoratedBox(
                  decoration: BoxDecoration(color: Color(0x33bdff59), borderRadius: BorderRadius.all(Radius.elliptical(15, 2.7))),
                ),
              ),
            ),
            Positioned.fill(
              child: Transform.translate(
                offset: Offset(0, -4.5 * bob),
                child: Transform.rotate(
                  angle: 6 * rock * math.pi / 180,
                  child: const Center(child: Logo(size: 84)),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// A green arc with a fading tail, spinning.
class Swirl extends StatefulWidget {
  const Swirl({super.key, this.size = 44});
  final double size;
  @override
  State<Swirl> createState() => _SwirlState();
}

class _SwirlState extends State<Swirl> with SingleTickerProviderStateMixin {
  late final spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();

  @override
  void dispose() {
    spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
    turns: spin,
    child: CustomPaint(size: Size.square(widget.size), painter: _SwirlPainter()),
  );
}

class _SwirlPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 3.5;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..shader = const SweepGradient(colors: [Color(0x00bdff59), green], stops: [0.1, 0.85]).createShader(rect);
    canvas.drawArc(rect, 0.35, 5.2, false, paint);
  }

  @override
  bool shouldRepaint(_SwirlPainter oldDelegate) => false;
}

class Artwork extends StatelessWidget {
  const Artwork(this.url, {super.key, this.width, this.radius = 7, this.fit = BoxFit.cover, this.alignment = Alignment.center});
  final String url;
  final double? width;
  final double radius;
  final BoxFit fit;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final decodeWidth = width ?? MediaQuery.sizeOf(context).width;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: artwork,
        child: url.startsWith('https://')
            ? Image(
                image: artworkProvider(url, decodeWidth, ratio),
                fit: fit,
                alignment: alignment,
                width: double.infinity,
                height: double.infinity,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.expand(),
                frameBuilder: (context, child, frame, sync) => sync ? child : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: const Duration(milliseconds: 260), child: child),
              )
            : const SizedBox.expand(),
      ),
    );
  }
}

String posterOf(Meta m) => str(m, 'poster').startsWith('https://') ? str(m, 'poster') : str(m, 'background');

/// Meta keys for a short line (and optional avatar) under a poster, e.g. a friend's rating in Orbit.
const posterNoteKey = 'posterNote', posterAvatarKey = 'posterAvatar';

class PosterCard extends StatelessWidget {
  const PosterCard({super.key, required this.meta, required this.width, required this.onOpen, this.showEpisode = false, this.focusNode, this.autofocus = false, this.onKey, this.focusOnTap = false});
  final FocusNode? focusNode;
  final bool autofocus, focusOnTap;
  final KeyEventResult Function(KeyEvent)? onKey;
  final bool showEpisode;
  final Meta meta;
  final double width;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(valueListenable: Store.instance.playbackChanges, builder: (context, _, _) => _buildCard(context));

  Widget _buildCard(BuildContext context) {
    final progress = Store.instance.progress(meta);
    final saved = Store.instance.saved(meta);
    return SizedBox(
      width: width,
      child: Lift(
        onTap: onOpen,
        focusOnTap: focusOnTap,
        focusNode: focusNode,
        autofocus: autofocus,
        onKey: onKey,
        builder: (context, active) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: width * 1.48,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(child: Artwork(posterOf(meta), width: width)),
                  if (progress.hasProgress)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(7)),
                        child: LinearProgressIndicator(
                          key: ValueKey('poster-progress:${str(meta, "id")}'),
                          value: progress.fraction,
                          minHeight: 4,
                          color: green,
                          backgroundColor: const Color(0xb0070c09),
                        ),
                      ),
                    ),
                  if (saved)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(color: const Color(0xe6070c09), borderRadius: BorderRadius.circular(11)),
                        child: const Icon(Icons.check, size: 14, color: green),
                      ),
                    ),
                  GlassHighlight(active: active),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              str(meta, 'name'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text(13, color: active ? white : const Color(0xffcdd8cd)),
            ),
            if (meta[posterNoteKey] is String) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  if ('${meta[posterAvatarKey] ?? ''}'.isNotEmpty) ...[
                    ClipOval(child: SizedBox(width: 16, height: 16, child: Artwork('${meta[posterAvatarKey]}', width: 16, radius: 8))),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      '${meta[posterNoteKey]}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text(11, color: muted),
                    ),
                  ),
                ],
              ),
            ],
            if (showEpisode && str(meta, 'type') == 'series' && progress.videoId.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                progress.episodeLabel,
                key: ValueKey('poster-episode:${str(meta, "id")}'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text(11, color: muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A titled horizontal row of posters, with arrow buttons for mouse users.
class Shelf extends StatefulWidget {
  const Shelf({super.key, required this.title, required this.items, required this.onOpen, this.filter = true, this.wheel = false, this.continueWatching = false, this.more, this.onReturn});
  final Iterable<Meta> Function()? more;

  /// Runs when the "Show all" grid closes, so a row can pick up what was watched from it.
  final VoidCallback? onReturn;
  final String title;
  final List<Meta> items;
  final void Function(Meta) onOpen;
  final bool filter, continueWatching;

  /// Lets a vertical mouse wheel scroll the row sideways, handing back to the page at either end.
  final bool wheel;

  @override
  State<Shelf> createState() => _ShelfState();
}

class _ShelfState extends State<Shelf> {
  final _scroll = ScrollController();
  final _all = ShelfActionNode();
  FocusNode? _last;
  final _row = FocusNode(canRequestFocus: false, skipTraversal: true, debugLabel: 'Shelf');
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    _all.dispose();
    _row.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onFocus() {
    final focused = FocusManager.instance.primaryFocus;
    if (focused == null || !focused.ancestors.contains(_row)) return;
    _last = focused;
    _reveal(focused);
  }

  void _returned() {
    if (mounted) setState(() {});
    widget.onReturn?.call();
  }

  /// From "Show all" back to the poster you came from, or the first one in view.
  void _focusRow() {
    final cards = _cards(_row);
    if (cards.isEmpty) return;
    final target = cards.contains(_last) ? _last! : cards.firstWhere((n) => n.rect.left >= railWidth, orElse: () => cards.first);
    target.requestFocus();
  }

  void _page(int direction) {
    final width = _scroll.position.viewportDimension * .8;
    _scroll.animateTo((_scroll.offset + direction * width).clamp(0, _scroll.position.maxScrollExtent), duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
  }

  void _wheel(PointerSignalEvent e) {
    if (!widget.wheel || e is! PointerScrollEvent || e.scrollDelta.dy == 0 || !_scroll.hasClients) {
      return;
    }
    final p = _scroll.position;
    final target = (p.pixels + e.scrollDelta.dy * 2).clamp(p.minScrollExtent, p.maxScrollExtent);
    if (target == p.pixels) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (_) => _scroll.jumpTo(target));
  }

  List<FocusNode> _cards(FocusNode row) =>
      row.traversalDescendants.where((n) => n.context != null && n.canRequestFocus && !n.skipTraversal && n.traversalDescendants.isEmpty).toList()..sort((a, b) => a.rect.left.compareTo(b.rect.left));

  /// Keeps the focused poster in the open page, not under the rail or off the right edge.
  void _reveal(FocusNode node) {
    if (!_scroll.hasClients || node.context == null) return;
    final box = node.context!.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final left = box.localToGlobal(Offset.zero).dx;
    final right = left + box.size.width;
    final minLeft = railWidth + 12;
    final maxRight = MediaQuery.sizeOf(context).width - 16;
    var delta = 0.0;
    if (left < minLeft) delta = left - minLeft;
    if (right - delta > maxRight) delta = right - maxRight;
    if (delta == 0) return;
    _scroll.animateTo((_scroll.offset + delta).clamp(0.0, _scroll.position.maxScrollExtent), duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
  }

  KeyEventResult _rowKey(FocusNode row, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.contextMenu || event.logicalKey == LogicalKeyboardKey.keyA) {
      if (event is KeyDownEvent) _all.requestFocus();
      return KeyEventResult.handled;
    }
    final right = event.logicalKey == LogicalKeyboardKey.arrowRight;
    if (!right && event.logicalKey != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    final cards = _cards(row);
    final index = cards.indexWhere((n) => n.hasPrimaryFocus);
    if (index < 0) return KeyEventResult.ignored;
    if (!right && index == 0) {
      if (Actions.maybeFind<OpenSidebarIntent>(context) == null) return KeyEventResult.ignored;
      Actions.invoke(context, const OpenSidebarIntent());
    } else {
      cards[(index + (right ? 1 : -1)).clamp(0, cards.length - 1)].requestFocus();
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.filter ? Catalog.instance.playable(widget.items) : widget.items;
    final items = all.take(20).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final width = posterWidth(context);
    final height = width * 1.48 + 34 + (widget.continueWatching || widget.items.any((m) => m[posterNoteKey] is String) ? 20 : 0);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(gutter(context), 2, 36, 0),
            child: ShelfHeading(title: widget.title, items: all, more: widget.more, button: _all, onRow: _focusRow, onReturn: _returned, continueWatching: widget.continueWatching),
          ),
          SizedBox(
            height: height + 12,
            child: Stack(
              children: [
                Listener(
                  onPointerSignal: _wheel,
                  child: Focus(
                    focusNode: _row,
                    onKeyEvent: _rowKey,
                    child: SingleChildScrollView(
                      // Rows far off screen are discarded; this brings each back where it was scrolled to.
                      key: PageStorageKey('${currentPage.value}/${widget.title}'),
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      clipBehavior: Clip.none,
                      padding: EdgeInsets.fromLTRB(gutter(context), 8, gutter(context), 8),
                      child: Row(
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            if (i > 0) const SizedBox(width: 14),
                            PosterCard(meta: items[i], width: width, showEpisode: widget.continueWatching, focusOnTap: true, onOpen: () => widget.onOpen(items[i])),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (_hover) ...[
                  // Clear of the sidebar, which would take the click.
                  Positioned(
                    left: railWidth + 6,
                    top: 16,
                    bottom: 52,
                    child: _Arrow(icon: Icons.chevron_left, onTap: () => _page(-1)),
                  ),
                  Positioned(
                    right: 6,
                    top: 16,
                    bottom: 52,
                    child: _Arrow(icon: Icons.chevron_right, onTap: () => _page(1)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Center(
    child: ExcludeFocus(
      child: Lift(
        onTap: onTap,
        builder: (context, active) => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: active ? white : const Color(0xd9121c15), shape: BoxShape.circle),
          child: Icon(icon, color: active ? ink : white),
        ),
      ),
    ),
  );
}

/// Width of the collapsed side rail.
const double railWidth = 76;

double gutter(BuildContext context) => railWidth + (MediaQuery.sizeOf(context).width < 900 ? 28 : 48);

/// Height reserved for one shelf in the browse list. Keep in sync with [Shelf]'s layout.
double shelfRowExtent(BuildContext context, {bool extra = false}) => posterWidth(context) * 1.48 + 70 + (extra ? 20 : 0) + MediaQuery.textScalerOf(context).scale(20) * 1.3;

double posterWidth(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return w < 1100
      ? 116
      : w < 1500
      ? 150
      : 170;
}

class PosterGrid extends StatelessWidget {
  const PosterGrid({super.key, required this.items, required this.onOpen});
  final List<Meta> items;
  final void Function(Meta) onOpen;
  @override
  Widget build(BuildContext context) {
    final width = posterWidth(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gutter(context), vertical: 12),
      child: Wrap(
        spacing: 14,
        runSpacing: 26,
        children: [for (final m in items) PosterCard(meta: m, width: width, focusOnTap: true, onOpen: () => onOpen(m))],
      ),
    );
  }
}
