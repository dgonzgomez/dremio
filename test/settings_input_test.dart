import 'dart:convert';

import 'package:dremio/settings.dart';
import 'package:dremio/settings_widgets.dart';
import 'package:dremio/store.dart';
import 'package:dremio/streams.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final requests = <Uri>[];
  final client = MockClient((request) async {
    requests.add(request.url);
    return http.Response(jsonEncode({'id': 'org.comet', 'resources': ['stream']}), 200);
  });

  setUp(() async {
    requests.clear();
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'Dremio', packageName: 'dev.dremio.flutter', version: '0.6.10', buildNumber: '23', buildSignature: 'test');
    await Store.open();
  });

  Future<void> showSettings(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: SettingsPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }

  Future<void> connectSettled(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  test('clipboard URL wrappers and query configuration survive normalization and resource routing', () {
    expect(normalizeAddonLink('<stremio://torrentio.strem.fun/test-only/manifest.json>'), 'https://torrentio.strem.fun/test-only/manifest.json');
    expect(normalizeAddonLink('"https://addon.debridio.com/test-only/manifest.json"'), 'https://addon.debridio.com/test-only/manifest.json');
    expect(normalizeAddonLink('[Install](https://torrentio.strem.fun/test-only/manifest.json)'), 'https://torrentio.strem.fun/test-only/manifest.json');
    expect(normalizeAddonLink('https://torrentio.strem.fun/test-only/\nmanifest.json'), 'https://torrentio.strem.fun/test-only/manifest.json');
    const wrapper = 'https://app.strem.io/shell-v4.4/#/addons/community/all?addon=';
    expect(normalizeAddonLink('https://app.strem.io/shell-v4.4/#/addons/community/all?addon=https%3A%2F%2Faddon.debridio.com%2Ftest%2Bonly%3D%3D%2Fmanifest.json'), 'https://addon.debridio.com/test+only==/manifest.json');
    expect(identifyAddon('$wrapper%ZZ'), isNull);
    expect(identifyAddon('https://app.strem.io/shell-v4.4/#/addons/community/all?addon=https%3A%2F%2Faddon.debridio.com%2Ftest%2Bonly%3D%3D%2Fmanifest.json&addon=other'), isNull);
    const manifest = 'https://comet.example/config/manifest.json?token=test-only&option=a%2Fb';
    expect(identifyAddon(manifest, manifest: {'id': 'org.comet'})?.id, 'comet');
    final resource = Uri.parse(addonResourceLink(manifest, 'stream', 'series', 'tt123:1:2'));
    expect(resource.pathSegments, ['config', 'stream', 'series', 'tt123:1:2.json']);
    expect(resource.queryParameters, {'token': 'test-only', 'option': 'a/b'});
  });

  testWidgets('desktop clipboard shortcut and Enter connect the pasted manifest', (tester) async {
    var clipboard = 'https://app.strem.io/shell-v4.4/#/addons/community/all?addon=https%3A%2F%2Faddon.debridio.com%2Ftest%2Bonly%3D%3D%2Fmanifest.json';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      if (call.method == 'Clipboard.setData') clipboard = (call.arguments as Map)['text'] as String;
      if (call.method == 'Clipboard.hasStrings') return {'value': clipboard.isNotEmpty};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await http.runWithClient(() async {
      await showSettings(tester);
      await tester.tap(find.byTooltip('Add add-on'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      final modifier = defaultTargetPlatform == TargetPlatform.macOS ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
      final field = tester.widget<TextField>(find.byKey(const ValueKey('add-addon')));
      expect(field.controller!.text, clipboard);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(field.focusNode!.hasFocus, isTrue);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await connectSettled(tester);
      expect(requests.single.toString(), 'https://addon.debridio.com/test+only==/manifest.json');
      expect(Store.instance.connected('debridio'), isTrue);
      expect(find.byKey(const ValueKey('add-addon')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('physical Enter submits the current editor value', (tester) async {
    await http.runWithClient(() async {
      await showSettings(tester);
      await tester.tap(find.byTooltip('Add add-on'));
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('add-addon')), 'https://torrentio.strem.fun/test-only/manifest.json');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await connectSettled(tester);
      expect(Store.instance.connected('torrentio'), isTrue);
      expect(requests, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android}));

  testWidgets('the submitted value connects even before the editor controller catches up', (tester) async {
    await http.runWithClient(() async {
      await showSettings(tester);
      await tester.tap(find.byTooltip('Add add-on'));
      await tester.pump();
      final field = tester.widget<TextField>(find.byKey(const ValueKey('add-addon')));
      expect(field.controller!.text, isEmpty);
      field.onSubmitted!('https://addon.debridio.com/test-only/manifest.json');
      await connectSettled(tester);
      expect(Store.instance.connected('debridio'), isTrue);
      expect(requests.single.host, 'addon.debridio.com');
      await tester.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('pointer category selection and playback settings work with no add-on', (tester) async {
    await showSettings(tester);
    final playback = find.widgetWithText(CategoryItem, 'Playback');
    await tester.tap(playback);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Preferred quality'), findsOneWidget);
    expect(Store.instance.hdr, isTrue);
    await tester.tap(find.widgetWithText(ToggleCard, 'HDR'));
    await tester.pump();
    expect(Store.instance.hdr, isFalse);
    expect(Store.instance.hasSource, isFalse);
    await tester.tap(find.widgetWithText(CategoryItem, 'Player'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Autoplay next episode'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android}));
}
