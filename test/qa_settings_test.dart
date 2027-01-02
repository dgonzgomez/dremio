// Regressions found while tracing every control, key and Back path for 7.0.3.
import 'dart:convert';

import 'package:dremio/browse.dart';
import 'package:dremio/detail.dart';
import 'package:dremio/letterboxd.dart';
import 'package:dremio/main.dart';
import 'package:dremio/orbit.dart';
import 'package:dremio/routes.dart';
import 'package:dremio/settings.dart';
import 'package:dremio/settings_widgets.dart';
import 'package:dremio/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const torrentio = 'https://torrentio.strem.fun/example/manifest.json';

Map<String, dynamic> film(String id) => {'type': 'movie', 'id': id, 'name': 'Film $id', 'background': '', 'poster': ''};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // net.dart keeps the first client it creates, so every test shares this one.
  final client = MockClient((request) async {
    if (request.url.host == 'torrentio.strem.fun') {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      return http.Response('no', 404);
    }
    final id = request.url.pathSegments.isEmpty ? 'x' : request.url.pathSegments.last.replaceAll('.json', '');
    return http.Response(jsonEncode({'meta': film(id)}), 200);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'Dremio', packageName: 'dev.test', version: '7.0.3', buildNumber: '1', buildSignature: 'test');
    await Store.open();
    currentPage.value = 'Home';
  });

  Future<void> settle(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 420));
    await t.pump();
  }

  Future<void> show(WidgetTester t, Widget app) async {
    t.view.physicalSize = const Size(1280, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(app);
    await settle(t);
  }

  Future<void> press(WidgetTester t, LogicalKeyboardKey key) async {
    await t.sendKeyEvent(key);
    await settle(t);
  }

  FocusNode node(String label) => FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == label && n.context != null);
  bool typing(WidgetTester t) => t.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;

  testWidgets('S1: Escape goes back one step at a time in the real app', (t) async {
    await http.runWithClient(() async {
      await show(t, const DremioApp());
      openSettings(t.element(find.byType(BrowseView)));
      await settle(t);
      // Nothing is connected, so Settings opens on Add-ons.
      await t.tap(find.byTooltip('Add add-on'));
      await settle(t);
      expect(typing(t), isTrue);
      await press(t, LogicalKeyboardKey.escape);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Add an add-on'), findsOneWidget);
      await press(t, LogicalKeyboardKey.escape);
      expect(find.byType(SettingsTile), findsNWidgets(SettingsSection.values.length));
      await press(t, LogicalKeyboardKey.escape);
      expect(find.byType(SettingsPage), findsNothing);
      expect(navigatorKey.currentState!.canPop(), isFalse);
      await t.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('S2: a double-click opens one title, and Back closes one', (t) async {
    await http.runWithClient(() async {
      await show(t, MaterialApp(navigatorKey: navigatorKey, home: const Shell()));
      openDetail(t.element(find.byType(BrowseView)), film('tt1'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      // The second click of a double-click reaches the page that is still fading in.
      openDetail(t.element(find.byType(DetailPage)), film('tt2'));
      await settle(t);
      expect(t.widget<DetailPage>(find.byType(DetailPage)).meta['id'], 'tt1');
      openDetail(t.element(find.byType(DetailPage)), film('tt2'));
      await settle(t);
      expect(t.widget<DetailPage>(find.byType(DetailPage)).meta['id'], 'tt2');
      final back = t.getCenter(find.byKey(const ValueKey('detail-back')));
      await t.tapAt(back);
      await t.pump();
      await t.pump(const Duration(milliseconds: 60));
      await t.tapAt(back);
      await settle(t);
      expect(t.widget<DetailPage>(find.byType(DetailPage)).meta['id'], 'tt1');
      await t.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('S4: the Letterboxd field takes focus and keeps it after a bad name', (t) async {
    await show(t, const MaterialApp(home: SettingsPage()));
    await t.tap(find.widgetWithText(CategoryItem, 'Letterboxd'));
    await settle(t);
    await t.tap(find.text('Link account'));
    await settle(t);
    expect(typing(t), isTrue);
    await t.enterText(find.byType(TextField), '!');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(find.text('That isn’t a Letterboxd username.'), findsOneWidget);
    expect(typing(t), isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S5: Up and Down at the edge of the cards stay on the page', (t) async {
    await show(t, const MaterialApp(home: SettingsPage()));
    await t.tap(find.widgetWithText(CategoryItem, 'Updates'));
    await settle(t);
    for (final key in [LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowUp]) {
      await press(t, key);
      expect(node('Settings content').hasFocus, isTrue);
      expect(find.text('Check for updates'), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S6: a failed add-on link returns focus to the field', (t) async {
    await http.runWithClient(() async {
      await show(t, const MaterialApp(home: SettingsPage()));
      await t.tap(find.byTooltip('Add add-on'));
      await settle(t);
      await t.enterText(find.byType(TextField), torrentio);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pump();
      expect(find.text('Connecting…'), findsOneWidget);
      await settle(t);
      expect(find.text('Couldn’t connect. Check the link and try again.'), findsOneWidget);
      expect(typing(t), isTrue);
      await t.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('S7: double-clicking a tile opens that category', (t) async {
    FlutterSecureStorage.setMockInitialValues({'source:torrentio': torrentio});
    await Store.open();
    await show(t, const MaterialApp(home: SettingsPage()));
    final tile = t.getCenter(find.widgetWithText(SettingsTile, 'Add-ons'));
    await t.tapAt(tile);
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(tile);
    await settle(t);
    expect(find.text('Add an add-on'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S8: Orbit notices an account linked in Settings', (t) async {
    await show(t, const MaterialApp(home: Scaffold(body: OrbitView())));
    expect(find.text('Link Letterboxd'), findsOneWidget);
    Store.instance.setString('letterboxd', 'dave');
    Letterboxd.instance.changes.value++;
    await settle(t);
    expect(find.text('Link Letterboxd'), findsNothing);
    expect(find.text('Import who I follow'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
