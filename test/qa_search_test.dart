// Regressions found while tracing every control, key and Back path for 7.0.3.
import 'dart:convert';

import 'package:dremio/browse.dart';
import 'package:dremio/detail.dart';
import 'package:dremio/main.dart';
import 'package:dremio/routes.dart';
import 'package:dremio/search.dart';
import 'package:dremio/show_all.dart';
import 'package:dremio/store.dart';
import 'package:dremio/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> setup(WidgetTester t, {Size size = const Size(1280, 720), Map<String, Object> prefs = const {}}) async {
    SharedPreferences.setMockInitialValues(prefs);
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    currentPage.value = 'Home';
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Future<void> frame(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
  }

  Future<void> key(WidgetTester t, LogicalKeyboardKey k) async {
    await t.sendKeyEvent(k);
    await frame(t);
  }

  String? focus() => FocusManager.instance.primaryFocus?.debugLabel;

  // The spacer puts "Show all" where the grid will have a poster.
  Future<void> showRow(WidgetTester t, List<Meta> items) async {
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Screen(
          child: ListView(
            children: [
              const SizedBox(height: 200),
              Shelf(title: 'Trending', items: items, filter: false, onOpen: (_) {}),
            ],
          ),
        ),
      ),
    );
    await frame(t);
  }

  List<Meta> films(int count) => [
    for (var i = 0; i < count; i++) {'id': 'tt$i', 'name': 'Film $i', 'type': 'movie'},
  ];

  Future<void> doubleClick(WidgetTester t, Offset at) async {
    await t.tapAt(at);
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    await t.tapAt(at);
    await frame(t);
  }

  testWidgets('S1: Escape leaves Search in the real app', (t) async {
    await setup(t);
    await t.pumpWidget(const DremioApp());
    await frame(t);
    openSearch(t.element(find.byType(BrowseView)));
    await frame(t);
    expect(find.byType(SearchPage), findsOneWidget);
    await key(t, LogicalKeyboardKey.escape);
    expect(find.byType(SearchPage), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S2: a double-click opens or closes only one screen', (t) async {
    await setup(t);
    await showRow(t, films(45));
    await doubleClick(t, t.getCenter(find.text('Show all')));
    expect(find.byType(ShelfGrid), findsOneWidget);
    expect(find.byType(DetailPage), findsNothing);
    await key(t, LogicalKeyboardKey.enter);
    expect(find.byType(DetailPage), findsOneWidget);
    await doubleClick(t, t.getCenter(find.byKey(const ValueKey('detail-back'))));
    expect(find.byType(DetailPage), findsNothing);
    expect(find.byType(ShelfGrid), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S3: Left from the TV search keyboard opens the sidebar', (t) async {
    await setup(t, size: const Size(960, 540));
    await t.pumpWidget(const MaterialApp(home: SearchPage(television: true)));
    await frame(t);
    expect(focus(), 'Key 0:0');
    await key(t, LogicalKeyboardKey.arrowLeft);
    expect(focus(), 'Home');
    await key(t, LogicalKeyboardKey.arrowRight);
    expect(focus(), 'Key 0:0');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S5: the sidebar still expands on hover after picking the open tab', (t) async {
    await setup(t);
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: const Screen(child: Center(child: Text('Page'))),
      ),
    );
    await frame(t);
    double width() => t.getSize(find.byType(SideRail)).width;
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(900, 400));
    await mouse.moveTo(const Offset(30, 400));
    await frame(t);
    expect(width(), greaterThan(150));
    await t.tap(find.text('Home'));
    await frame(t);
    expect(width(), lessThan(100));
    await mouse.moveTo(const Offset(900, 400));
    await frame(t);
    await mouse.moveTo(const Offset(30, 400));
    await frame(t);
    expect(width(), greaterThan(150));
    await mouse.removePointer();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S6: Enter before results arrive keeps the search field focused', (t) async {
    await setup(t);
    await t.pumpWidget(const MaterialApp(home: SearchPage(television: false)));
    await frame(t);
    await t.enterText(find.byType(TextField), 'dune');
    await t.pump();
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump();
    expect(focus(), 'Search field');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S7: resizing the grid keeps the focused poster', (t) async {
    await setup(t, size: const Size(1440, 900));
    await showRow(t, films(45));
    await t.tap(find.text('Show all'));
    await frame(t);
    for (var i = 0; i < 5; i++) {
      await key(t, LogicalKeyboardKey.arrowDown);
    }
    for (var i = 0; i < 4; i++) {
      await key(t, LogicalKeyboardKey.arrowRight);
    }
    expect(focus(), 'Grid 44');
    t.view.physicalSize = const Size(960, 620);
    await frame(t);
    await frame(t);
    expect(focus(), 'Grid 44');
    expect(FocusManager.instance.primaryFocus!.rect.top, inInclusiveRange(0, 620));
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S8: Left from My List opens the sidebar', (t) async {
    await setup(t, prefs: {
      'saved:tt1': true,
      'meta:tt1': jsonEncode({'id': 'tt1', 'name': 'Film 1', 'type': 'movie'}),
    });
    currentPage.value = 'My List';
    await t.pumpWidget(const MaterialApp(home: Screen(child: LibraryView())));
    await frame(t);
    Focus.of(t.element(find.text('Film 1'))).requestFocus();
    await frame(t);
    await key(t, LogicalKeyboardKey.arrowLeft);
    expect(focus(), 'My List');
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('S9: the grid keeps repeat entries that the row shows', (t) async {
    await setup(t);
    await showRow(t, [...films(2), films(1).first]);
    await t.tap(find.text('Show all'));
    await frame(t);
    expect(find.text('3 titles'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
