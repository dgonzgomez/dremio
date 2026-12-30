import 'dart:ui';

import 'package:dremio/theme.dart';
import 'package:dremio/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Color? background(WidgetTester tester, String label) {
  final container = find.descendant(
    of: find.widgetWithText(Pill, label),
    matching: find.byType(AnimatedContainer),
  );
  return (tester.widget<AnimatedContainer>(container).decoration
          as BoxDecoration)
      .color;
}

void main() {
  testWidgets(
    'movie action highlight follows focus and pointer without leaving Play green',
    (tester) async {
      final play = FocusNode(), saved = FocusNode();
      await tester.pumpWidget(
        MaterialApp(
          theme: dremioTheme(),
          home: Scaffold(
            body: Row(
              children: [
                Pill(
                  label: 'Play',
                  primary: true,
                  focusOnly: true,
                  autofocus: true,
                  focusNode: play,
                  onTap: () {},
                ),
                const SizedBox(width: 20),
                Pill(
                  label: 'My List',
                  focusOnly: true,
                  focusNode: saved,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(background(tester, 'Play'), const Color(0xffd5ff91));
      saved.requestFocus();
      await tester.pump();
      expect(background(tester, 'Play'), const Color(0xcc202b23));
      expect(background(tester, 'My List'), const Color(0xffd5ff91));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(700, 500));
      await mouse.moveTo(tester.getCenter(find.widgetWithText(Pill, 'Play')));
      await tester.pump();
      expect(play.hasPrimaryFocus, true);
      expect(background(tester, 'My List'), const Color(0xcc202b23));
      saved.requestFocus();
      await tester.pump();
      expect(background(tester, 'Play'), const Color(0xcc202b23));
      expect(background(tester, 'My List'), const Color(0xffd5ff91));
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
      play.dispose();
      saved.dispose();
    },
  );

  testWidgets('preference pills retain their selected-state color', (
    tester,
  ) async {
    final other = FocusNode();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              Pill(label: '1080p', primary: true, onTap: () {}),
              Pill(label: 'Other', focusNode: other, onTap: () {}),
            ],
          ),
        ),
      ),
    );
    other.requestFocus();
    await tester.pump();
    expect(background(tester, '1080p'), green);
    await tester.pumpWidget(const SizedBox());
    other.dispose();
  });
}
