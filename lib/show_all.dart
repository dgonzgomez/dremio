import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'browse.dart';
import 'discovery.dart';
import 'main.dart';
import 'remote_navigation.dart';
import 'routes.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

/// Both shelf types use a separate header so Right still stops at the last poster.
class ShelfHeading extends StatefulWidget {
  const ShelfHeading({
    super.key,
    required this.title,
    required this.items,
    this.more,
    this.continueWatching = false,
    this.compact = false,
    this.button,
    this.onPick,
    this.onRow,
    this.onReturn,
  });
  final String title;
  final List<Meta> items;
  final Iterable<Meta> Function()? more;
  final bool continueWatching, compact;
  final FocusNode? button;
  final VoidCallback? onPick;

  /// Returns focus to this row's posters. Without it, the page handles arrows itself.
  final VoidCallback? onRow;

  /// Runs once the grid has closed.
  final VoidCallback? onReturn;

  @override
  State<ShelfHeading> createState() => _ShelfHeadingState();
}

class _ShelfHeadingState extends State<ShelfHeading> {
  late final FocusNode _own = ShelfActionNode();

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  KeyEventResult _key(KeyEvent event) {
    final onRow = widget.onRow;
    if (onRow == null || event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    if (k == LogicalKeyboardKey.arrowRight) return KeyEventResult.handled;
    if (k != LogicalKeyboardKey.arrowDown && k != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    onRow();
    return KeyEventResult.handled;
  }

  Future<void> _open() async {
    final route = ModalRoute.of(context);
    if (route == null || !route.isCurrent || !settled(route)) return;
    // Only expand the catalog on demand. Keep the visible order and don't mutate
    // the set of titles reserved by other rows.
    // Everything the row shows stays, repeats included (a diary can list a film twice).
    final used = <String>{};
    for (final m in widget.items) { reserveTitle(used, m); }
    final all = [...widget.items, ...distinctPicks(widget.more?.call() ?? const <Meta>[], used)];
    if (all.isEmpty) return;
    final previous = FocusManager.instance.primaryFocus;
    await Navigator.of(context).push<void>(
      fade<void>(
        ShelfGrid(title: widget.title, items: all, continueWatching: widget.continueWatching, onPick: widget.onPick),
        name: 'grid/${widget.title}',
      ),
    );
    if (!mounted) return;
    widget.onReturn?.call();
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (previous?.context?.mounted == true && previous!.canRequestFocus) previous.requestFocus();
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: text(widget.compact ? 16 : 20, weight: FontWeight.w500),
        ),
      ),
      Lift(
        focusNode: widget.button ?? _own,
        onKey: _key,
        scale: 1.025,
        onTap: _open,
        builder: (_, active) => Stack(
          children: [
            Container(
              height: 32,
              padding: const EdgeInsets.only(left: 12, right: 6),
              decoration: BoxDecoration(
                color: active ? const Color(0x1abdff59) : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Show all',
                    style: text(14, color: active ? green : const Color(0xffc3d0c5), weight: FontWeight.w500),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 20, color: active ? green : const Color(0xffc3d0c5)),
                ],
              ),
            ),
            GlassHighlight(active: active, rail: true),
          ],
        ),
      ),
    ],
  );
}

class ShelfGrid extends StatefulWidget {
  const ShelfGrid({super.key, required this.title, required this.items, this.continueWatching = false, this.onPick});
  final String title;
  final List<Meta> items;
  final bool continueWatching;
  final VoidCallback? onPick;
  @override
  State<ShelfGrid> createState() => _ShelfGridState();
}

class _ShelfGridState extends State<ShelfGrid> {
  static const double _rim = 12;
  final scroll = ScrollController();
  final back = FocusNode(debugLabel: 'Grid back');
  final nodes = <int, FocusNode>{};
  FocusNode node(int i) => nodes.putIfAbsent(i, () => FocusNode(debugLabel: 'Grid $i'));
  int columns = 1, last = 0, generation = 0;
  double extent = 0;
  late final extra = widget.continueWatching || widget.items.any((m) => m[posterNoteKey] is String);

  @override
  void dispose() {
    scroll.dispose();
    back.dispose();
    for (final n in nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  void move(int i) {
    final token = ++generation;
    if (i < 0) {
      back.requestFocus();
      return;
    }
    last = i;
    final top = (i ~/ columns) * extent;
    final bottom = top + extent;
    if (scroll.hasClients) {
      final view = scroll.position;
      final offset = top < view.pixels ? top : math.max(view.pixels, bottom - view.viewportDimension);
      if (offset != view.pixels) scroll.jumpTo(offset.clamp(0.0, view.maxScrollExtent));
    }
    if (node(i).context?.mounted == true) {
      node(i).requestFocus();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && token == generation && ModalRoute.of(context)?.isCurrent == true && node(i).context?.mounted == true) {
          node(i).requestFocus();
        }
      });
    }
  }

  KeyEventResult step(int i, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = event.logicalKey;
    final end = widget.items.length - 1;
    if (i >= 0) last = i; // Also right after a click or Tab, which don't go through move().
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (i < 0 || i % columns == 0) {
        if (event is KeyDownEvent) Actions.maybeInvoke(nodeContext(i), const OpenSidebarIntent());
      } else {
        move(i - 1);
      }
    } else if (k == LogicalKeyboardKey.arrowRight) {
      if (i >= 0 && i < end && i % columns < columns - 1) move(i + 1);
    } else if (k == LogicalKeyboardKey.arrowUp) {
      if (i >= 0) move(i < columns ? -1 : i - columns);
    } else if (k == LogicalKeyboardKey.arrowDown) {
      if (i < 0) {
        move(last);
      } else if (i ~/ columns < end ~/ columns) {
        move(math.min(i + columns, end));
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  BuildContext nodeContext(int i) => (i < 0 ? back : node(i)).context!;

  Future<void> open(int i) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final m = Map<String, dynamic>.of(widget.items[i])
      ..remove(posterNoteKey)
      ..remove(posterAvatarKey);
    node(i).requestFocus();
    widget.onPick?.call();
    await openDetail(context, m, resumeVideo: widget.continueWatching ? Store.instance.progress(m).videoId : null);
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      setState(() {});
      if (node(i).context?.mounted == true) node(i).requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = gutter(context);
    return Screen(
      child: Padding(
        // The grid clips at its edges, so leave room inside it for the focused poster's lift and rim.
        padding: EdgeInsets.fromLTRB(pad - _rim, 32, 36 - _rim, 0),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: _rim),
              child: Row(
              children: [
                Lift(
                  focusNode: back,
                  onKey: (e) => step(-1, e),
                  onTap: () => leavePage(context),
                  builder: (_, active) => Tooltip(
                    message: 'Back',
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: active ? green : surface,
                      child: Icon(Icons.arrow_back_rounded, color: active ? ink : white),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text(28, weight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 12),
                Text('${widget.items.length} ${widget.items.length == 1 ? "title" : "titles"}', style: text(15, color: muted)),
              ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final room = box.maxWidth - 2 * _rim;
                  final before = (columns, extent);
                  columns = math.max(1, ((room + 16) / (posterWidth(context) + 10)).floor());
                  final width = (room - 16 * (columns - 1)) / columns;
                  extent = width * 1.48 + 54 + (extra ? 24 : 0);
                  if (before.$2 > 0 && before != (columns, extent)) {
                    // Resizing re-flows the rows: keep the focused poster in view, or it is unbuilt and loses focus.
                    final held = nodes.entries.where((e) => e.value.hasPrimaryFocus).firstOrNull?.key;
                    if (held != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) move(held);
                      });
                    }
                  }
                  return GridView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(_rim, 16, _rim, 24),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      crossAxisSpacing: 16,
                      mainAxisExtent: extent,
                    ),
                    itemCount: widget.items.length,
                    itemBuilder: (_, i) => Align(
                      alignment: Alignment.topLeft,
                      child: PosterCard(
                        meta: widget.items[i],
                        width: width,
                        showEpisode: widget.continueWatching,
                        focusNode: node(i),
                        autofocus: i == 0,
                        onKey: (e) => step(i, e),
                        onOpen: () => open(i),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
