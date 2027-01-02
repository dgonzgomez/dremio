import 'package:flutter/material.dart';

import 'browse.dart';
import 'catalog.dart';
import 'letterboxd.dart';
import 'main.dart';
import 'net.dart';
import 'orbit.dart';
import 'routes.dart';
import 'remote_navigation.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';
import 'watch_progress.dart';

class DetailPage extends StatefulWidget {
  const DetailPage({super.key, required this.meta, this.resumeVideo});
  final Meta meta;
  final String? resumeVideo;
  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late Meta meta = {
    ...?Store.instance.recalled(str(widget.meta, 'id')),
    ...widget.meta,
  };
  late String? resumeVideo = widget.resumeVideo;
  bool get episodeView => series && (resumeVideo?.isNotEmpty ?? false);
  WatchProgress get progress =>
      Store.instance.progress(meta, video: resumeVideo);
  bool loading = true, failed = false;
  int? season;
  bool get series => str(meta, 'type') == 'series';

  /// Whether the header, with its Back button, has started to scroll away.
  final scrolled = ValueNotifier(false);

  @override
  void dispose() {
    scrolled.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final full = Map<String, dynamic>.from(
        (await getJson(
          '$cinemeta/meta/${Uri.encodeComponent(str(meta, 'type'))}/${Uri.encodeComponent(str(meta, 'id'))}.json',
        ))['meta'],
      );
      if (series) await _summaries(full);
      if (!mounted) return;
      setState(() {
        meta = {...widget.meta, ...full};
        loading = false;
        final seasons = _seasons();
        season = episodeView && seasons.contains(progress.season)
            ? progress.season
            : seasons.isEmpty
            ? null
            : seasons.first;
        Store.instance.remember(meta);
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  /// Cinemeta often lacks episode synopses; TVmaze fills the gaps.
  Future<void> _summaries(Meta show) async {
    final videos = show['videos'];
    if (videos is! List ||
        !videos.any(
          (v) =>
              v is Map &&
              (v['season'] ?? 0) > 0 &&
              '${v['overview'] ?? ''}'.isEmpty,
        )) {
      return;
    }
    try {
      final found = await getJson(
        'https://api.tvmaze.com/lookup/shows?imdb=${Uri.encodeComponent(str(show, 'id'))}',
      );
      final episodes = await getJson(
        'https://api.tvmaze.com/shows/${found['id']}/episodes',
      );
      final text = <String, String>{};
      for (final e in episodes is List ? episodes : const []) {
        final summary = '${e['summary'] ?? ''}'
            .replaceAll(RegExp(r'<[^>]+>'), '')
            .replaceAll('&amp;', '&')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'")
            .trim();
        if (summary.isNotEmpty && summary != 'null') {
          text['${e['season']}:${e['number']}'] = summary;
        }
      }
      for (final v in videos) {
        if (v is Map && '${v['overview'] ?? ''}'.isEmpty) {
          final s = text['${v['season']}:${v['episode']}'];
          if (s != null) v['overview'] = s;
        }
      }
    } catch (_) {}
  }

  bool _aired(Map v) {
    final r = DateTime.tryParse('${v['released'] ?? v['firstAired'] ?? ''}');
    return r == null || !r.isAfter(DateTime.now());
  }

  List<Map> _videos() =>
      (meta['videos'] is List ? meta['videos'] as List : const [])
          .whereType<Map>()
          .where((v) => '${v['id'] ?? ''}'.isNotEmpty && _aired(v))
          .toList();

  List<int> _seasons() {
    final s =
        _videos()
            .map((v) => (v['season'] as num?)?.toInt() ?? 0)
            .where((s) => s > 0)
            .toSet()
            .toList()
          ..sort();
    return s.isEmpty && _videos().isNotEmpty ? [0] : s;
  }

  String? _firstEpisode() {
    Map? best;
    for (final v in _videos()) {
      final s = (v['season'] as num?)?.toInt() ?? 0,
          bs = (best?['season'] as num?)?.toInt() ?? 0;
      if (best == null ||
          (s > 0 && (bs == 0 || s < bs)) ||
          (s == bs &&
              ((v['episode'] as num?) ?? 0) <
                  ((best['episode'] as num?) ?? 0))) {
        best = v;
      }
    }
    return best == null ? null : '${best['id']}';
  }

  Future<void> _playVideo(String video) async {
    final store = Store.instance;
    // A finish left over from playing this film elsewhere must not prompt after a later, partial watch.
    if (store.getString('lb:finished') == video) store.setString('lb:finished', '');
    final played = 'played:${str(meta, "id")}', before = store.getInt(played);
    await play(context, meta, video);
    if (!mounted) return;
    if (store.getString('lb:finished') == video) {
      store.setString('lb:finished', '');
      await promptLog(context, meta);
      if (!mounted) return;
    }
    // Next Episode can move on inside the player, so land on wherever playback ended up.
    final latest = store.getString('video:${str(meta, "id")}', video);
    setState(() {
      // Unchanged means nothing started playing, so stay on the page as it was.
      if (store.getInt(played) != before && (episodeView || (series && latest != video))) resumeVideo = latest;
    });
  }

  @override
  Widget build(BuildContext context) {
    final saved = Store.instance.saved(meta);
    final watching = progress;
    return Screen(
      child: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) {
              if (desktop && n.depth == 0 && n.metrics.axis == Axis.vertical) scrolled.value = n.metrics.pixels > 0;
              return false;
            },
            child: _content(context, saved, watching),
          ),
          // The header's Back scrolls away with the artwork; this one takes its place down by the episodes.
          ValueListenableBuilder<bool>(
            valueListenable: scrolled,
            builder: (context, away, _) => away
                ? Positioned(left: gutter(context), top: 32, child: const ExcludeFocus(child: PageBack(key: ValueKey('detail-back-pinned'))))
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, bool saved, WatchProgress watching) => RemoteDetailList(
        hero: HeroFrame(
          meta: episodeView ? watching.heroFor(meta) : meta,
          details: true,
          overlay: [
            Positioned(
              left: gutter(context),
              top: 32,
              child: ValueListenableBuilder<bool>(
                valueListenable: scrolled,
                builder: (_, away, child) => Opacity(opacity: away ? 0 : 1, child: child),
                child: Pill(
                  key: const ValueKey('detail-back'),
                  focusOnly: true,
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  height: 44,
                  onTap: () => leavePage(context),
                ),
              ),
            ),
          ],
          eyebrow: episodeView ? str(meta, "name") : null,
          infoOverride: episodeView ? watching.episodeCode : null,
          descriptionLines: 3,
          actions: [
            Pill(
              icon: Icons.play_arrow_rounded,
              focusOnly: true,
              label: episodeView || watching.positionMs > 0 ? 'Resume' : 'Play',
              primary: true,
              autofocus: true,
              onTap: () {
                if (episodeView) {
                  _playVideo(watching.videoId);
                } else if (!series) {
                  _playVideo(str(meta, 'id'));
                } else {
                  final first = watching.positionMs > 0 ? watching.videoId : _firstEpisode();
                  if (first != null) _playVideo(first);
                }
              },
            ),
            const SizedBox(width: 14),
            Pill(
              icon: saved ? Icons.check_rounded : Icons.add_rounded,
              focusOnly: true,
              label: saved ? 'In My List' : 'My List',
              onTap: () => setState(() => Store.instance.toggleSaved(meta)),
            ),
            if (!series && Letterboxd.instance.linked) ...[
              const SizedBox(width: 14),
              Pill(
                icon: Icons.star_outline_rounded,
                focusOnly: true,
                label: 'Log on Letterboxd',
                onTap: () => openLetterboxd(
                  context,
                  Letterboxd.film(str(meta, 'id')),
                  title: 'Log ${str(meta, 'name')}',
                ),
              ),
            ],
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!series &&
                meta['cast'] is List &&
                (meta['cast'] as List).isNotEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  gutter(context),
                  0,
                  gutter(context),
                  24,
                ),
                child: Text(
                  'Starring  ${(meta['cast'] as List).take(4).join(' · ')}',
                  style: text(13, color: muted),
                ),
              ),
            if (series) ..._episodes(context),
            if (Catalog.instance.similar(meta) case final more
                when more.isNotEmpty) ...[
              SizedBox(height: series ? 44 : 12),
              Shelf(
                title: 'More Like This',
                items: more,
                more: () => Catalog.instance.similar(meta, null),
                filter: false,
                wheel: true,
                onReturn: () {
                  if (mounted) setState(() {});
                },
                onOpen: (m) async {
                  await openDetail(context, m);
                  if (mounted) setState(() {});
                },
              ),
            ],
            const SizedBox(height: 60),
          ],
        ),
      );

  List<Widget> _episodes(BuildContext context) {
    final pad = EdgeInsets.symmetric(horizontal: gutter(context));
    if (loading) {
      return [
        Padding(
          padding: pad,
          child: Text('Loading…', style: text(14, color: muted)),
        ),
      ];
    }
    if (failed || _seasons().isEmpty) {
      return [
        Padding(
          padding: pad,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Pill(label: 'Retry episodes', primary: true, onTap: _load),
          ),
        ),
      ];
    }
    final episodes =
        _videos()
            .where((v) => ((v['season'] as num?)?.toInt() ?? 0) == season)
            .toList()
          ..sort(
            (a, b) => ((a['episode'] as num?) ?? 0).compareTo(
              (b['episode'] as num?) ?? 0,
            ),
          );
    final width = MediaQuery.sizeOf(context).width;
    final columns = width < 1100
        ? 3
        : width < 1700
        ? 4
        : 5;
    final cardWidth =
        (width - gutter(context) * 2 - (columns - 1) * 18) / columns;
    return [
      SizedBox(
        height: 66,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.fromLTRB(gutter(context), 6, gutter(context), 10),
          children: [
            for (final s in _seasons())
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Pill(
                  label: 'Season $s',
                  primary: s == season,
                  height: 42,
                  onTap: () => setState(() => season = s),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(gutter(context), 14, gutter(context), 0),
        child: episodes.isEmpty
            ? Text(
                'No released episodes in this season.',
                style: text(14, color: muted),
              )
            : Wrap(
                spacing: 18,
                runSpacing: 26,
                children: [
                  for (final v in episodes)
                    _EpisodeCard(
                      show: meta,
                      video: v,
                      width: cardWidth,
                      onPlay: () => _playVideo('${v['id']}'),
                    ),
                ],
              ),
      ),
    ];
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.show,
    required this.video,
    required this.width,
    required this.onPlay,
  });
  final VoidCallback onPlay;
  final Meta show;
  final Map video;
  final double width;

  @override
  Widget build(BuildContext context) {
    var thumb = '${video['thumbnail'] ?? ''}';
    if (!thumb.startsWith('https://')) thumb = str(show, 'background');
    final number = video['episode'] ?? '';
    final name = '${video['name'] ?? video['title'] ?? 'Episode $number'}';
    final about = '${video['overview'] ?? video['description'] ?? ''}';
    final progress = Store.instance.getInt('position:${video['id']}'),
        length = Store.instance.getInt('duration:${video['id']}');
    return SizedBox(
      width: width,
      child: Lift(
        scale: 1.03,
        onTap: onPlay,
        builder: (context, active) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  Artwork(thumb, width: width),
                  if (length > 0 && progress > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(7),
                        ),
                        child: LinearProgressIndicator(
                          value: (progress / length).clamp(0, 1),
                          minHeight: 3,
                          color: green,
                          backgroundColor: const Color(0x55070c09),
                        ),
                      ),
                    ),
                  GlassHighlight(active: active),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '$number.  $name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text(
                14,
                weight: FontWeight.w500,
                color: active ? green : white,
              ),
            ),
            if (about.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                about,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text(12, color: muted, height: 1.4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
