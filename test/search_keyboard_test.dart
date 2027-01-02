import 'package:dremio/main.dart';
import 'package:dremio/search.dart';
import 'package:dremio/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Up and Down land on the key covering the same column', () {
    final rows = searchKeyRows();
    expect(rows.take(4).every((r) => r.length == searchColumns), isTrue);
    expect(rows.take(4).expand((r) => r).map((k) => k.value).join(), "abcdefghijklmnopqrstuvwxyz'-");
    // From "v" (row 3, column 0) down to the 2-wide mode key, from "z" (column 4) to Space (columns 2–4).
    expect(searchKeyStep(rows, 3, 0, 1), (4, 0));
    expect(searchKeyStep(rows, 3, 4, 1), (4, 1));
    expect(searchKeyStep(rows, 3, 5, 1), (4, 2));
    expect(searchKeyStep(rows, 3, 6, 1), (4, 3));
    // And back up from Space goes to the column it starts at.
    expect(searchKeyStep(rows, 4, 1, -1), (3, 2));
    expect(searchKeyStep(rows, 0, 3, -1), (0, 3));
  });

  test('suggestions put matching recent searches before catalog titles', () {
    final titles = ['The Bear', 'Bears of the North', 'Breaking Bad', 'Barbie'];
    expect(searchSuggestions('', ['dune', 'the bear'], titles), ['dune', 'the bear']);
    expect(searchSuggestions('b', ['barbie', 'dune'], titles), ['barbie', 'bears of the north', 'breaking bad', 'the bear']);
    expect(searchSuggestions('bear', const [], titles, count: 2), ['bears of the north', 'the bear']);
    // The exact text already typed isn't offered back.
    expect(searchSuggestions('barbie', ['barbie'], titles), isEmpty);
  });

  test('the top result is the best name match, preferring titles the catalogs know', () {
    final results = [
      {'id': 'm1', 'type': 'movie', 'name': 'Breathless'},
      {'id': 's1', 'type': 'series', 'name': 'Breaking Bad'},
      {'id': 'm2', 'type': 'movie', 'name': 'Breakdown'},
      {'id': 's2', 'type': 'series', 'name': 'Prison Break'},
    ];
    expect(searchTopIndex(results, 'brea', const {}), 0);
    expect(searchTopIndex(results, 'brea', const {'s1'}), 1);
    expect(searchTopIndex(results, 'breakdown', const {'s1'}), 2);
    expect(searchTopIndex(results, 'prison', const {}), 3);
  });

  testWidgets('remote typing, deleting and moving around the on-screen keyboard', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    currentPage.value = 'Search';
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: SearchPage(television: true)));
    // Focused keys bob gently on desktop, so wait a fixed time instead of for stillness.
    Future<void> settle() => tester.pump(const Duration(milliseconds: 300));
    await settle();

    FocusNode node(String label) => FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == label && n.context != null);
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
      await settle();
    }

    expect(find.byType(TextField), findsNothing);
    String typed() {
      final value = tester.widget<Text>(find.byKey(const ValueKey('tv-query'))).data!;
      return value == 'Movies and series' ? '' : value;
    }

    node('Key 0:0').requestFocus();
    await settle();
    // d-u-n-e: right x3, select; up/down to reach u (row 2, col 6) etc.
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowRight);
    expect(node('Key 0:3').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.select);
    expect(typed(), 'd');
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.arrowDown);
    expect(node('Key 3:3').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    // Column 3 sits under the Space key.
    expect(node('Key 4:1').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.select);
    expect(typed(), 'd ');
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.select);
    expect(typed(), 'd');
    // Holding Right stops at the row's end when there are no results to move into.
    for (var i = 0; i < 4; i++) {
      await press(LogicalKeyboardKey.arrowRight);
    }
    expect(node('Key 4:3').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.select);
    expect(typed(), '');

    // A Bluetooth keyboard or phone remote types straight in while a key is focused.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyO, character: 'o');
    await tester.pump();
    expect(typed(), 'o');
    await press(LogicalKeyboardKey.backspace);
    expect(typed(), '');
    await tester.pump(const Duration(seconds: 1));
  });
}
