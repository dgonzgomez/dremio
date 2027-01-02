// Regressions found while tracing every control, key and Back path for 7.0.3.
import 'package:dremio/player_controls.dart';
import 'package:dremio/source_picker.dart';
import 'package:dremio/store.dart';
import 'package:dremio/streams.dart';
import 'package:dremio/timeline.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const source = {
  'name': '[RD+] Torrentio\n1080p',
  'title': 'Dune.Part.Two.2024.1080p.WEB-DL.DDP5.1.Atmos.H.264-FLUX\n👤 152 💾 6.43 GB ⚙️ TorrentGalaxy',
  'url': 'https://t.example/1',
};

FocusNode node(String label) => FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == label && n.context != null);

void tvSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(960, 540);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  // Stands in for the player: a scrub sets the target on the next rebuild, a seek clears it.
  Future<({List<Duration> scrubs, List<Duration> seeks, VoidCallback cancel})> showTimeline(WidgetTester tester) async {
    final scrubs = <Duration>[], seeks = <Duration>[];
    Duration? target;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 616,
              child: StatefulBuilder(
                builder: (context, set) {
                  update = set;
                  return Timeline(
                    position: const Duration(minutes: 5),
                    duration: const Duration(minutes: 100),
                    target: target,
                    onScrub: (t) {
                      scrubs.add(t);
                      set(() => target = t);
                    },
                    onSeek: (t) {
                      seeks.add(t);
                      set(() => target = null);
                    },
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    return (scrubs: scrubs, seeks: seeks, cancel: () => update(() => target = null));
  }

  testWidgets('a click that slips a few pixels still seeks', (tester) async {
    final t = await showTimeline(tester);
    final mouse = await tester.startGesture(tester.getCenter(find.byType(Timeline)), kind: PointerDeviceKind.mouse);
    await mouse.moveBy(const Offset(3, 0));
    await mouse.up();
    await tester.pump();
    expect(t.seeks, hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a quick drag that ends before the next frame lands where it was let go', (tester) async {
    final t = await showTimeline(tester);
    final mouse = await tester.startGesture(tester.getCenter(find.byType(Timeline)), kind: PointerDeviceKind.mouse);
    await mouse.moveBy(const Offset(20, 0));
    await mouse.moveBy(const Offset(40, 0));
    await mouse.up();
    await tester.pump();
    expect(t.scrubs, isNotEmpty);
    expect(t.seeks, [t.scrubs.last]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('letting go after Escape cancelled the drag does not seek', (tester) async {
    final t = await showTimeline(tester);
    final mouse = await tester.startGesture(tester.getCenter(find.byType(Timeline)), kind: PointerDeviceKind.mouse);
    await mouse.moveBy(const Offset(20, 0));
    await mouse.moveBy(const Offset(40, 0));
    await tester.pump();
    t.cancel();
    await tester.pump();
    await mouse.up();
    await tester.pump();
    expect(t.seeks, isEmpty);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a long subtitle list: Right reaches the track in use, Up keeps the focused row in view', (tester) async {
    tvSize(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TrackPanel(
            audio: const ['English'],
            audioSelected: 0,
            subtitles: [for (var i = 0; i < 40; i++) 'Language $i'],
            subtitleSelected: 30,
            onAudio: (_) {},
            onSubtitle: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(node('Subtitle 30').hasPrimaryFocus, isTrue);
    for (var i = 29; i >= 5; i--) {
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(node('Subtitle $i').hasPrimaryFocus, isTrue, reason: 'row $i');
      expect(node('Subtitle $i').rect.top, greaterThan(30), reason: 'row $i is above the list');
      expect(node('Subtitle $i').rect.bottom, lessThanOrEqualTo(541), reason: 'row $i is below the list');
    }
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Sources opens on the one playing even when it is far down the list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    tvSize(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SourcePanel(
            choices: [for (var i = 0; i < 20; i++) StreamChoice(Map.of(source), '1080p')],
            current: 15,
            status: 'Playing',
            onPick: (_) {},
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(node('Source 15').hasPrimaryFocus, isTrue);
    expect(node('Source 15').rect.bottom, lessThanOrEqualTo(541));
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(node('Source 16').hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  // Pins the Flutter behavior behind BUG P9: a node keeps its old context after its widget is gone.
  testWidgets('a removed control is recognized by its unmounted context', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: Focus(focusNode: focus, child: const SizedBox())));
    expect(focus.context?.mounted ?? false, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(focus.context?.mounted ?? false, isFalse);
  });
}
