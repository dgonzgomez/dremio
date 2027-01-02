import 'package:dremio/browse.dart';
import 'package:dremio/main.dart';
import 'package:dremio/player_controls.dart';
import 'package:dremio/routes.dart';
import 'package:dremio/search.dart';
import 'package:dremio/settings.dart';
import 'package:dremio/store.dart';
import 'package:dremio/subtitle_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  test('only idle unobstructed playback hides the cursor', () {
    expect(playbackCursor(playing: true, hud: false), SystemMouseCursors.none);
    for (final cursor in [
      playbackCursor(playing: false, hud: false),
      playbackCursor(playing: true, hud: true),
      playbackCursor(playing: true, hud: false, tracks: true),
      playbackCursor(playing: true, hud: false, sources: true),
      playbackCursor(playing: true, hud: false, volume: true),
      playbackCursor(playing: true, hud: false, overlay: true),
      playbackCursor(playing: true, hud: false, buffering: true),
    ]) {
      expect(cursor, SystemMouseCursors.basic);
    }
  });
  for (final offset in [-1200, 0, 1550]) {
    test('dialogue agrees at $offset ms', () {
      final match = SubtitleMatch();
      for (int i = 1; i <= 3; i++) {
        match.add('Hello $i!', 3000 * i, reference: true);
        expect(
          match.add(
            '[Music] <i>hello $i</i>',
            3000 * i - offset,
            reference: false,
          ),
          i < 3 ? null : offset,
        );
      }
    });
  }
  test('repeated or inconsistent dialogue does not move captions', () {
    final match = SubtitleMatch();
    for (int i = 1; i <= 5; i++) {
      for (final line in ['Hello there', 'Unique $i']) {
        expect(match.add(line, 3000 * i, reference: true), isNull);
        expect(match.add(line, 2100 * i, reference: false), isNull);
      }
    }
  });
  testWidgets('late subtitle tracks, timing buttons, remote and reset', (
    tester,
  ) async {
    int ms = 0, sync = 0;
    var more = false;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) {
              update = set;
              return TrackPanel(
                audio: const ['English'],
                audioSelected: 0,
                subtitles: ['Off', if (more) 'English'],
                subtitleSelected: more ? 1 : 0,
                onAudio: (_) {},
                onSubtitle: (_) {},
                onClose: () {},
                delayMs: ms,
                onDelay: more ? (v) => set(() => ms = v) : null,
                onSync: () => sync++,
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    update(() => more = true);
    await tester.pump();
    for (final k in [
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.select,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.select,
    ]) {
      await tester.sendKeyEvent(k);
      await tester.pump(const Duration(milliseconds: 160));
    }
    expect(sync, 1);
    expect(ms, -100);
    await tester.tap(find.byIcon(Icons.add));
    await tester.pump();
    expect(ms, 0);
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(ms, -100);
    await tester.tap(find.byIcon(Icons.restart_alt));
    await tester.pump();
    expect(ms, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Back closes the sidebar, editor and category in order, without duplicate routes',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      PackageInfo.setMockInitialValues(
        appName: 'Dremio',
        packageName: 'dev.test',
        version: '7.0.3',
        buildNumber: '1',
        buildSignature: 'test',
      );
      await Store.open();
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Future<void> frame() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
      }

      Future<void> back() async {
        goBack();
        await frame();
      }

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigatorKey,
          home: const Screen(child: Center(child: Text('Origin'))),
        ),
      );
      final origin = tester.element(find.text('Origin'));
      openSearch(origin);
      openSearch(origin);
      await frame();
      openSearch(tester.element(find.byType(SearchPage)));
      await frame();
      openSettings(tester.element(find.byType(SearchPage)));
      await frame();
      openSettings(tester.element(find.byType(SettingsPage)));
      await frame();
      await tester.tap(find.byTooltip('Add add-on'));
      await frame();
      expect(find.byKey(const ValueKey('add-addon')), findsOneWidget);
      await back();
      expect(find.byTooltip('Add add-on'), findsOneWidget);
      final rail = FocusManager.instance.rootScope.descendants.firstWhere(
        (n) =>
            n.debugLabel == 'Settings' &&
            n.context != null &&
            ModalRoute.of(n.context!)?.isCurrent == true,
      );
      rail.requestFocus();
      await frame();
      await back();
      expect(find.byTooltip('Add add-on'), findsOneWidget);
      await back();
      expect(find.byTooltip('Add add-on'), findsNothing);
      await back();
      expect(find.byType(SearchPage), findsOneWidget);
      await back();
      expect(find.text('Origin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
