import 'dart:async';
import 'dart:io' show File;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'artwork_cache.dart';
import 'browse.dart';
import 'letterboxd.dart';
import 'main.dart';
import 'orbit.dart';
import 'remote_navigation.dart';
import 'settings_widgets.dart';
import 'store.dart';
import 'streams.dart';
import 'theme.dart';
import 'update.dart';
import 'widgets.dart';

enum SettingsSection {
  addons('Add-ons', Icons.layers_outlined),
  playback('Playback', Icons.tune_rounded),
  player('Player', Icons.skip_next_rounded),
  letterboxd('Letterboxd', Icons.more_horiz_rounded),
  updates('Updates', Icons.system_update_alt_rounded),
  storage('Storage & data', Icons.storage_rounded);

  const SettingsSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Settings opens on an overview of tiles that each show their current state. Picking one opens a two-pane
/// page: categories on the left, that category's options as cards on the right. Back returns to the overview.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final store = Store.instance;
  final link = TextEditingController();
  bool checking = false, updating = false, addonEditing = false;
  final addonFocus = FocusNode(debugLabel: 'Add add-on');
  final addButtonFocus = FocusNode(debugLabel: 'Open add-on field');
  final contentScope = FocusNode(debugLabel: 'Settings content', canRequestFocus: false, skipTraversal: true);
  final tileFocus = {for (final s in SettingsSection.values) s: FocusNode(debugLabel: 'Settings tile ${s.label}')};
  final categoryFocus = {for (final s in SettingsSection.values) s: FocusNode(debugLabel: 'Settings category ${s.label}')};
  String feedback = '', version = '', updateStatus = '';
  Release? available;
  double? progress;
  int? cacheBytes;

  /// The open category, or null on the overview.
  SettingsSection? section;
  bool holdSection = false;

  /// Swallows the second half of a double-click, which would land on whatever just moved under the pointer.
  bool settling = false;
  Timer? _settle;
  void _ignoreSecondClick() {
    // Key presses act on the focused control, so they need no pause.
    if (HardwareKeyboard.instance.logicalKeysPressed.isNotEmpty) return;
    _settle?.cancel();
    settling = true;
    _settle = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => settling = false);
    });
  }

  final lb = Letterboxd.instance;
  final lbName = TextEditingController();
  final lbFocus = FocusNode(debugLabel: 'Letterboxd username');
  final lbButtonFocus = FocusNode(debugLabel: 'Open Letterboxd field');

  /// 'me' while linking your account, 'friend' while adding one.
  String? lbEditing;
  String lbFeedback = '';
  bool lbBusy = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_reveal);
    _shown = this;
    if (_status.isNotEmpty) {
      // An update started from an earlier visit: show where it is, or how it ended.
      updating = _installing;
      available = _release;
      progress = _progress;
      updateStatus = _status;
      if (!_installing) _status = '';
    }
    // With nothing connected there's nothing to watch yet, so Settings opens where you add an add-on.
    if (!store.hasSource) section = SettingsSection.addons;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      (section == null ? tileFocus[SettingsSection.addons]! : addButtonFocus).requestFocus();
    });
    currentVersion().then((v) {
      if (mounted) setState(() => version = v);
    });
    lastUpdateFailure().then((reason) {
      if (reason != null && mounted) {
        setState(() => updateStatus = 'The last update didn’t finish ($reason). Try again or download it from GitHub.');
      }
    });
    _measureCache();
  }

  @override
  void dispose() {
    _settle?.cancel();
    if (_shown == this) _shown = null;
    FocusManager.instance.removeListener(_reveal);
    link.dispose();
    addonFocus.dispose();
    addButtonFocus.dispose();
    contentScope.dispose();
    for (final n in [...tileFocus.values, ...categoryFocus.values]) {
      n.dispose();
    }
    lbName.dispose();
    lbFocus.dispose();
    lbButtonFocus.dispose();
    super.dispose();
  }

  Future<void> _measureCache() async {
    try {
      final bytes = await ArtworkCache.instance.bytes();
      if (mounted) setState(() => cacheBytes = bytes);
    } catch (_) {
      /* No disk cache (tests, or the OS cleared it). */
    }
  }

  // ---------------------------------------------------------------- navigation

  /// Moves focus once the page has rebuilt, unless the user has gone to another category, the sidebar or another screen.
  void _focusWhenReady(FocusNode node, SettingsSection home) => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || section != home || node.context?.mounted != true || ModalRoute.of(context)?.isCurrent != true) return;
    final now = FocusManager.instance.primaryFocus;
    if (now == null || now is FocusScopeNode || contentScope.hasFocus || categoryFocus[home]!.hasFocus) node.requestFocus();
  });

  void open(SettingsSection s) {
    _ignoreSecondClick();
    setState(() => section = s);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) categoryFocus[s]!.requestFocus();
    });
  }

  void backToOverview() {
    final from = section;
    if (addonEditing) closeAddon();
    setState(() {
      section = null;
      lbEditing = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && from != null) tileFocus[from]!.requestFocus();
    });
  }

  /// Keeps Left inside the page: from the cards it returns to the open category, and from the leftmost
  /// tile or the category list it opens the sidebar.
  KeyEventResult _keys(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final up = event.logicalKey == LogicalKeyboardKey.arrowUp;
    if (up || event.logicalKey == LogicalKeyboardKey.arrowDown) return _vertical(up);
    if (event.logicalKey != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    final from = FocusManager.instance.primaryFocus;
    if (addonFocus.hasFocus || from?.context?.findAncestorWidgetOfExactType<EditableText>() != null) return KeyEventResult.ignored;
    final at = from?.context;
    if (from == null || at == null) return KeyEventResult.ignored;
    if (contentScope.hasFocus) {
      // Focus moves in a microtask; until it lands, a category passed on the way mustn't switch the page.
      holdSection = true;
      from.focusInDirection(TraversalDirection.left);
      scheduleMicrotask(() {
        holdSection = false;
        if (mounted && !contentScope.hasFocus && section != null) categoryFocus[section]!.requestFocus();
      });
      return KeyEventResult.handled;
    }
    final inCategories = categoryFocus.values.any((n) => n.hasPrimaryFocus);
    if (!inCategories && from.focusInDirection(TraversalDirection.left)) return KeyEventResult.handled;
    Actions.maybeInvoke(at, const OpenSidebarIntent());
    return KeyEventResult.handled;
  }

  /// Up/Down stay inside the cards. Past the last one, directional focus would land on a category and switch the page.
  KeyEventResult _vertical(bool up) {
    final from = FocusManager.instance.primaryFocus;
    if (from == null || !contentScope.hasFocus) return KeyEventResult.ignored;
    // On a computer, Up/Down move the caret in a text field.
    final typing = from.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    if (typing && Theme.of(context).platform != TargetPlatform.android) return KeyEventResult.ignored;
    final at = from.rect;
    double gap(FocusNode n) => up ? at.top - n.rect.bottom : n.rect.top - at.bottom;
    double aside(FocusNode n) => (n.rect.center.dx - at.center.dx).abs();
    final options = contentScope.traversalDescendants.where((n) => n != from && n.context != null && n.traversalDescendants.isEmpty && gap(n) > -4).toList()
      ..sort((a, b) => gap(a).compareTo(gap(b)));
    if (options.isEmpty) return KeyEventResult.handled;
    final row = options.where((n) => gap(n) - gap(options.first) < 10).toList()..sort((a, b) => aside(a).compareTo(aside(b)));
    row.first.requestFocus();
    return KeyEventResult.handled;
  }

  void _reveal() {
    final n = FocusManager.instance.primaryFocus;
    if (!mounted || n?.context == null || !contentScope.hasFocus) return;
    Scrollable.ensureVisible(n!.context!, alignment: .35, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
  }

  Future<bool> confirm(String title, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title, style: text(18, weight: FontWeight.w500)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel', style: text(14, color: muted)),
            ),
            TextButton(
              autofocus: true,
              onPressed: () => Navigator.pop(context, true),
              child: Text(action, style: text(14, color: green)),
            ),
          ],
        ),
      ) ??
      false;

  // ---------------------------------------------------------------- add-ons

  void editAddon() {
    if (checking || addonEditing) return;
    setState(() {
      feedback = '';
      addonEditing = true;
      link.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && addonEditing) addonFocus.requestFocus();
    });
  }

  void closeAddon() {
    if (checking) return;
    addonFocus.unfocus();
    setState(() => addonEditing = false);
    _focusWhenReady(addButtonFocus, SettingsSection.addons);
  }

  KeyEventResult _addonKeys(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent ||
        (event.logicalKey != LogicalKeyboardKey.enter && event.logicalKey != LogicalKeyboardKey.numpadEnter) ||
        HardwareKeyboard.instance.isAltPressed || HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final composing = link.value.composing;
    if (composing.isValid && !composing.isCollapsed) return KeyEventResult.ignored;
    saveAddon();
    return KeyEventResult.handled;
  }

  Future<void> pasteAddon() async {
    if (checking) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted || checking || !addonEditing) return;
    final value = data?.text ?? '';
    if (value.trim().isEmpty) {
      setState(() => feedback = 'The clipboard has no text to paste.');
      return;
    }
    link.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    setState(() => feedback = '');
    addonFocus.requestFocus();
  }

  Future<void> saveAddon([String? submitted]) async {
    if (checking) return;
    final input = submitted?.trim().isNotEmpty == true ? submitted! : link.text;
    if (input.trim().isEmpty) {
      setState(() => feedback = 'Enter an add-on link.');
      addonFocus.requestFocus();
      return;
    }
    setState(() {
      checking = true;
      feedback = 'Connecting…';
    });
    try {
      final addon = await inspectAddon(input);
      final replacing = store.connected(addon.source.id);
      await store.saveSource(addon.source.id, addon.link);
      if (!mounted) return;
      setState(() {
        checking = false;
        addonEditing = false;
        feedback = '${addon.source.name} ${replacing ? 'updated' : 'added'}.';
        link.clear();
      });
      _focusWhenReady(addButtonFocus, SettingsSection.addons);
    } catch (error) {
      if (mounted) {
        setState(() {
          checking = false;
          feedback = error is AddonError ? error.message : 'Couldn’t connect. Check the link and try again.';
        });
        _focusWhenReady(addonFocus, SettingsSection.addons);
      }
    }
  }

  List<Widget> _addons() {
    final connected = store.sourceOrder();
    return [
      if (connected.isNotEmpty)
        LayoutBuilder(
          builder: (context, box) {
            final width = (box.maxWidth - 14) / 2;
            return Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [for (final id in connected) SizedBox(width: width, child: _addonCard(sourceById(id)))],
            );
          },
        ),
      if (connected.isNotEmpty) const SizedBox(height: 14),
      SettingsCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add an add-on', style: text(16, weight: FontWeight.w500)),
            const SizedBox(height: 14),
            if (addonEditing) _addonField() else Pill(label: 'Add', tooltip: 'Add add-on', focusNode: addButtonFocus, primary: true, height: 40, onTap: editAddon),
            if (feedback.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(feedback, style: text(13, color: muted)),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _addonCard(Source source) {
    final isDefault = store.defaultSource == source.id;
    return SettingsCard(
      highlighted: isDefault,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 24,
            child: Row(
              children: [
                Expanded(child: Text(source.name, style: text(14, weight: FontWeight.w500))),
                if (isDefault) const SettingsChip(label: 'Default', icon: Icons.star_rounded),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!isDefault) Pill(label: 'Make default', icon: Icons.star_outline_rounded, height: 34, onTap: () {
                _ignoreSecondClick();
                setState(() => store.defaultSource = source.id);
              }),
              if (isDefault) Pill(label: 'Replace link', tooltip: 'Replace ${source.name} link', height: 34, onTap: editAddon),
              Pill(
                label: 'Remove',
                tooltip: 'Remove ${source.name}',
                height: 34,
                onTap: () async {
                  if (await confirm('Remove ${source.name}?', 'Remove')) {
                    await store.clearSource(source.id);
                    if (mounted) setState(() {});
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _addonField() => Container(
    height: 52,
    padding: const EdgeInsets.only(left: 18, right: 4),
    decoration: BoxDecoration(color: const Color(0xff1b2b20), borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        Expanded(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _addonKeys,
            child: TextField(
              key: const ValueKey('add-addon'),
              controller: link,
              focusNode: addonFocus,
              autofocus: true,
              enabled: !checking,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.done,
              cursorColor: green,
              style: text(14),
              decoration: InputDecoration.collapsed(hintText: 'Add-on link', hintStyle: text(14, color: muted)),
              onSubmitted: saveAddon,
            ),
          ),
        ),
        const SizedBox(width: 10),
        if (checking)
          const SizedBox(
            width: 44,
            height: 44,
            child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: green))),
          )
        else ...[
          if (desktop) ...[
            Pill(icon: Icons.content_paste_rounded, tooltip: 'Paste add-on link', height: 44, onTap: pasteAddon),
            const SizedBox(width: 6),
          ],
          Pill(icon: Icons.check_rounded, tooltip: 'Connect add-on', primary: true, height: 44, onTap: saveAddon),
          const SizedBox(width: 6),
          Pill(icon: Icons.close_rounded, tooltip: 'Cancel add-on', height: 44, onTap: closeAddon),
        ],
      ],
    ),
  );

  // ---------------------------------------------------------------- playback and player

  List<Widget> _playback() => [
    SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Preferred quality', style: text(14, weight: FontWeight.w500)),
          const SizedBox(height: 12),
          Segmented(options: const ['4K', '1080p', '720p', '480p'], selected: store.resolution, onPick: (q) => setState(() => store.resolution = q)),
        ],
      ),
    ),
    const SizedBox(height: 14),
    _pair(
      ToggleCard(label: 'HDR', on: store.hdr, onTap: () => setState(() => store.hdr = !store.hdr)),
      ToggleCard(label: 'Data Saver', on: store.dataSaver, onTap: () => setState(() => store.dataSaver = !store.dataSaver)),
    ),
  ];

  List<Widget> _player() => [
    _pair(
      ToggleCard(label: 'Skip Intro button', on: store.skipIntroButton, onTap: () => setState(() => store.skipIntroButton = !store.skipIntroButton)),
      ToggleCard(label: 'Autoplay next episode', on: store.autoplayNext, onTap: () => setState(() => store.autoplayNext = !store.autoplayNext)),
    ),
  ];

  Widget _pair(Widget a, Widget b) => Row(
    children: [
      Expanded(child: a),
      const SizedBox(width: 14),
      Expanded(child: b),
    ],
  );

  // ---------------------------------------------------------------- Letterboxd

  void lbEdit(String? mode) {
    setState(() {
      lbEditing = mode;
      lbFeedback = '';
      lbName.clear();
    });
    _focusWhenReady(mode == null ? lbButtonFocus : lbFocus, SettingsSection.letterboxd);
  }

  Future<void> lbSubmit() async {
    if (lbBusy) return;
    var name = lbName.text.trim().replaceFirst(RegExp(r'^https?://(www\.)?letterboxd\.com/'), '').replaceFirst('@', '');
    name = name.split('/').first;
    if (!Letterboxd.validUsername(name)) {
      setState(() => lbFeedback = 'That isn’t a Letterboxd username.');
      _focusWhenReady(lbFocus, SettingsSection.letterboxd);
      return;
    }
    setState(() {
      lbBusy = true;
      lbFeedback = 'Checking…';
    });
    try {
      lbEditing == 'me' ? await lb.link(name) : await lb.addFriend(name);
      if (!mounted) return;
      lbBusy = false;
      lbEdit(null);
    } catch (e) {
      if (mounted) {
        setState(() {
          lbBusy = false;
          lbFeedback = e is LetterboxdMissing ? 'No public Letterboxd profile called $name.' : 'Couldn’t reach Letterboxd.';
        });
        _focusWhenReady(lbFocus, SettingsSection.letterboxd);
      }
    }
  }

  Future<void> lbImport() async {
    setState(() {
      lbBusy = true;
      lbFeedback = 'Bringing in who you follow…';
    });
    try {
      final added = await lb.importFollowing();
      if (mounted) setState(() => lbFeedback = added == 0 ? 'No one new to add.' : 'Added $added ${added == 1 ? 'friend' : 'friends'}.');
    } catch (_) {
      if (mounted) setState(() => lbFeedback = 'Couldn’t reach Letterboxd.');
    }
    if (mounted) setState(() => lbBusy = false);
  }

  List<Widget> _letterboxd() {
    final me = lb.me;
    return [
      SettingsCard(
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (me != null)
              Row(
                children: [
                  Avatar(me, size: 34),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(me.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: text(14, weight: FontWeight.w500)),
                        Text('@${me.username}', maxLines: 1, overflow: TextOverflow.ellipsis, style: text(12, color: muted)),
                      ],
                    ),
                  ),
                ],
              )
            else
              Text('Your account', style: text(16, weight: FontWeight.w500)),
            const SizedBox(height: 14),
            if (lbEditing != null) ...[
              Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(color: const Color(0xff1b2b20), borderRadius: BorderRadius.circular(14)),
                alignment: Alignment.centerLeft,
                child: TextField(
                  controller: lbName,
                  focusNode: lbFocus,
                  autofocus: true,
                  autocorrect: false,
                  cursorColor: green,
                  style: text(14),
                  decoration: InputDecoration.collapsed(
                    hintText: lbEditing == 'me' ? 'Your Letterboxd username' : 'Friend’s Letterboxd username',
                    hintStyle: text(14, color: muted),
                  ),
                  onSubmitted: (_) => lbSubmit(),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Pill(label: lbEditing == 'me' ? 'Link' : 'Add', primary: true, height: 36, onTap: lbBusy ? () {} : lbSubmit),
                  const SizedBox(width: 8),
                  Pill(label: 'Cancel', height: 36, onTap: lbBusy ? () {} : () => lbEdit(null)),
                ],
              ),
            ] else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (me == null)
                    Pill(label: 'Link account', focusNode: lbButtonFocus, primary: true, height: 36, onTap: () => lbEdit('me'))
                  else ...[
                    Pill(label: 'Add friend', focusNode: lbButtonFocus, height: 36, onTap: () => lbEdit('friend')),
                    Pill(label: 'Import who I follow', height: 36, onTap: lbBusy ? () {} : lbImport),
                    Pill(
                      label: 'Unlink',
                      height: 36,
                      onTap: () async {
                        if (await confirm('Unlink Letterboxd?', 'Unlink')) setState(lb.unlink);
                      },
                    ),
                  ],
                ],
              ),
            if (lbFeedback.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(lbFeedback, style: text(13, color: muted)),
              ),
          ],
        ),
      ),
      if (me != null && lb.friends.isNotEmpty) ...[
        const SizedBox(height: 14),
        SettingsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Friends', style: text(14, weight: FontWeight.w500)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in lb.friends)
                    Pill(
                      label: f.name,
                      height: 34,
                      onTap: () async {
                        if (await confirm('Remove ${f.name} from your orbit?', 'Remove')) setState(() => lb.removeFriend(f.username));
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    ];
  }

  // ---------------------------------------------------------------- updates

  Future<void> checkForUpdate() async {
    setState(() {
      updating = true;
      available = null;
      updateStatus = 'Checking…';
    });
    try {
      final release = await latestRelease();
      if (!mounted) return;
      setState(() {
        updating = false;
        if (!isNewer(release.version, version)) {
          updateStatus = 'You’re up to date.';
        } else if (release.download == null) {
          updateStatus = 'Version ${release.version} is out, but not for this device yet.';
        } else {
          available = release;
          updateStatus = 'Version ${release.version} is available.';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          updating = false;
          updateStatus = 'Couldn’t reach GitHub (${connectionProblem(e)}). Try again in a moment.';
        });
      }
    }
  }

  // Settings can be closed and opened again during a download.
  static bool _installing = false;
  static Release? _release;
  static double? _progress;
  static String _status = '';
  static _SettingsPageState? _shown;

  /// A download that finished while you were on another screen, kept for the next press of Update.
  static (String, File)? _downloaded;

  /// Installing closes Dremio, so only do it while Settings is what you're looking at, never during a film.
  static bool _onScreen() {
    final page = _shown;
    return page != null && page.mounted && (ModalRoute.of(page.context)?.isCurrent ?? true);
  }

  /// Reports to whichever Settings page is open now, and keeps the state for one opened later.
  static void _report(String status, {bool busy = true, double? progress}) {
    _status = status;
    _progress = progress;
    final page = _shown;
    if (page == null || !page.mounted) return;
    page.setState(() {
      page.updating = busy;
      page.progress = progress;
      page.updateStatus = status;
    });
  }

  Future<void> applyUpdate(Release release) async {
    if (_installing) {
      setState(() => updateStatus = 'An update is already in progress.');
      return;
    }
    _installing = true;
    _release = release;
    final downloading = 'Downloading ${release.version}…';
    _report(downloading, progress: 0);
    try {
      final saved = _downloaded;
      _downloaded = null;
      final file = saved != null && saved.$1 == release.version && await saved.$2.exists()
          ? saved.$2
          : await download(release.download!, (p) => _report(downloading, progress: p));
      if (!_onScreen()) {
        _downloaded = (release.version, file);
        throw const UpdateError('The update is downloaded. Choose Update to install it.');
      }
      _report(downloading);
      final message = await install(file, release.version, canRestart: _onScreen, onStatus: _report);
      _report(message ?? 'Restarting…', busy: false);
    } catch (e) {
      _report(e is UpdateError ? e.message : 'The update didn’t finish. Try again.', busy: false);
    } finally {
      _installing = false;
    }
  }

  List<Widget> _updates() => [
    SettingsCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(version.isEmpty ? 'Dremio' : 'Version $version', style: text(16, weight: FontWeight.w500)),
                    if (updateStatus.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(updateStatus, style: text(12.5, color: muted, height: 1.4)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 14),
              if (available case final release?)
                Pill(label: 'Update to ${release.version}', primary: true, height: 40, onTap: updating ? () {} : () => applyUpdate(release))
              else
                Pill(label: 'Check for updates', height: 40, onTap: updating ? () {} : checkForUpdate),
            ],
          ),
          if (progress != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: LinearProgressIndicator(value: progress, minHeight: 4, color: green, backgroundColor: const Color(0x40f4f8f1), borderRadius: BorderRadius.circular(2)),
            ),
        ],
      ),
    ),
  ];

  // ---------------------------------------------------------------- storage

  String get cacheText {
    final bytes = cacheBytes;
    if (bytes == null) return '';
    final mb = bytes / (1024 * 1024);
    return mb < 1 ? 'Under 1 MB' : '${mb.round()} MB';
  }

  Future<void> clearCache() async {
    try {
      await ArtworkCache.instance.clear();
    } catch (_) {
      /* No disk cache. */
    }
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    await _measureCache();
  }

  List<Widget> _storage() => [
    SettingsCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Image cache', style: text(14, weight: FontWeight.w500)),
                if (cacheText.isNotEmpty) Text(cacheText, style: text(12.5, color: muted, height: 1.5)),
              ],
            ),
          ),
          Pill(label: 'Clear', height: 36, onTap: clearCache),
        ],
      ),
    ),
    const SizedBox(height: 14),
    SettingsCard(
      child: Row(
        children: [
          Expanded(child: Text('My List and watch history', style: text(14, weight: FontWeight.w500))),
          Pill(
            label: 'Reset my list',
            height: 36,
            onTap: () async {
              if (await confirm('Reset your list and preferences?', 'Reset')) {
                await store.reset();
                lb.changes.value++;
                currentPage.value = 'Home';
                navigatorKey.currentState?.popUntil((r) => r.isFirst);
              }
            },
          ),
        ],
      ),
    ),
  ];

  // ---------------------------------------------------------------- overview

  List<String> _summary(SettingsSection s) {
    switch (s) {
      case SettingsSection.addons:
        final connected = store.sourceOrder();
        if (connected.isEmpty) return ['None connected', 'Add one to start watching'];
        return ['${connected.length} connected', '${sourceById(store.defaultSource).name} is the default'];
      case SettingsSection.playback:
        return ['${store.resolution} · HDR ${store.hdr ? 'on' : 'off'}', 'Data Saver ${store.dataSaver ? 'on' : 'off'}'];
      case SettingsSection.player:
        return [
          'Skip Intro button ${store.skipIntroButton ? 'on' : 'off'}',
          store.autoplayNext ? 'Autoplay next episode' : 'Autoplay off',
        ];
      case SettingsSection.letterboxd:
        final me = lb.me;
        if (me == null) return ['Not linked', 'Friends’ diaries in Orbit'];
        final n = lb.friends.length;
        return ['Linked as @${me.username}', '$n ${n == 1 ? 'friend' : 'friends'} in Orbit'];
      case SettingsSection.updates:
        final status = available != null ? '${available!.version} is available' : (updateStatus.isNotEmpty ? updateStatus : 'Check for a new version');
        return [if (version.isNotEmpty) 'Version $version', status];
      case SettingsSection.storage:
        return [cacheText.isEmpty ? 'Image cache' : 'Image cache $cacheText', 'My List · watch history'];
    }
  }

  Widget _overview() => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(gutter(context), 34, gutter(context), 40),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const PageBack(),
            const SizedBox(width: 16),
            Text('Settings', style: text(30, weight: FontWeight.w500, spacing: -.5)),
          ],
        ),
        const SizedBox(height: 24),
        LayoutBuilder(
          builder: (context, box) {
            final width = ((box.maxWidth - 32) / 3).clamp(200.0, 300.0);
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final s in SettingsSection.values)
                  SizedBox(
                    width: width,
                    height: 140,
                    child: SettingsTile(
                      icon: s.icon,
                      title: s.label,
                      lines: _summary(s),
                      dot: s == SettingsSection.updates && available != null,
                      focusNode: tileFocus[s],
                      onTap: () => open(s),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );

  // ---------------------------------------------------------------- category page

  Widget _page(SettingsSection open) {
    final content = switch (open) {
      SettingsSection.addons => _addons(),
      SettingsSection.playback => _playback(),
      SettingsSection.player => _player(),
      SettingsSection.letterboxd => _letterboxd(),
      SettingsSection.updates => _updates(),
      SettingsSection.storage => _storage(),
    };
    return Padding(
      padding: const EdgeInsets.only(left: railWidth + 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 190,
            child: Padding(
              padding: const EdgeInsets.only(top: 34),
              child: Column(
                children: [
                  Align(alignment: Alignment.centerLeft, child: PageBack(onTap: backToOverview)),
                  const SizedBox(height: 12),
                  for (final s in SettingsSection.values)
                    CategoryItem(
                      icon: s.icon,
                      label: s.label,
                      selected: s == open,
                      focusNode: categoryFocus[s]!,
                      onFocus: () {
                        if (section != s && !holdSection) {
                          if (addonEditing) closeAddon();
                          setState(() {
                            section = s;
                            lbEditing = null;
                          });
                        }
                      },
                      onTap: () {
                        if (addonEditing && section != s) closeAddon();
                        setState(() { section = s; lbEditing = null; });
                        categoryFocus[s]!.requestFocus();
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && section == s) categoryFocus[s]!.focusInDirection(TraversalDirection.right);
                        });
                      },
                    ),
                ],
              ),
            ),
          ),
          Container(width: 1, margin: const EdgeInsets.fromLTRB(10, 28, 0, 28), color: const Color(0x264d6851)),
          Expanded(
            child: Focus(
              focusNode: contentScope,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 34, 40, 40),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(open.label, style: text(24, weight: FontWeight.w500, spacing: -.4)),
                        const SizedBox(height: 18),
                        ...content,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = section;
    return Screen(
        onBack: open == null ? null : () {
          if (addonEditing && !checking) return closeAddon();
          if (lbEditing != null && !lbBusy) {
            lbEdit(null);
            return;
          }
          backToOverview();
        },
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _keys,
          child: AbsorbPointer(absorbing: settling, child: open == null ? _overview() : _page(open)),
        ),
    );
  }
}
