/// What an add-on's stream entry says about the file, pulled out of its free-form name, title and
/// description (Torrentio, Comet and Debridio each write these differently).
class StreamInfo {
  const StreamInfo({
    this.release = '',
    this.addon = '',
    this.tracker = '',
    this.kind = '',
    this.codec = '',
    this.audio = '',
    this.hdr = '',
    this.languages = const [],
    this.seeders,
    this.instant = false,
    this.risky = false,
  });

  /// The release or file name, e.g. "The.Movie.2023.1080p.WEB-DL.DDP5.1.H.264-GROUP".
  final String release;

  /// The add-on ("Torrentio") and the site it found the file on ("TorrentGalaxy").
  final String addon, tracker;

  /// "Remux", "BluRay", "WEB-DL", "WEBRip", "HDTV" or "CAM".
  final String kind;

  /// "H.264", "HEVC" or "AV1".
  final String codec;

  /// The best audio format mentioned, with channels: "Atmos 7.1", "DD+ 5.1", "AAC 2.0".
  final String audio;

  /// "HDR10+", "HDR" or "".
  final String hdr;

  /// Flags or "Multi", as the add-on lists them.
  final List<String> languages;
  final int? seeders;

  /// Already cached on the debrid service, so it starts right away.
  final bool instant;

  /// A camera or telesync copy: poor picture and sound.
  final bool risky;

  /// "WEB-DL · H.264 · DD+ 5.1", or "" when the add-on said nothing useful.
  String get summary => [kind, codec, audio].where((s) => s.isNotEmpty).join('  ·  ');
}

final _flag = RegExp('[\u{1F1E6}-\u{1F1FF}]{2}', unicode: true);

StreamInfo describeStream(Map<String, dynamic> s) {
  final name = '${s['name'] ?? ''}', title = '${s['title'] ?? ''}', description = '${s['description'] ?? ''}';
  final filename = '${(s['behaviorHints'] as Map?)?['filename'] ?? ''}';
  final detail = title.isNotEmpty ? title : description;
  final all = '$name\n$detail\n$filename';
  final t = all.toLowerCase();
  bool has(String pattern) => RegExp(pattern).hasMatch(t);

  // The release is the file name if given, else the first line that reads like one.
  var release = filename;
  if (release.isEmpty) {
    for (final line in detail.split('\n')) {
      final clean = line.replaceAll(RegExp(r'^[^\w\[(]+'), '').trim();
      if (clean.isEmpty || RegExp(r'^(👤|💾|⚙️|🔎|🌐)').hasMatch(line.trim())) continue;
      release = clean;
      break;
    }
  }

  // "[RD+] Torrentio\n1080p" or "[RD⚡] Comet 1080p" -> "Torrentio" / "Comet".
  final addon = name
      .split('\n')
      .first
      .replaceAll(RegExp(r'\[[^\]]*\]'), '')
      .replaceAll(RegExp(r'\b(4k|2160p|1080p|720p|480p|360p|uhd|fhd|hd|sd)\b', caseSensitive: false), '')
      .replaceAll(RegExp(r'[⚡+|•]'), '')
      .trim();

  final tracker = RegExp(r'(?:⚙️|🔎)\s*([^\n👤💾🌐]+)').firstMatch(all)?.group(1)?.trim() ?? '';

  final kind = has(r'remux')
      ? 'Remux'
      : has(r'blu-?ray|bdrip|brrip|\bbd\b')
      ? 'BluRay'
      : has(r'web-?rip')
      ? 'WEBRip'
      : has(r'web-?dl|\bweb\b')
      ? 'WEB-DL'
      : has(r'hdtv')
      ? 'HDTV'
      : has(r'\bcam\b|hdcam|\bts\b|telesync|\btc\b|hdts')
      ? 'CAM'
      : '';

  final codec = has(r'x265|h\.?265|hevc')
      ? 'HEVC'
      : has(r'\bav1\b')
      ? 'AV1'
      : has(r'x264|h\.?264|\bavc\b')
      ? 'H.264'
      : '';

  final format = has(r'atmos')
      ? 'Atmos'
      : has(r'truehd')
      ? 'TrueHD'
      : has(r'dts')
      ? 'DTS'
      : has(r'ddp|dd\+|e-?ac-?3')
      ? 'DD+'
      : has(r'\bac-?3\b|\bdd[\s.]?[25]\.[01]|dolby digital')
      ? 'DD'
      : has(r'\baac')
      ? 'AAC'
      : has(r'\bopus\b')
      ? 'Opus'
      : '';
  final channels = RegExp(r'(?<![\d.])([257])[ .]([01])(?![\d])').firstMatch(t);
  final audio = [format, if (channels != null) '${channels[1]}.${channels[2]}'].where((p) => p.isNotEmpty).join(' ');

  final hdr = has(r'hdr10\+|hdr10plus') ? 'HDR10+' : (has(r'\bhdr') ? 'HDR' : '');

  final languages = <String>[
    if (has(r'multi')) 'Multi',
    ...{for (final m in _flag.allMatches(all)) m[0]!},
  ].take(4).toList();

  final seeders = int.tryParse(RegExp(r'👤\s*(\d+)').firstMatch(all)?.group(1) ?? '');

  final instant = !has(r'uncached|download') && (all.contains('⚡') || has(r'\[[a-z]{2,3}\+\]') || has(r'\bcached\b'));

  return StreamInfo(
    release: release.length > 120 ? '${release.substring(0, 120)}…' : release,
    addon: addon,
    tracker: tracker,
    kind: kind,
    codec: codec,
    audio: audio,
    hdr: hdr,
    languages: languages,
    seeders: seeders,
    instant: instant,
    risky: kind == 'CAM',
  );
}
