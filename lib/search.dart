import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'browse.dart';
import 'catalog.dart';
import 'main.dart';
import 'net.dart';
import 'remote_navigation.dart';
import 'routes.dart';
import 'store.dart';
import 'show_all.dart';
import 'theme.dart';
import 'widgets.dart';

/// One key on the on-screen keyboard. [span] is how many of the 7 columns it covers.
class SearchKey {
  const SearchKey(this.label, {this.value, this.icon, this.span = 1});
  final String label;
  final String? value;
  final IconData? icon;
  final int span;
}

const searchColumns = 7;

/// Letters (or digits and symbols) in 4 rows of 7, plus a row for mode, space, delete and clear.
List<List<SearchKey>> searchKeyRows({bool digits = false}) {
  const letters = "abcdefghijklmnopqrstuvwxyz'-", symbols = '1234567890&:!?.,()#@+/%"*';
  final chars = digits ? '$symbols _'.split('') : letters.split('');
  return [
    for (var r = 0; r < 4; r++) [for (final c in chars.skip(r * searchColumns).take(searchColumns)) SearchKey(c == ' ' ? '␣' : c, value: c)],
    [
      SearchKey(digits ? 'abc' : '123', value: 'mode', span: 2),
      const SearchKey('Space', value: ' ', icon: Icons.space_bar_rounded, span: 3),
      const SearchKey('Delete', value: 'delete', icon: Icons.backspace_outlined),
      const SearchKey('Clear', value: 'clear', icon: Icons.close_rounded),
    ],
  ];
}

/// The key reached by moving from ([row], [col]) one row up or down: the one covering the same column.
(int, int) searchKeyStep(List<List<SearchKey>> rows, int row, int col, int dy) {
  final target = (row + dy).clamp(0, rows.length - 1);
  if (target == row) return (row, col);
  var start = 0;
  for (var c = 0; c < col; c++) {
    start += rows[row][c].span;
  }
  var at = 0;
  for (var c = 0; c < rows[target].length; c++) {
    at += rows[target][c].span;
    if (at > start) return (target, c);
  }
  return (target, rows[target].length - 1);
}

/// Recent searches first, then catalog titles that start with (then contain) the text.
List<String> searchSuggestions(String query, List<String> recent, Iterable<String> titles, {int count = 4}) {
  final q = query.trim().toLowerCase();
  final out = <String>[], seen = <String>{};
  void add(String s) {
    final key = s.toLowerCase();
    if (key == q || !seen.add(key)) return;
    out.add(s);
  }

  if (q.isEmpty) {
    recent.take(count).forEach(add);
    return out;
  }
  for (final s in recent) {
    if (s.toLowerCase().startsWith(q)) add(s);
  }
  final names = titles.toList();
  for (final t in names) {
    if (out.length >= count) break;
    if (t.toLowerCase().startsWith(q)) add(t.toLowerCase());
  }
  for (final t in names) {
    if (out.length >= count) break;
    if (t.toLowerCase().contains(q)) add(t.toLowerCase());
  }
  return out.take(count).toList();
}

/// Which result leads: the best name match among the first few of each kind, preferring titles the
/// app's own catalogs carry (those are the popular ones), then search order.
int searchTopIndex(List<Meta> results, String query, Set<String> known) {
  final q = query.trim().toLowerCase();
  int tier(String name) {
    name = name.toLowerCase();
    if (name == q) return 3;
    if (name.startsWith(q)) return 2;
    return name.split(RegExp(r'[^a-z0-9]+')).any((w) => w.startsWith(q)) ? 1 : 0;
  }

  final seen = <String, int>{};
  var best = 0, bestScore = -1;
  for (var i = 0; i < results.length; i++) {
    final type = str(results[i], 'type');
    seen[type] = (seen[type] ?? 0) + 1;
    if (seen[type]! > 4) continue;
    final score = tier(str(results[i], 'name')) * 2 + (known.contains(str(results[i], 'id')) ? 1 : 0);
    if (score > bestScore) {
      best = i;
      bestScore = score;
    }
  }
  return best;
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.television});
  final bool? television;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  bool get tv => widget.television ?? isTelevision;
  final input = TextEditingController();
  final fieldFocus = FocusNode(debugLabel: 'Search field');
  final resultsScope = FocusNode(debugLabel: 'Search results', canRequestFocus: false, skipTraversal: true);
  final keyFocus = <String, FocusNode>{};
  final suggestionFocus = List.generate(4, (i) => FocusNode(debugLabel: 'Suggestion $i'));
  final topPlay = FocusNode(debugLabel: 'Top result play');
  final resultsScroll = ScrollController();
  final store = Store.instance;

  bool digits = false, tucked = false, loading = false;
  int row = 0, col = 0, serial = 0;
  String filter = 'All';
  List<Meta>? results;
  String? resultsFor;
  Timer? debounce;
  final cache = <String, List<Meta>>{};

  String get query => input.text;
  List<List<SearchKey>> get rows => searchKeyRows(digits: digits);
  FocusNode keyNode(int r, int c) => keyFocus.putIfAbsent('$r:$c', () => FocusNode(debugLabel: 'Key $r:$c'));

  List<String> get recent {
    try {
      final list = jsonDecode(store.getString('search:recent', '[]'));
      return list is List ? list.map((e) => '$e').toList() : const [];
    } catch (_) {
      return const [];
    }
  }

  void _remember(String q) {
    q = q.trim().toLowerCase();
    if (q.length < 2) return;
    final list = [q, ...recent.where((s) => s != q)].take(8).toList();
    store.setString('search:recent', jsonEncode(list));
  }

  late List<String> suggestions = searchSuggestions('', recent, const []);

  @override
  void initState() {
    super.initState();
    input.addListener(_changed);
    resultsScope.addListener(() {
      final inside = resultsScope.hasFocus;
      if (inside != tucked && mounted) setState(() => tucked = inside);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (tv ? keyNode(0, 0) : fieldFocus).requestFocus();
    });
  }

  @override
  void dispose() {
    debounce?.cancel();
    resultsScroll.dispose();
    input.dispose();
    fieldFocus.dispose();
    resultsScope.dispose();
    for (final n in [...keyFocus.values, ...suggestionFocus, topPlay]) {
      n.dispose();
    }
    super.dispose();
  }

  // Typing ---------------------------------------------------------------------

  void _changed() {
    final q = query.trim();
    setState(() {
      suggestions = searchSuggestions(q, recent, [...?results?.map((m) => str(m, 'name')), ...Catalog.instance.all().map((m) => str(m, 'name'))]);
      if (q.length < 2) {
        results = null;
        resultsFor = null;
        loading = false;
      }
    });
    debounce?.cancel();
    if (q.length < 2) return;
    // Results follow the typing, a beat after the last key.
    debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  void _type(String value) {
    final text = query;
    switch (value) {
      case 'mode':
        setState(() => digits = !digits);
        return;
      case 'delete':
        if (text.isNotEmpty) _set(text.substring(0, text.length - 1));
      case 'clear':
        _set('');
      case ' ':
        if (text.isNotEmpty && !text.endsWith(' ')) _set('$text ');
      default:
        _set(text + value);
    }
  }

  void _set(String text) => input.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  Future<List<Meta>> _catalog(String type, String q) async {
    try {
      final metas = (await getJson('$cinemeta/catalog/$type/top/search=${Uri.encodeComponent(q)}.json'))['metas'];
      return [
        for (final m in metas is List ? metas : const [])
          if (m is Map) Map<String, dynamic>.from(m),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _search(String q) async {
    final key = q.toLowerCase();
    final mine = ++serial;
    final hit = cache[key];
    if (hit != null) {
      setState(() {
        results = hit;
        resultsFor = q;
        loading = false;
      });
      return;
    }
    setState(() => loading = true);
    final parts = await Future.wait([_catalog('movie', q), _catalog('series', q)]);
    final found = Catalog.mix(parts[0], parts[1]).where((m) => str(m, 'id').isNotEmpty).toList();
    if (found.isEmpty) {
      found.addAll(Catalog.instance.all().where((m) => str(m, 'name').toLowerCase().contains(key)));
    }
    // Don't remember a search that failed because the connection was down.
    if (parts.any((p) => p.isNotEmpty)) cache[key] = found;
    if (!mounted || mine != serial) return;
    setState(() {
      results = found;
      resultsFor = q;
      loading = false;
      if (q == query.trim()) {
        suggestions = searchSuggestions(q, recent, [...found.map((m) => str(m, 'name')), ...Catalog.instance.all().map((m) => str(m, 'name'))]);
      }
    });
  }

  void _open(Meta m) {
    _remember(query);
    openDetail(context, m);
  }

  void _play(Meta m) {
    _remember(query);
    str(m, 'type') == 'series' ? openDetail(context, m) : play(context, m, str(m, 'id'));
  }

  void _suggest(String s) {
    _set(s);
    _remember(s);
    _search(s.trim());
  }

  // Remote navigation ----------------------------------------------------------

  void _focusKey() {
    if (tucked) setState(() => tucked = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!tv) return fieldFocus.requestFocus();
      final r = row.clamp(0, rows.length - 1), c = col.clamp(0, rows[r].length - 1);
      keyNode(r, c).requestFocus();
    });
    // An idle TV draws no frames on its own, so the callback above would wait for the next key press.
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  List<FocusNode> _resultNodes() =>
      resultsScope.traversalDescendants.where((n) => n.context != null && n.canRequestFocus && !n.skipTraversal && n.traversalDescendants.isEmpty).toList();

  void _focusResults() {
    final nodes = _resultNodes().where((n) => n is! ShelfActionNode).toList()..sort((a, b) => a.rect.top != b.rect.top ? a.rect.top.compareTo(b.rect.top) : a.rect.left.compareTo(b.rect.left));
    // Land on the top result's Play button rather than the filter chips when there is one.
    final target = nodes.contains(topPlay) ? topPlay : nodes.firstOrNull;
    target?.requestFocus();
    if (target == topPlay && resultsScroll.hasClients) resultsScroll.jumpTo(0);
  }

  KeyEventResult _keyKey(int r, int c, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final keys = rows;
    void go(int nr, int nc) {
      row = nr;
      col = nc;
      keyNode(nr, nc).requestFocus();
    }

    if (k == LogicalKeyboardKey.arrowRight) {
      if (c < keys[r].length - 1) {
        go(r, c + 1);
      } else if (_resultNodes().isNotEmpty) {
        row = r;
        col = c;
        _focusResults();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (c > 0) {
        go(r, c - 1);
      } else {
        row = r;
        col = c;
        // The page's own context sits above Screen, which owns this action.
        Actions.maybeInvoke(keyNode(r, c).context ?? context, const OpenSidebarIntent());
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      final down = k == LogicalKeyboardKey.arrowDown;
      if (down && r == keys.length - 1) {
        if (suggestions.isNotEmpty) {
          row = r;
          col = c;
          suggestionFocus.first.requestFocus();
        }
        return KeyEventResult.handled;
      }
      if (!down && r == 0) {
        return KeyEventResult.handled;
      }
      final (nr, nc) = searchKeyStep(keys, r, c, down ? 1 : -1);
      go(nr, nc);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.backspace) {
      _type('delete');
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.space) {
      _type(' ');
      return KeyEventResult.handled;
    }
    // A phone remote app or Bluetooth keyboard can type straight in.
    final ch = e.character;
    if (ch != null &&
        ch.length == 1 &&
        ch.codeUnitAt(0) >= 32 &&
        k != LogicalKeyboardKey.select &&
        k != LogicalKeyboardKey.enter &&
        k != LogicalKeyboardKey.space) {
      _set(query + ch.toLowerCase());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _suggestionKey(int i, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (!tv) {
      if (k == LogicalKeyboardKey.arrowUp) {
        _focusKey();
      } else if (k == LogicalKeyboardKey.arrowDown) {
        _focusResults();
      } else if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
        final next = (i + (k == LogicalKeyboardKey.arrowLeft ? -1 : 1)).clamp(0, suggestions.length - 1);
        suggestionFocus[next].requestFocus();
        final ctx = suggestionFocus[next].context;
        if (ctx != null) Scrollable.ensureVisible(ctx);
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      i == 0 ? _focusKey() : suggestionFocus[i - 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      if (i + 1 < suggestions.length) suggestionFocus[i + 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      if (_resultNodes().isNotEmpty) _focusResults();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      Actions.maybeInvoke(suggestionFocus[i].context ?? context, const OpenSidebarIntent());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Inside the results, arrows move between nearby items; at the left edge they hand back to the keyboard,
  /// and at the top or bottom they stay put instead of wandering into the sidebar.
  KeyEventResult _resultsKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null) return KeyEventResult.ignored;
    final here = primary.rect, nodes = _resultNodes().where((n) => n != primary).toList();
    bool sameRow(Rect r) => r.bottom > here.top + 4 && r.top < here.bottom - 4;
    if (k == LogicalKeyboardKey.contextMenu) {
      // Menu on a poster goes to its row's "Show all", as on the browse pages.
      final above = nodes.where((n) => n is ShelfActionNode && n.rect.bottom <= here.top + 4).toList()..sort((a, b) => b.rect.bottom.compareTo(a.rect.bottom));
      if (e is KeyDownEvent && primary is! ShelfActionNode && primary != topPlay) above.firstOrNull?.requestFocus();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      if (nodes.any((n) => n.rect.right <= here.left + 4 && sameRow(n.rect))) return KeyEventResult.ignored;
      _focusKey();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      return nodes.any((n) => n.rect.left >= here.right - 4 && sameRow(n.rect)) ? KeyEventResult.ignored : KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown) {
      final down = k == LogicalKeyboardKey.arrowDown;
      final next = nodes.where((n) => n is! ShelfActionNode).where((n) => down ? n.rect.top >= here.bottom - 4 : n.rect.bottom <= here.top + 4).toList();
      if (next.isEmpty) {
        if (!tv && !down) _focusKey();
        return KeyEventResult.handled;
      }
      // The nearest row, then the item in it closest to where you are horizontally.
      double gap(FocusNode n) => down ? n.rect.top - here.bottom : here.top - n.rect.bottom;
      final nearest = next.map(gap).reduce((a, b) => a < b ? a : b);
      final rowItems = next.where((n) => gap(n) <= nearest + 24).toList()
        ..sort((a, b) => (a.rect.center.dx - here.center.dx).abs().compareTo((b.rect.center.dx - here.center.dx).abs()));
      rowItems.first.requestFocus();
      final ctx = rowItems.first.context;
      // Scroll just enough to show it, so a row isn't nudged sideways on the way down.
      if (rowItems.first == topPlay && resultsScroll.hasClients) {
        // Back at the top result, show the filters above it again.
        resultsScroll.animateTo(0, duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
      } else if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 160),
          alignmentPolicy: down ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // Layout -----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final keySize = wide ? 46.0 : 36.0, gap = wide ? 6.0 : 5.0;
    final panel = keySize * searchColumns + gap * (searchColumns - 1);
    final resultsPane = Expanded(
      child: ClipRect(
        child: Actions(
          // Leaving a row's first poster with Left goes back to the keyboard, not the sidebar.
          actions: {OpenSidebarIntent: CallbackAction<OpenSidebarIntent>(onInvoke: (_) => _focusKey())},
          child: Focus(focusNode: resultsScope, onKeyEvent: _resultsKey, child: _results()),
        ),
      ),
    );
    if (!tv) {
      return Screen(
        onBack: tucked ? _focusKey : null,
        child: Padding(
          padding: EdgeInsets.fromLTRB(railWidth + 16, wide ? 40 : 22, 0, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PageBack(),
                  // The text field folds away over the results, so give the mouse a way back to it.
                  if (tucked) ...[
                    const SizedBox(height: 10),
                    Pill(icon: Icons.search, tooltip: 'Edit search', height: 44, onTap: _focusKey),
                  ],
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 180),
                alignment: Alignment.topLeft,
                child: SizedBox(
                  key: const ValueKey('search-input'),
                  height: tucked ? 0 : null,
                  child: Offstage(
                    offstage: tucked,
                    child: ExcludeFocus(
                      excluding: tucked,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 24, bottom: 14),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Focus(
                              canRequestFocus: false,
                              onKeyEvent: (_, e) {
                                if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.arrowDown) return KeyEventResult.ignored;
                                if (suggestions.isEmpty) {
                                  _focusResults();
                                } else {
                                  suggestionFocus.first.requestFocus();
                                }
                                return KeyEventResult.handled;
                              },
                              child: _field(),
                            ),
                            if (suggestions.isNotEmpty)
                              SizedBox(
                                height: 42,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  padding: const EdgeInsets.only(top: 8),
                                  children: [for (var i = 0; i < suggestions.length; i++) SizedBox(width: 196, child: _suggestion(i))],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              resultsPane,
            ],
          ),
              ),
            ],
          ),
        ),
      );
    }
    return Screen(
      onBack: tucked ? _focusKey : null,
      child: Padding(
        padding: EdgeInsets.fromLTRB(railWidth + 16, wide ? 40 : 22, 0, 0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              key: const ValueKey('search-keyboard-panel'),
              width: tucked ? 0 : panel,
              child: ClipRect(
                child: IgnorePointer(
                  ignoring: tucked,
                  child: ExcludeFocus(
                    excluding: tucked,
                    child: ExcludeSemantics(
                      excluding: tucked,
                      child: TickerMode(enabled: !tucked, child: _keyboard(keySize, gap)),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedContainer(duration: const Duration(milliseconds: 200), curve: Curves.easeOutCubic, width: tucked ? 0 : (wide ? 36 : 26)),
            resultsPane,
          ],
        ),
      ),
    );
  }

  Widget _keyboard(double keySize, double gap) {
    final keys = rows;
    return OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: 0,
      maxWidth: keySize * searchColumns + gap * (searchColumns - 1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _field(),
          const SizedBox(height: 14),
          for (var r = 0; r < keys.length; r++) ...[
            if (r > 0) SizedBox(height: gap),
            Row(
              children: [
                for (var c = 0; c < keys[r].length; c++) ...[
                  if (c > 0) SizedBox(width: gap),
                  _Key(
                    key: ValueKey('key-${keys[r][c].label}'),
                    data: keys[r][c],
                    width: keySize * keys[r][c].span + gap * (keys[r][c].span - 1),
                    height: keySize * .94,
                    focusNode: keyNode(r, c),
                    onTap: () {
                      row = r;
                      col = c;
                      _type(keys[r][c].value!);
                    },
                    onKey: (e) => _keyKey(r, c, e),
                  ),
                ],
              ],
            ),
          ],
          const SizedBox(height: 14),
          for (var i = 0; i < suggestions.length; i++) _suggestion(i),
        ],
      ),
    );
  }

  Widget _suggestion(int i) => _Suggestion(
    key: ValueKey('suggestion-${suggestions[i]}'),
    text: suggestions[i],
    typed: query.trim().toLowerCase(),
    recent: recent.contains(suggestions[i]),
    focusNode: suggestionFocus[i],
    onTap: () => _suggest(suggestions[i]),
    onKey: (e) => _suggestionKey(i, e),
  );

  Widget _field() {
    final row = Row(
      children: [
        const SizedBox(width: 16),
        const Icon(Icons.search, size: 19, color: white),
        const SizedBox(width: 10),
        Expanded(
          child: !tv
              ? TextField(
                  controller: input,
                  focusNode: fieldFocus,
                  cursorColor: green,
                  style: text(17),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration.collapsed(
                    hintText: 'Movies and series',
                    hintStyle: text(17, color: const Color(0xff5f7464)),
                  ),
                  // Submitting drops focus; with no results yet, keep typing.
                  onSubmitted: (_) => _resultNodes().isEmpty ? fieldFocus.requestFocus() : _focusResults(),
                )
              : Row(
                  children: [
                    Flexible(
                      child: Text(
                        query.isEmpty ? 'Movies and series' : query,
                        key: const ValueKey('tv-query'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text(17, color: query.isEmpty ? const Color(0xff5f7464) : white),
                      ),
                    ),
                    if (query.isNotEmpty) Container(width: 2, height: 20, margin: const EdgeInsets.only(left: 1), color: green),
                  ],
                ),
        ),
        const SizedBox(width: 14),
      ],
    );
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: query.isEmpty ? Colors.transparent : const Color(0x8096e072)),
      ),
      child: row,
    );
  }

  Widget _results() {
    final q = query.trim();
    if (q.length < 2) return _idle();
    final list = results;
    if (list == null || resultsFor?.toLowerCase() != q.toLowerCase() && list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 60),
        child: Column(
          children: [
            const Swirl(size: 36),
            const SizedBox(height: 12),
            Text('Searching…', style: text(14, color: muted)),
          ],
        ),
      );
    }
    final shown = filter == 'All' ? list : list.where((m) => str(m, 'type') == (filter == 'Movies' ? 'movie' : 'series')).toList();
    final local = {for (final m in Catalog.instance.all()) str(m, 'id'): m};
    final lead = shown.isEmpty ? -1 : searchTopIndex(shown, q, local.keys.toSet());
    // Search results are slim; the catalog's copy carries the description, genres and rating.
    final top = lead < 0 ? null : {...shown[lead], ...?local[str(shown[lead], 'id')]};
    final rest = [
      for (var i = 0; i < shown.length; i++)
        if (i != lead) shown[i],
    ];
    final movies = rest.where((m) => str(m, 'type') == 'movie').toList(), series = rest.where((m) => str(m, 'type') == 'series').toList();
    return SingleChildScrollView(
      controller: resultsScroll,
      padding: const EdgeInsets.only(bottom: 48, right: 24),
      clipBehavior: Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final f in const ['All', 'Movies', 'Series']) ...[
                _Chip(label: f, on: filter == f, onTap: () => setState(() => filter = f)),
                const SizedBox(width: 8),
              ],
              if (loading) ...[const SizedBox(width: 6), const Swirl(size: 18)],
            ],
          ),
          const SizedBox(height: 16),
          if (top == null)
            Text('No results for “$q”.', style: text(15, color: muted))
          else ...[
            _TopResult(meta: top, playFocus: topPlay, onPlay: () => _play(top), onInfo: () => _open(top)),
            if (series.isNotEmpty) _ResultRow(title: 'Series', items: series, onOpen: _open, onPick: () => _remember(query)),
            if (movies.isNotEmpty) _ResultRow(title: 'Movies', items: movies, onOpen: _open, onPick: () => _remember(query)),
          ],
        ],
      ),
    );
  }

  /// Before typing: what's trending and what you opened lately, so the page is never blank.
  Widget _idle() {
    final catalog = Catalog.instance;
    final trending = catalog
        .playable(Catalog.mix(catalog.catalog('movie/x-trending'), catalog.catalog('series/x-trending')))
        .where((m) => posterOf(m).isNotEmpty)
        .toList();
    final opened = [
      for (final k in store.keys().where((k) => k.startsWith('opened:')).toList()..sort((a, b) => store.getInt(b).compareTo(store.getInt(a))))
        ?store.recalled(k.substring(7)),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 48, right: 24),
      clipBehavior: Clip.none,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (trending.isNotEmpty) _ResultRow(title: 'Trending this week', items: trending, onOpen: _open),
          if (opened.isNotEmpty) _ResultRow(title: 'Recently opened', items: opened, onOpen: _open),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({super.key, required this.data, required this.width, required this.height, required this.focusNode, required this.onTap, required this.onKey});
  final SearchKey data;
  final double width, height;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final KeyEventResult Function(KeyEvent) onKey;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    onTap: onTap,
    onKey: onKey,
    scale: 1.08,
    builder: (context, active) {
      final fg = active ? ink : const Color(0xffdfe7df);
      return AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: active ? const Color(0xffd5ff91) : const Color(0x8c202d23), borderRadius: BorderRadius.circular(10)),
        child: data.icon != null
            ? Icon(data.icon, size: 18, color: fg, semanticLabel: data.label)
            : Text(
                data.label,
                style: text(data.label.length > 1 ? 13 : 15, color: fg, weight: active ? FontWeight.w600 : FontWeight.w400),
              ),
      );
    },
  );
}

class _Suggestion extends StatelessWidget {
  const _Suggestion({
    super.key,
    required this.text,
    required this.typed,
    required this.recent,
    required this.focusNode,
    required this.onTap,
    required this.onKey,
  });
  final String text, typed;
  final bool recent;
  final FocusNode focusNode;
  final VoidCallback onTap;
  final KeyEventResult Function(KeyEvent) onKey;

  @override
  Widget build(BuildContext context) => Lift(
    focusNode: focusNode,
    onTap: onTap,
    onKey: onKey,
    scale: 1.02,
    builder: (context, active) {
      final match = typed.isNotEmpty && text.startsWith(typed);
      return Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        margin: const EdgeInsets.only(bottom: 2),
        decoration: BoxDecoration(color: active ? const Color(0xffd5ff91) : Colors.transparent, borderRadius: BorderRadius.circular(10)),
        child: Row(
          children: [
            Icon(recent ? Icons.history_rounded : Icons.search, size: 16, color: active ? ink : muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    if (match)
                      TextSpan(
                        text: typed,
                        style: TextStyle(fontWeight: FontWeight.w600, color: active ? ink : white),
                      ),
                    TextSpan(text: match ? text.substring(typed.length) : text),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.5, color: active ? ink : const Color(0xffcdd8cd)),
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Lift(
    onTap: onTap,
    builder: (context, active) => AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 15),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active
            ? const Color(0xffd5ff91)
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

class _TopResult extends StatelessWidget {
  const _TopResult({required this.meta, required this.playFocus, required this.onPlay, required this.onInfo});
  final Meta meta;
  final FocusNode playFocus;
  final VoidCallback onPlay, onInfo;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final art = str(meta, 'background').startsWith('https://') ? str(meta, 'background') : posterOf(meta);
    final g = genres(meta);
    final series = str(meta, 'type') == 'series';
    final info = [
      str(meta, 'releaseInfo').isEmpty ? str(meta, 'year') : str(meta, 'releaseInfo'),
      if (g.isNotEmpty) g.first,
      if (str(meta, 'imdbRating').isNotEmpty) 'IMDb ${str(meta, 'imdbRating')}',
      series ? 'Series' : 'Movie',
    ].where((s) => s.isNotEmpty).join('   •   ');
    final artWidth = wide ? 380.0 : 270.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: artWidth,
            height: artWidth * 9 / 16,
            child: Artwork(art, width: artWidth, radius: 12),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  'TOP RESULT',
                  style: text(10.5, color: green, weight: FontWeight.w600, spacing: 1.3),
                ),
                const SizedBox(height: 6),
                Text(
                  str(meta, 'name'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text(wide ? 30 : 24, weight: FontWeight.w500, spacing: -.6, height: 1.15),
                ),
                const SizedBox(height: 6),
                Text(
                  info,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text(12, color: const Color(0xffcad5c9)),
                ),
                if (str(meta, 'description').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    str(meta, 'description'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text(12, color: const Color(0xffbcc8bc), height: 1.5),
                  ),
                ],
                const SizedBox(height: 12),
                FocusTraversalGroup(
                  child: Row(
                    children: [
                      Pill(focusNode: playFocus, icon: Icons.play_arrow_rounded, label: series ? 'Episodes' : 'Play', primary: true, height: 40, onTap: onPlay),
                      const SizedBox(width: 10),
                      Pill(icon: Icons.info_outline_rounded, tooltip: 'More info', height: 40, onTap: onInfo),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A titled row of posters. Arrow keys move along it; the page's handler takes over at its ends.
class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.title, required this.items, required this.onOpen, this.onPick});
  final VoidCallback? onPick;
  final String title;
  final List<Meta> items;
  final void Function(Meta) onOpen;

  @override
  Widget build(BuildContext context) {
    final width = posterWidth(context) * .86;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ShelfHeading(title: title, items: items, compact: true, onPick: onPick),
        SizedBox(
          height: width * 1.48 + 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.only(top: 8, bottom: 8, right: 24),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, i) => PosterCard(meta: items[i], width: width, onOpen: () => onOpen(items[i])),
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}
