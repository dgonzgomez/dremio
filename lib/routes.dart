import 'package:flutter/material.dart';

import 'detail.dart';
import 'main.dart';
import 'player.dart';
import 'search.dart';
import 'settings.dart';
import 'store.dart';

Future<void> _open(BuildContext context, String name, Widget page) async {
  final route = ModalRoute.of(context);
  // Ignore a second tap from an outgoing screen, including during its fade.
  if (route != null && (!route.isCurrent || route.settings.name == name)) return;
  await navigatorKey.currentState!.push<void>(fade<void>(page, name: name));
}

Future<void> openDetail(BuildContext context, Meta m, {String? resumeVideo}) =>
    _open(context, 'detail/${str(m, 'id')}', DetailPage(meta: m, resumeVideo: resumeVideo));

Future<void> openSearch(BuildContext context) => _open(context, 'Search', const SearchPage());

Future<void> openSettings(BuildContext context) => _open(context, 'Settings', const SettingsPage());

Future<void> play(BuildContext context, Meta m, String video) async {
  if (video.isEmpty) return openDetail(context, m);
  final store = Store.instance;
  if (!store.hasSource) return openSettings(context);
  store.remember(m);
  store.learn(m);
  await _open(context, 'player', PlayerPage(meta: m, video: video));
}
