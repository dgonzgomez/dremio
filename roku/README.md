# Dremio for Roku

Native BrightScript/SceneGraph edition, in the same repository as the Flutter app. Runs directly on Roku TVs and players; no root, companion server, Android runtime, or external streaming stick is needed. The Flutter interface is the design reference; visual matching is still being verified screen by screen on a real TV.

## Build

Requires Node.js 20+ and Python 3.10+.

```sh
cd roku
npm ci
npm test
npm run build
```

Outputs `dist/Dremio-roku.zip` and its SHA-256 checksum. The version, bundled movie/series seeds, artwork, and Lookback comedy names come from the existing project. Generated copies in `src` are committed so the package remains inspectable.

## Install on your TV

Enable [Roku Developer Mode](https://developer.roku.com/dev/docs/developer-setup). From the TV's Home screen: Home three times, Up twice, Right, Left, Right, Left, Right. Follow Roku's prompts and choose a developer password.

```sh
python3 tool/install.py YOUR_ROKU_IP
```

The installer asks for the password without displaying it or putting it in command history. It uses Digest authentication and does not persist the password. The ZIP can also be uploaded through `http://YOUR_ROKU_IP` using the `rokudev` account.

Roku supports one sideloaded developer app; this replaces any existing one. Use the same developer key when packaging future published builds to preserve the app registry.

For active development, add `--watch`: the password stays in that foreground process's memory, and only ZIPs with a matching completed-build checksum are redeployed. Ctrl+C ends the watcher.

## Remote

- Left at the first item opens the sidebar. Options also opens it outside playback.
- Up/Down in the sidebar stop at Profile and Settings. Right returns to the page.
- Left/Right stop at each row's ends; only Up/Down move between rows.
- Up from the first shelf reaches featured actions; Down returns to shelves.
- Search opens a dedicated page with an on-screen remote keyboard; typing fills the bold heading and results appear alongside it.
- Settings opens with a plus button. The keyboard appears only after choosing an input action.
- During playback, OK/Up/Down show controls; Back hides controls, then exits when hidden.
- Rewind/Fast Forward seek 30 seconds; Replay seeks back 10 seconds. Left/Right while controls are hidden seek 10 seconds.
- Audio, subtitles, alternate sources, and the next aired episode are in the player controls.

## Data and playback

Preferences, add-on links, My List, per-episode progress, and Letterboxd account/friends use Roku's encrypted per-developer registry. Public catalog responses use temporary device caches. Add-on credentials, resolved streams, and request headers are never logged or saved to the public catalog cache. A failed registry write is reported instead of evicting library entries.

Show details display seasons and episodes as soon as Cinemeta metadata arrives. Optional TVmaze descriptions arrive separately and update text in place without rebuilding posters or changing focus. Only the selected season creates episode tiles and requests their thumbnails. Pausing on a show for 700 ms can preload its public metadata; at most one preload runs at once, and twelve titles are retained in memory. Home shows both bundled movie and series shelves immediately, fetches both live popular catalogs together, and fills paired movie/series shelves afterward. Weekly/fresh catalog metadata uses the existing four-request public fetch queue instead of fetching twenty titles sequentially.

Playback uses Roku's Video node and its hardware codec support. It preserves provider headers, preferences, source fallback, online English/Spanish subtitle options, and exact episode resume IDs. This is not media_kit/libmpv: a file that plays on desktop can still have an unsupported video/audio/subtitle format on this TV. No silent transcoding service is involved.

Roku cannot install its own downloaded developer ZIP. The Updates screen checks the same GitHub releases and provides the sideload workflow. A future Roku Store release would use Roku's normal update system. Desktop window/fullscreen controls and the Fire TV APK installer do not apply to Roku.

Letterboxd uses public feeds and following pages, as on the existing app. Logging and rating happen on Letterboxd using a locally generated QR code, not an unofficial write API. QR tests decode the native BrightScript output without a network service.

## Verification

`npm test` runs the native BrightScript logic in a local interpreter, including stream policies, credential-header sanitization, library/episode identity, Letterboxd parsing/blends, row boundaries, and QR decoding. The compiler separately checks all SceneGraph components and scripts. A comparison against Flutter using the same 80 public year catalogs (4,767 movies) matched all eight eras: 40 hero selections and the full title order in 154 shelves. Fresh server responses can still differ from an older desktop cache. These do not replace real-device playback and visual testing.

On-device checks on a TCL 55S451 running Roku OS 15.3 verified add-on setup, HTTPS MKV playback, pause/seek, saved-position resume, search submission/results, the Lookback decade picker, episode/season browsing, sidebar bounds, and horizontal row boundaries. Settings stays keyboard-free until an input action is selected. A public Letterboxd account has been checked with Orbit ratings, profile diary ratings, and circular avatars. AAC and AC3 audio were heard on this TV. Twelve rapid Right presses moved twelve positions without wrapping. Lookback uses the Flutter shelf order and Dart-compatible daily shuffle. Final visual matching still needs screen-by-screen review; native codec support varies by model.

`python3 tool/install.py YOUR_ROKU_IP --logs` reads the Roku debug console with URLs and debugger string values redacted. `python3 tool/ui_state.py YOUR_ROKU_IP` reports only selected non-sensitive UI/focus fields. Network access under **Control by mobile apps** must be Enabled/Permissive for UI inspection.

Artwork preloading is capped at two transfers and twelve speculative URLs, with an 80-file/16 MiB `cachefs:` budget. File I/O stays in a Task; visible images retain the native asynchronous loader. Provider size variants are requested only for known public image services. Failed images are retried through the cache worker; confirmed HTTP 404/410 responses exclude their artwork from recommendations and hero picks. Credentials and arbitrary image-provider URLs are never added to this cache. Roku may reclaim cached files; images fall back to their remote source.

Mexican Cinema draws 20 titles per local calendar day from a 236-film country-checked collection. Roku and Flutter use the same deterministic shuffle. Source collection: [Letterboxd Top 250 Mexican Films](https://letterboxd.com/official/list/top-250-mexican-films/), supplemented by the initial selection; each included title was checked against Cinemeta production-country metadata. The collection is a bundled snapshot, not a live country-discovery endpoint.
