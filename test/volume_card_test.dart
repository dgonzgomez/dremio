import 'package:dremio/volume_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('volume card toggles Dialogue boost and mute from the remote', (tester) async {
    final boostFocus = FocusNode(), muteFocus = FocusNode();
    var boost = false, muted = false, closed = false;
    KeyEventResult key(FocusNode _, KeyEvent e) {
      if (e is! KeyDownEvent) return KeyEventResult.ignored;
      if (e.logicalKey == LogicalKeyboardKey.arrowUp) boostFocus.requestFocus();
      if (e.logicalKey == LogicalKeyboardKey.arrowDown) boostFocus.hasFocus ? muteFocus.requestFocus() : closed = true;
      return e.logicalKey == LogicalKeyboardKey.select ? KeyEventResult.ignored : KeyEventResult.handled;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: StatefulBuilder(
            builder: (context, setState) => Center(
              child: VolumeCard(
                boost: boost,
                muted: muted,
                boostFocus: boostFocus,
                muteFocus: muteFocus,
                onBoost: () => setState(() => boost = !boost),
                onMute: () => setState(() => muted = !muted),
                onKey: key,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Dialogue boost'), findsOneWidget);
    expect(find.text('Mute'), findsOneWidget);
    muteFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(boostFocus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(boost, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    expect(muted, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(closed, isTrue);
    await tester.pump(const Duration(milliseconds: 500));
  });
}
