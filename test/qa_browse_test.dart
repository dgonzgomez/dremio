// Regressions found while tracing every control, key and Back path for 7.0.3.
import 'package:dremio/browse.dart';
import 'package:dremio/letterboxd.dart';
import 'package:dremio/main.dart';
import 'package:dremio/orbit.dart';
import 'package:dremio/remote_navigation.dart';
import 'package:dremio/store.dart';
import 'package:dremio/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> open(WidgetTester t, {Map<String, Object> prefs = const {}, String page = 'Home'}) async {
    SharedPreferences.setMockInitialValues(prefs);
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    currentPage.value = page;
    addTearDown(() => currentPage.value = 'Home');
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  Future<void> frame(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump();
  }

  FocusNode named(String label) => FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == label && n.context != null);

  testWidgets('BR-01 the Escape key goes back from a stacked page and from a tab', (t) async {
    await open(t, page: 'Movies');
    await t.pumpWidget(const DremioApp());
    await frame(t);
    navigatorKey.currentState!.push(fade<void>(const Scaffold(body: Text('Stacked'))));
    await frame(t);
    expect(find.text('Stacked'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await frame(t);
    expect(find.text('Stacked'), findsNothing);
    expect(currentPage.value, 'Movies', reason: 'one press goes back once');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await frame(t);
    expect(currentPage.value, 'Home');
    await t.pumpWidget(const SizedBox());
  }, skip: !desktop);

  testWidgets('BR-02 Left from My List opens the sidebar and Right returns', (t) async {
    await open(t, page: 'My List', prefs: {'saved:tt1': true, 'meta:tt1': '{"id":"tt1","name":"Film","type":"movie"}'});
    await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const Shell()));
    await frame(t);
    final film = Focus.of(t.element(find.text('Film')));
    film.requestFocus();
    await frame(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await frame(t);
    expect(named('My List').hasPrimaryFocus, isTrue);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await frame(t);
    expect(film.hasPrimaryFocus, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('BR-02 an empty My List still lets Left reach the sidebar', (t) async {
    await open(t, page: 'My List');
    await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const Shell()));
    await frame(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await frame(t);
    expect(named('My List').hasPrimaryFocus, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('BR-03 both row arrows are clickable with the mouse', (t) async {
    await open(t);
    await t.pumpWidget(
      MaterialApp(
        home: Screen(
          child: ListView(
            children: [
              Shelf(
                title: 'Trending',
                filter: false,
                items: [
                  for (var i = 0; i < 20; i++) {'id': 'tt$i', 'name': 'Film $i', 'type': 'movie'},
                ],
                onOpen: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await frame(t);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(600, 600));
    await mouse.moveTo(const Offset(600, 150));
    await frame(t);
    final row = t.state<ScrollableState>(find.descendant(of: find.byType(Shelf), matching: find.byType(Scrollable)).first);
    Future<void> click(IconData icon) async {
      await mouse.moveTo(t.getCenter(find.byIcon(icon)));
      await t.pump();
      await mouse.down(t.getCenter(find.byIcon(icon)));
      await mouse.up();
      await frame(t);
    }

    await click(Icons.chevron_right);
    expect(row.position.pixels, greaterThan(0));
    expect(t.getRect(find.byIcon(Icons.chevron_left)).left, greaterThanOrEqualTo(railWidth));
    await click(Icons.chevron_left);
    expect(row.position.pixels, 0);
    await mouse.removePointer();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('BR-04 the sidebar still opens on hover after clicking the open tab', (t) async {
    await open(t);
    await t.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const Shell()));
    await frame(t);
    double width() => t.getSize(find.byType(SideRail)).width;
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 600));
    final home = Offset(38, t.getCenter(find.text('Home')).dy);
    await mouse.moveTo(home);
    await frame(t);
    expect(width(), greaterThan(150));
    await mouse.down(home);
    await mouse.up();
    await frame(t);
    await mouse.moveTo(const Offset(700, 600));
    await frame(t);
    expect(width(), lessThan(100));
    await mouse.moveTo(home);
    await frame(t);
    expect(width(), greaterThan(150));
    await mouse.removePointer();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('BR-05 a page opened while a row is scrolling keeps focus', (t) async {
    await open(t);
    final top = FocusNode(debugLabel: 'Opened page');
    addTearDown(top.dispose);
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Scaffold(
          body: RemoteBrowseList(
            heroExtent: 400,
            shelfExtent: 300,
            hero: SizedBox(
              height: 400,
              child: Focus(
                autofocus: true,
                onKeyEvent: (_, e) {
                  if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.enter) return KeyEventResult.ignored;
                  navigatorKey.currentState!.push(fade<void>(Scaffold(body: Focus(focusNode: top, autofocus: true, child: const Text('Opened')))));
                  return KeyEventResult.handled;
                },
                child: const Text('Hero'),
              ),
            ),
            shelves: [
              for (var i = 0; i < 4; i++) Focus(child: Text('Row $i')),
            ],
          ),
        ),
      ),
    );
    await frame(t);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump(const Duration(milliseconds: 120));
    await t.pump(const Duration(milliseconds: 16));
    await frame(t);
    expect(find.text('Opened'), findsOneWidget);
    expect(top.hasPrimaryFocus, isTrue);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('BR-06 Orbit notices an account linked in Settings', (t) async {
    await open(t);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: OrbitView())));
    await frame(t);
    expect(find.text('Link Letterboxd'), findsOneWidget);
    Store.instance.setString('letterboxd', 'dave');
    Store.instance.setString('lb:me', '{"username":"dave","name":"Dave","avatar":""}');
    Letterboxd.instance.changes.value++;
    await frame(t);
    expect(find.text('Link Letterboxd'), findsNothing);
    expect(find.text('Import who I follow'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
