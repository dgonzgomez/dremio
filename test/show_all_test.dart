import 'package:dremio/browse.dart';
import 'package:dremio/detail.dart';
import 'package:dremio/main.dart';
import 'package:dremio/remote_navigation.dart';
import 'package:dremio/show_all.dart';
import 'package:dremio/store.dart';
import 'package:dremio/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<void> frame(WidgetTester t) async {
    await t.pump();
    await t.pump(const Duration(milliseconds: 320));
    await t.pump();
  }

  Future<void> show(WidgetTester t, int count) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final items = <Meta>[
      for (int i = 0; i < count; i++)
        {'id': 'tt$i', 'name': 'Film $i', 'type': 'movie'},
    ];
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Screen(
          child: ListView(
            children: [
              Shelf(
                title: 'Trending',
                items: items.take(20).toList(),
                more: () => items,
                filter: false,
                onOpen: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await frame(t);
  }

  Future<void> key(WidgetTester t, LogicalKeyboardKey k) async {
    await t.sendKeyEvent(k);
    await frame(t);
  }

  String? focus() => FocusManager.instance.primaryFocus?.debugLabel;

  testWidgets(
    'empty shelf has no action and one title has no phantom neighbours',
    (t) async {
      await show(t, 0);
      expect(find.text('Show all'), findsNothing);
      await show(t, 1);
      await t.tap(find.text('Show all'));
      await frame(t);
      expect(find.text('1 title'), findsOneWidget);
      expect(focus(), 'Grid 0');
      await key(t, LogicalKeyboardKey.arrowRight);
      await key(t, LogicalKeyboardKey.arrowDown);
      expect(focus(), 'Grid 0');
      await key(t, LogicalKeyboardKey.arrowUp);
      expect(focus(), 'Grid back');
      await key(t, LogicalKeyboardKey.enter);
      expect(find.byType(ShelfGrid), findsNothing);
    },
  );

  testWidgets(
    'grid goes beyond the shelf, clamps repeats and restores detail and row positions',
    (t) async {
      await show(t, 45);
      final shelf = FocusManager.instance.rootScope.descendants.firstWhere(
        (n) => n.debugLabel == 'Shelf',
      );
      final cards =
          shelf.traversalDescendants
              .where((n) => n.traversalDescendants.isEmpty)
              .toList()
            ..sort((a, b) => a.rect.left.compareTo(b.rect.left));
      cards.last.requestFocus();
      await t.pump();
      await frame(t);
      final x = cards.last.rect.left;
      expect(x, lessThan(1280));
      await key(t, LogicalKeyboardKey.contextMenu);
      expect(focus(), 'Show all');
      await key(t, LogicalKeyboardKey.select);
      expect(find.text('45 titles'), findsOneWidget);
      expect(focus(), 'Grid 0');
      await t.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      for (int i = 0; i < 12; i++) {
        await t.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
        await t.pump(const Duration(milliseconds: 20));
      }
      await t.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      expect(focus(), 'Grid 6');
      for (int i = 0; i < 9; i++) {
        await key(t, LogicalKeyboardKey.arrowDown);
      }
      expect(focus(), 'Grid 44');
      expect(find.text('Film 44'), findsOneWidget);
      await key(t, LogicalKeyboardKey.enter);
      expect(find.byType(DetailPage), findsOneWidget);
      goBack();
      await frame(t);
      expect(focus(), 'Grid 44');
      goBack();
      await frame(t);
      expect(focus(), 'Show all');
      expect(cards.last.rect.left, closeTo(x, 1));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('remote lands on posters, and Show all returns to its row', (t) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final hero = FocusNode(debugLabel: 'Hero');
    addTearDown(hero.dispose);
    var returned = 0;
    Shelf shelf(String title, int count) => Shelf(
      title: title,
      items: [
        for (int i = 0; i < count; i++)
          {'id': '$title$i', 'name': '$title $i', 'type': 'movie'},
      ],
      filter: false,
      onOpen: (_) {},
      onReturn: () => returned++,
    );
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        home: Scaffold(
          body: Builder(
            builder: (context) => RemoteBrowseList(
              heroExtent: 100,
              shelfExtent: shelfRowExtent(context),
              hero: SizedBox(
                height: 100,
                child: Focus(focusNode: hero, autofocus: true, child: const Text('Hero')),
              ),
              // The second row is short, so its button is nearer than any poster from the right edge.
              shelves: [shelf('Long', 20), shelf('Short', 3)],
            ),
          ),
        ),
      ),
    );
    await frame(t);
    FocusNode row(String title) => FocusManager.instance.rootScope.descendants.firstWhere(
      (n) => n.debugLabel == 'Shelf' && n.context!.findAncestorWidgetOfExactType<Shelf>()!.title == title,
    );
    final posters = row('Long').traversalDescendants.where((n) => n.traversalDescendants.isEmpty).toList()
      ..sort((a, b) => a.rect.left.compareTo(b.rect.left));
    posters[6].requestFocus();
    await frame(t);
    await key(t, LogicalKeyboardKey.arrowDown);
    await frame(t);
    expect(row('Short').hasFocus, isTrue);
    final poster = FocusManager.instance.primaryFocus;
    await key(t, LogicalKeyboardKey.contextMenu);
    expect(focus(), 'Show all');
    await key(t, LogicalKeyboardKey.arrowRight);
    expect(focus(), 'Show all');
    await key(t, LogicalKeyboardKey.arrowDown);
    expect(FocusManager.instance.primaryFocus, poster);
    await key(t, LogicalKeyboardKey.contextMenu);
    await key(t, LogicalKeyboardKey.enter);
    expect(find.text('3 titles'), findsOneWidget);
    expect(returned, 0);
    goBack();
    await frame(t);
    expect(returned, 1);
    expect(focus(), 'Show all');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
