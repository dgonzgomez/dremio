// Back is on the page itself: nobody should have to open the sidebar to leave a screen.
import 'dart:convert';

import 'package:dremio/browse.dart';
import 'package:dremio/detail.dart';
import 'package:dremio/main.dart';
import 'package:dremio/remote_navigation.dart';
import 'package:dremio/routes.dart';
import 'package:dremio/search.dart';
import 'package:dremio/settings.dart';
import 'package:dremio/settings_widgets.dart';
import 'package:dremio/store.dart';
import 'package:dremio/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final client = MockClient(
    (_) async => http.Response(
      jsonEncode({
        'meta': {
          'id': 'tt1',
          'type': 'series',
          'name': 'Show',
          'videos': [
            for (var i = 1; i <= 30; i++) {'id': 'tt1:1:$i', 'season': 1, 'episode': i, 'name': 'Episode $i', 'overview': 'Plot'},
          ],
        },
      }),
      200,
    ),
  );

  Future<void> frame(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 420));
    await t.pump();
  }

  Future<void> start(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    PackageInfo.setMockInitialValues(appName: 'Dremio', packageName: 'dev.test', version: '7.0.3', buildNumber: '1', buildSignature: 'test');
    await Store.open();
    currentPage.value = 'Home';
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const Shell()));
    await frame(t);
  }

  void clearOfSidebar(WidgetTester t, Finder back) {
    expect(back.hitTestable(), findsOneWidget);
    expect(t.getRect(back).left, greaterThanOrEqualTo(railWidth));
  }

  testWidgets('Search has its own Back button', (t) async {
    await http.runWithClient(() async {
      await start(t);
      openSearch(t.element(find.byType(BrowseView)));
      await frame(t);
      clearOfSidebar(t, find.byType(PageBack));
      await t.tap(find.byType(PageBack));
      await frame(t);
      expect(find.byType(SearchPage), findsNothing);
      await t.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('Settings goes back to its overview, then out', (t) async {
    await http.runWithClient(() async {
      await start(t);
      openSettings(t.element(find.byType(BrowseView)));
      await frame(t);
      // Nothing is connected, so Settings opens on Add-ons.
      clearOfSidebar(t, find.byType(PageBack));
      await t.tap(find.byType(PageBack));
      await frame(t);
      expect(find.byType(SettingsTile), findsWidgets);
      clearOfSidebar(t, find.byType(PageBack));
      await t.tap(find.byType(PageBack));
      await frame(t);
      expect(find.byType(SettingsPage), findsNothing);
      await t.pumpWidget(const SizedBox());
    }, () => client);
  });

  testWidgets('a title page keeps Back on screen down by the episodes', (t) async {
    await http.runWithClient(() async {
      await start(t);
      openDetail(t.element(find.byType(BrowseView)), {'id': 'tt1', 'type': 'series', 'name': 'Show'});
      await frame(t);
      const pinned = ValueKey('detail-back-pinned');
      clearOfSidebar(t, find.byKey(const ValueKey('detail-back')));
      expect(find.byKey(pinned), findsNothing);
      await t.drag(find.byType(RemoteDetailList), const Offset(0, -500));
      await frame(t);
      clearOfSidebar(t, find.byKey(pinned));
      await t.tap(find.byKey(pinned));
      await frame(t);
      expect(find.byType(DetailPage), findsNothing);
      await t.pumpWidget(const SizedBox());
    }, () => client);
  });
}
