import 'package:dremio/player_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Audio & Subtitles panel: columns, remote moves, picks stay open', (tester) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? audio, subtitle;
    var outside = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Focus(
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent) outside++;
            return KeyEventResult.ignored;
          },
          child: TrackPanel(
            audio: const ['Auto', 'English · 5.1', 'Spanish'],
            audioSelected: 1,
            subtitles: const ['Off', 'English', 'English SDH'],
            subtitleSelected: 0,
            onAudio: (i) => audio = i,
            onSubtitle: (i) => subtitle = i,
            onClose: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    FocusNode node(String label) => FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == label && n.context != null);
    Future<void> press(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('Subtitles'), findsOneWidget);
    // Opens on the audio track in use.
    expect(node('Audio 1').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.select);
    expect(audio, 2);
    await press(LogicalKeyboardKey.arrowDown);
    expect(node('Audio 2').hasPrimaryFocus, isTrue);
    // Right lands on the subtitle in use, then down to pick one.
    await press(LogicalKeyboardKey.arrowRight);
    expect(node('Subtitle 0').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.select);
    expect(subtitle, 1);
    await press(LogicalKeyboardKey.arrowRight);
    expect(node('Subtitle 1').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowLeft);
    expect(node('Audio 1').hasPrimaryFocus, isTrue);
    expect(outside, 0);
  });
}
