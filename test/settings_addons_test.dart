import 'package:dremio/settings.dart';
import 'package:dremio/store.dart';
import 'package:dremio/streams.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'Dremio', packageName: 'dev.dremio.flutter', version: '0.6.2', buildNumber: '14', buildSignature: 'test');
    await Store.open();
  });

  test('detects known providers and normalizes Stremio install links', () {
    expect(identifyAddon('stremio://torrentio.strem.fun/config/manifest.json')?.id, 'torrentio');
    expect(identifyAddon('https://addon.debridio.com/config/manifest.json')?.id, 'debridio');
    expect(identifyAddon('https://comet.example/config/manifest.json', manifest: {'id': 'com.example.comet', 'name': 'Comet'})?.id, 'comet');
    expect(identifyAddon('https://unknown.example/manifest.json', manifest: {'id': 'notcomet', 'name': 'Unrelated'}), isNull);
    expect(identifyAddon('https://torrentio.strem.fun.evil.example/manifest.json'), isNull);
    expect(identifyAddon('https://user:secret@torrentio.strem.fun/manifest.json'), isNull);
    expect(identifyAddon('https://torrentio.strem.fun/manifest.json#fragment'), isNull);
  });

  test('only manifests offering stream resources can connect', () {
    expect(streamManifest({'resources': ['stream']}), isTrue);
    expect(streamManifest({'resources': [{'name': 'stream', 'types': ['movie']}]}), isTrue);
    expect(streamManifest({'resources': ['catalog', 'meta']}), isFalse);
    expect(streamManifest({'resources': 'stream'}), isFalse);
  });

  Future<void> showSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
  }

  FocusNode node(String label) => FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == label && n.context != null);

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }

  testWidgets('with nothing connected Settings opens on Add-ons, keyboard closed until Add', (tester) async {
    await showSettings(tester);
    expect(find.text('Add an add-on'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(find.byTooltip('Add add-on'), findsOneWidget);
    expect(node('Open add-on field').hasPrimaryFocus, isTrue);
    expect(find.text('Comet'), findsNothing);
    await tester.tap(find.byTooltip('Add add-on'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('add-addon')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('add-addon'))).focusNode!.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.byTooltip('Cancel add-on'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(TextField), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('existing connections show as cards and Replace reuses the shared field', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'debridio': 'https://addon.debridio.com/example/manifest.json', 'source:torrentio': 'https://torrentio.strem.fun/example/manifest.json'});
    await Store.open();
    await showSettings(tester);
    // Opens on the overview, whose tile says what's connected.
    expect(find.text('2 connected'), findsOneWidget);
    expect(find.text('Debridio is the default'), findsOneWidget);
    expect(node('Settings tile Add-ons').hasPrimaryFocus, isTrue);
    await press(tester, LogicalKeyboardKey.select);
    expect(node('Settings category Add-ons').hasPrimaryFocus, isTrue);
    expect(find.text('Debridio'), findsOneWidget);
    expect(find.text('Torrentio'), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);
    expect(find.text('Comet'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.byTooltip('Replace Debridio link'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('add-addon'))).focusNode!.hasFocus, isTrue);
    expect(Store.instance.connected('debridio'), isTrue);
    expect(Store.instance.connected('torrentio'), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the remote moves between categories and cards, and Back returns to the overview', (tester) async {
    FlutterSecureStorage.setMockInitialValues({'source:torrentio': 'https://torrentio.strem.fun/example/manifest.json'});
    await Store.open();
    await showSettings(tester);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(node('Settings tile Playback').hasPrimaryFocus, isTrue);
    expect(find.text('1080p · HDR on'), findsOneWidget);
    await press(tester, LogicalKeyboardKey.select);
    expect(node('Settings category Playback').hasPrimaryFocus, isTrue);
    expect(find.text('Preferred quality'), findsOneWidget);
    // Moving down the list switches the page shown beside it.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(node('Settings category Player').hasPrimaryFocus, isTrue);
    expect(find.text('Skip Intro button'), findsOneWidget);
    // Right goes into the cards; Select flips a switch; Left comes back to the open category.
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.select);
    expect(Store.instance.skipIntroButton, isFalse);
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(node('Settings category Player').hasPrimaryFocus, isTrue);
    final back = await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(back, isTrue);
    expect(find.text('Skip Intro button off'), findsOneWidget);
    expect(node('Settings tile Player').hasPrimaryFocus, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
