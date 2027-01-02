import 'dart:convert';

import 'package:dremio/search.dart';
import 'package:dremio/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final client = MockClient(
    (request) async => http.Response(
      jsonEncode({
        'metas': request.url.path.contains('/movie/')
            ? [
                {'id': 'tt123', 'type': 'movie', 'name': 'Dune', 'poster': '', 'background': '', 'genres': <String>[]},
              ]
            : [],
      }),
      200,
    ),
  );

  for (final platform in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android]) {
    testWidgets('$platform search input leaves no collapsed strip and Left restores it', (tester) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      await Store.open();
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: SearchPage()));
        await tester.pump();
        expect(find.byKey(const ValueKey('search-keyboard-panel')), findsNothing);
        expect(find.byKey(const ValueKey('key-a')), findsNothing);
        final panel = find.byKey(const ValueKey('search-input'));
        final height = tester.getSize(panel).height;
        expect(height, greaterThan(40));
        await tester.enterText(find.byType(TextField), 'dune');
        await tester.pump(const Duration(milliseconds: 400));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text('TOP RESULT'), findsOneWidget);
        final before = tester.getTopLeft(find.text('TOP RESULT')).dy;
        final play = FocusManager.instance.rootScope.descendants.firstWhere((node) => node.debugLabel == 'Top result play' && node.context != null);
        play.requestFocus();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(play.hasPrimaryFocus, isTrue);
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.getSize(panel).height, 0);
        expect(tester.getTopLeft(find.text('TOP RESULT')).dy, lessThan(before - 35));
        expect(tester.widget<TextField>(find.byType(TextField, skipOffstage: false)).controller!.text, 'dune');
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.getSize(panel).height, greaterThan(40));
        expect(tester.widget<TextField>(find.byType(TextField, skipOffstage: false)).controller!.text, 'dune');
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      }, () => client);
    }, variant: TargetPlatformVariant.only(platform));
  }
}
