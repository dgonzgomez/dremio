import 'package:dremio/browse.dart';
import 'package:dremio/main.dart';
import 'package:dremio/store.dart';
import 'package:dremio/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.macOS]) {
    testWidgets(
      'desktop route and visible cursor sweep on $platform',
      (t) async {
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
        t.view.physicalSize = const Size(1440, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        await http.runWithClient(
          () async {
            await t.pumpWidget(
              MaterialApp(
                theme: ThemeData(platform: platform),
                navigatorKey: navigatorKey,
                home: const Shell(),
              ),
            );
            final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
            await mouse.addPointer(location: const Offset(200, 100));
            Future<void> check(String page) async {
              await t.pump();
              await t.pump(const Duration(milliseconds: 420));
              await t.pump();
              for (final pos in [
                const Offset(410, 180),
                const Offset(576, 413),
                const Offset(32, 300),
                const Offset(930, 430),
              ]) {
                await mouse.moveTo(pos);
                await t.pump(const Duration(milliseconds: 300));
                final cursor = t.binding.mouseTracker.debugDeviceActiveCursor(
                  1,
                );
                expect(cursor, isNotNull);
                expect(cursor, isNot(SystemMouseCursors.none), reason: page);
              }
              expect(t.takeException(), isNull, reason: page);
            }

            for (final tab in [
              'Home',
              'Movies',
              'Series',
              'Orbit',
              'History',
              'My List',
              'Lookback:2000',
            ]) {
              currentPage.value = tab;
              await check(tab);
            }
            currentPage.value = 'Movies';
            await check('Movies');
            final origin = t.element(find.byType(BrowseView));
            for (final type in ['movie', 'series']) {
              openDetail(origin, {
                'type': type,
                'id': 'tt123',
                'name': 'Example',
                'background': '',
                'poster': '',
              });
              await check(type);
              goBack();
              await check('return');
              expect(find.byType(BrowseView), findsOneWidget);
            }
            openSearch(origin);
            await check('Search');
            goBack();
            await check('Movies');
            openSettings(origin);
            await check('Settings');
            goBack();
            await check('Overview');
            goBack();
            await check('Movies');
            expect(currentPage.value, 'Movies');
            expect(navigatorKey.currentState!.canPop(), isFalse);
            await mouse.removePointer();
            await t.pumpWidget(const SizedBox());
          },
          () => MockClient(
            (_) async => http.Response(
              '{"meta":{"name":"Example","id":"tt123","videos":[]}}',
              200,
            ),
          ),
        );
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
