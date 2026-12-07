import 'package:dremio/source_picker.dart';
import 'package:dremio/store.dart';
import 'package:dremio/stream_info.dart';
import 'package:dremio/streams.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const torrentio = {
  'name': '[RD+] Torrentio\n1080p',
  'title': 'Dune.Part.Two.2024.1080p.WEB-DL.DDP5.1.Atmos.H.264-FLUX\n👤 152 💾 6.43 GB ⚙️ TorrentGalaxy\nMulti Audio / 🇬🇧 / 🇮🇹',
  'url': 'https://t.example/1',
  'behaviorHints': {'filename': 'Dune.Part.Two.2024.1080p.WEB-DL.DDP5.1.Atmos.H.264-FLUX.mkv'},
};
const comet = {
  'name': '[RD⚡] Comet 4K',
  'description': '📄 Dune Part Two 2024 2160p UHD BluRay REMUX HDR10 HEVC TrueHD 7.1 Atmos-FGT\n💾 74.2 GB 🔎 ThePirateBay\n🌐 en',
  'url': 'https://c.example/2',
};
const cam = {
  'name': '[RD download] Torrentio\n720p',
  'title': 'Some.Movie.2024.720p.HDCAM.x264-GRP\n👤 3 💾 1.1 GB ⚙️ 1337x',
  'url': 'https://t.example/3',
};

void main() {
  test('stream entries become readable facts', () {
    final t = describeStream(Map.of(torrentio));
    expect(t.addon, 'Torrentio');
    expect(t.tracker, 'TorrentGalaxy');
    expect(t.summary, 'WEB-DL  ·  H.264  ·  Atmos 5.1');
    expect(t.seeders, 152);
    expect(t.languages, ['Multi', '🇬🇧', '🇮🇹']);
    expect(t.instant, isTrue);
    expect(t.release, startsWith('Dune.Part.Two.2024'));

    final c = describeStream(Map.of(comet));
    expect(c.addon, 'Comet');
    expect(c.summary, 'Remux  ·  HEVC  ·  Atmos 7.1');
    expect(c.hdr, 'HDR');
    expect(c.instant, isTrue);
    expect(c.release, startsWith('Dune Part Two 2024 2160p'));
    expect(c.tracker, 'ThePirateBay');

    final x = describeStream(Map.of(cam));
    expect(x.risky, isTrue);
    expect(x.instant, isFalse);
    expect(x.codec, 'H.264');
    // A year next to a resolution isn't mistaken for 5.1 audio.
    expect(describeStream({'title': 'Film.2025.1080p.WEB-DL.AAC-GRP'}).audio, 'AAC');
  });

  test('file sizes read naturally', () {
    expect(sizeText(6.43), '6.4 GB');
    expect(sizeText(74.2), '74 GB');
    expect(sizeText(.5), '512 MB');
  });

  testWidgets('remote moves through sources and filters, and arrows never leave the panel', (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await Store.open();
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final choices = [for (final s in [torrentio, comet, cam]) StreamChoice(Map.of(s), '1080p')];
    int? picked;
    var outside = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Focus(
          // Stands in for the player, which would seek on arrows that escape.
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent) outside++;
            return KeyEventResult.ignored;
          },
          child: SourcePanel(choices: choices, current: 1, status: 'Playing', onPick: (i) => picked = i, onClose: () {}),
        ),
      ),
    );
    await tester.pump();
    Future<void> press(LogicalKeyboardKey k) async {
      await tester.sendKeyEvent(k);
      await tester.pump(const Duration(milliseconds: 300));
    }

    FocusNode node(String label) => FocusManager.instance.rootScope.descendants.firstWhere((n) => n.debugLabel == label && n.context != null);
    // Opens on the source that's playing.
    expect(node('Source 1').hasPrimaryFocus, isTrue);
    expect(find.text('PLAYING'), findsOneWidget);
    expect(find.text('BEST MATCH'), findsOneWidget);
    await press(LogicalKeyboardKey.arrowDown);
    expect(node('Source 2').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowDown);
    expect(node('Source 2').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowRight);
    await press(LogicalKeyboardKey.arrowUp);
    await press(LogicalKeyboardKey.arrowUp);
    expect(node('Source 0').hasPrimaryFocus, isTrue);
    // Up from the first source reaches the quality filters.
    await press(LogicalKeyboardKey.arrowUp);
    expect(node('Source filter All').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.arrowRight);
    expect(node('Source filter 4K').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.select);
    expect(find.byType(SourceRow), findsOneWidget);
    await press(LogicalKeyboardKey.arrowDown);
    expect(node('Source 1').hasPrimaryFocus, isTrue);
    await press(LogicalKeyboardKey.select);
    expect(picked, 1);
    expect(outside, 0);
  });
}
