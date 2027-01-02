import 'package:flutter/material.dart';

import 'detail.dart';
import 'main.dart';
import 'player.dart';
import 'search.dart';
import 'settings.dart';
import 'store.dart';

/// False while a screen is fading in, or reappearing as the one above it closes. The second half of a
/// double-click lands in that window.
bool settled(ModalRoute<Object?> route) =>
    route.animation?.status != AnimationStatus.forward && route.secondaryAnimation?.status != AnimationStatus.reverse;

/// For on-screen Back buttons.
void leavePage(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route != null && route.isCurrent && settled(route)) Navigator.of(context).pop();
}

Future<void> _open(BuildContext context, String name, Widget page) async {
  final route = ModalRoute.of(context);
  // Ignore a second tap from an outgoing screen, including during its fade.
  if (route != null && (!route.isCurrent || !settled(route) || route.settings.name == name)) return;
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
  // Left over when a film was finished from Home or Search; it would ask to log this one before it ends.
  store.setString('lb:finished', '');
  await _open(context, 'player', PlayerPage(meta: m, video: video));
}
