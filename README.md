# Dremio

Dremio for Mac, Windows and Fire TV / Android TV, built with Flutter.

## Requirements (all platforms)

- [Flutter](https://docs.flutter.dev/get-started/install) stable, 3.44 or newer (Dart 3.12+). Check with `flutter --version`.
- Run `flutter pub get` once in this folder before your first build.
- `flutter doctor` lists anything missing for the platform you're building.

Each platform has to be built on its own OS: Windows apps on Windows, Mac apps on a Mac. Android builds work from either.

## Mac

Needs a Mac with Apple Silicon, [Xcode](https://apps.apple.com/app/xcode/id497799835) (open it once to accept the license) and CocoaPods (`brew install cocoapods`).

```sh
tool/build_macos.sh
```

This builds a release app, strips the Intel code from the bundled video player to keep it small, signs it ad hoc and zips it:

- App: `build/macos/Build/Products/Release/Dremio.app`
- Zip to share: `build/Dremio-macos.zip`

The app isn't notarized, so on another Mac the first launch needs a right-click on Dremio.app, then **Open**. If macOS says the app is damaged, run `xattr -dr com.apple.quarantine /path/to/Dremio.app`.

For a quick development run: `flutter run -d macos`.

## Windows

Needs Windows 10 or 11 (x64) and [Visual Studio 2022](https://visualstudio.microsoft.com/vs/community/) with the **Desktop development with C++** workload. (This is Visual Studio itself, not VS Code.)

```powershell
flutter build windows --release
```

The app is the whole folder `build\windows\x64\runner\Release\`. Run `Dremio.exe` from it. To share it, zip the entire folder, because the exe needs the DLLs and `data` folder next to it:

```powershell
Compress-Archive -Path build\windows\x64\runner\Release\* -DestinationPath Dremio-windows-x64.zip
```

Windows SmartScreen will warn on first launch because the app isn't code-signed. Click **More info**, then **Run anyway**.

For a quick development run: `flutter run -d windows`.

### Without a Windows PC

`.github/workflows/release.yml` builds the Windows zip, the Mac zip and the Android APK on GitHub's servers whenever `main` is pushed (or from **Actions → Release → Run workflow**). Download them from the run's **Artifacts** section.

## Releases

Releases publish themselves. When `main` is pushed with a `version` in `pubspec.yaml` that has no release yet, the workflow creates release `v<version>` with all three downloads attached, using that version's section under **What's new** below as the release notes. To ship a release:

1. Bump `version` in `pubspec.yaml` (for example `0.4.0+4` to `0.5.0+5`).
2. Add a `### 0.5.0` section under **What's new**.
3. Push to `main`.

The Android APK is only attached when the repository has an `ANDROID_DEBUG_KEYSTORE` secret (the base64 of `~/.android/debug.keystore` from the computer that built the copy already on the TV). Without the same key, the in-app update can't replace the installed app.

## Android / Fire TV

Needs JDK 17 and the Android SDK. Installing [Android Studio](https://developer.android.com/studio) provides both. Without Android Studio, set `JAVA_HOME` to a JDK 17 and `ANDROID_HOME` to the SDK, and run `flutter config --android-sdk <path>`.

```sh
flutter build apk --release --target-platform android-arm
```

Output: `build/app/outputs/flutter-apk/app-release.apk`.

`android-arm` targets 32-bit ARM, which is what Fire TV Sticks and most TVs run, and keeps the APK smaller. For phones or newer 64-bit devices, drop `--target-platform` to build one APK that runs everywhere.

The app installs as **Dremio** (`dev.dremio.flutter`).

### Installing on a Fire TV

1. On the TV: **Settings → My Fire TV → Developer options**, turn on **ADB debugging** (and **Apps from Unknown Sources**). If Developer options is hidden, open **About** and press Select on the device name seven times.
2. Find the TV's IP address under **Settings → My Fire TV → About → Network**.
3. From the computer, using `adb` (included in the Android SDK's `platform-tools`):

   ```sh
   adb connect <tv-ip>:5555
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```

   Approve the debugging prompt on the TV the first time. **Dremio** then appears in Apps.

### Signing

Release APKs are currently signed with the Android debug key. That's fine for sideloading, but an update has to be signed with the same key, so building on a different computer means uninstalling the old copy first. Before publishing to a store, add a real signing config in `android/app/build.gradle.kts`.

## Low disk space

Builds need several GB of temporary space (Gradle and Xcode caches). If a build fails with "Insufficient space" or "No space left on device", `flutter clean` clears this project's build output.

## What's new

### 7.0.2

- The Add-ons page now accepts links copied from Stremio Web. Paste the full install link in Settings and Dremio pulls out the configured manifest for you.
- A movie or show gets one spot per page, even when it belongs to several genres. If a movie appears in Comedy, Action can use that space for another film. Separate sequels and remakes are eligible again.

### 7.0.1

- Windows has a round Dremio icon with dedicated sizes for the taskbar and desktop.
- Featured picks now need at least 5,000 votes when a count is available. When it isn't, they need a strong showing in Popular, Trending or This Week. A high IMDb score on its own no longer gets a title onto the Home, Movies or Series banner.
- More variety across rows. Each page skips titles you've already seen higher up, including the banner, and looks further down each list to fill the gaps. Lookback also stops repeating films to pad short rows.
- Recognized franchises like Harry Potter get one recommendation per page. Continue Watching still shows every title you're in the middle of, and you can find the rest of a series in Search.

### 7.0.0

- New Settings: an overview of tiles shows the state of your add-ons, playback preferences, player, Letterboxd, updates and storage. Picking a tile opens its options as cards beside a category list; Back returns to the overview. Categories work with a mouse or remote, including before an add-on is connected.
- Add-ons are cards with Make default, Replace link and Remove. One Add button recognizes Torrentio, Comet and Debridio links, including stremio:// install links. Fixed pasting and pressing Enter on Windows; there is also a Paste button. Quoted links and links with configuration in the query are accepted without losing it.
- Search: an on-screen keyboard with letters, numbers, symbols and recent searches, plus live results and All / Movies / Series filters. Moving into the results now hides the keyboard completely so posters get the space; Left or Back brings it back with your search intact.
- Player: a smaller overlay with a slim timeline and one row of controls. Audio & Subtitles share a side panel, and the source picker shows quality, file details, size, languages and availability. Switching sources keeps your place. Dialogue boost is available from the volume control.
- Seeking speeds up with repeated presses or a held remote button, with a preview of where you'll land. Fixed long seeks getting stuck loading and saved-position resumes falling into a slower playback mode.
- Skip Intro uses video chapters or community timestamps. Next Episode offers to continue when the credits start, and Settings lets you turn either feature off. Continue Watching keeps each show's episode and progress.
- Sidebar and rows: returning from the sidebar restores your place, picking a page closes it, and the remote stops at the top, bottom and ends of rows instead of jumping somewhere else. Poster focus and button highlights follow the selected item.
- Letterboxd and Orbit: link a public profile, see your diary and favorites, follow friends' recent watches and ratings, and explore a blend with each friend. Movie pages can open Letterboxd to log a film; TVs show a QR code.
- Lookback covers the 1940s through the 2010s, with each decade's featured films, highest rated, genres and years, reshuffled daily. Movies also has Mexican Cinema: 20 daily picks from a 236-film collection.
- Native Roku edition: Dremio now has a sideloadable Roku build in the same repository, with Search, Lookback, Orbit, profiles and playback. Show details load seasons before optional descriptions, artwork is cached in the background, and Home fetches movies and series together. Recommendation ranking is checked against Flutter with the same inputs, and featured picks wait for usable poster and banner artwork. Visual matching and device testing are still ongoing.
- Windows updates: the updater prepares and checks the download before closing Dremio, then reopens it after installation. If the new app fails to start, it restores the previous files. Improved handling of folder names with spaces, apostrophes and non-English characters. Update checks also fall back to the public release page when GitHub's API limit is reached.

### 0.6.10

- Checking for updates no longer fails with "Couldn't reach GitHub" when GitHub's hourly limit for your internet connection has been used up: the app falls back to the public release page, which has no limit. If both fail, the message says why.

### 0.6.9

- Resuming a movie no longer gets stuck buffering. Jumping to your saved spot was mistaken for playback before the video decoder had started, which switched the player to a much slower video mode for the rest of the session. The check now waits for a few seconds of real playback, and resuming opens the file straight at your spot instead of buffering the start first. A seek in the first few seconds no longer triggers it either.
- New Settings: an overview of tiles that each show their current state (add-ons, quality, updates and more). Picking one opens its options as cards beside a category list; Back returns to the overview.
- Add-ons are cards with Make default, Replace link and Remove. One Add button takes any Torrentio, Comet or Debridio link (including stremio:// install links) and works out which it is.
- New Player settings: turn off the Skip Intro button or autoplaying the next episode.
- Storage & data shows how much space artwork takes, with a button to clear it.

### 0.6.8

- Seeking far ahead no longer leaves the video stuck loading. Brief network and decoder hiccups after a seek were being treated as a broken source, so the player dropped a working stream; it now only switches sources while one is still starting, and a long seek gets the same time to buffer as starting a title.
- Better seek preview: scrubbing pauses the video, and when you rest on a spot the picture jumps there so you see the real frame. Select (or a short wait) resumes from there, Back returns to where you were. The time bubble is now a small label, with the chapter in green.
- A cleaner, smaller player in the style of the big streaming apps: just the title at the top, and a slim timeline over one row of quiet buttons (play, Audio & Subtitles, Sources, Next Episode, volume) that only light up when focused. Everything in the player is roughly a third smaller.
- Audio & Subtitles are now one side panel with both lists side by side instead of two pop-ups. Left/Right switches list, and picking a track keeps the panel open.

### 0.6.7

- New source picker: a panel over the paused video lists up to 20 sources, best match first, each showing its quality, what the file is (e.g. WEB-DL · H.264 · Atmos 5.1), whether it starts instantly, its size, seeders, languages and where it came from. Quality chips filter the list, and switching keeps your place. "Choose source" is also on the loading screen while a source starts, and on the error screen when one fails. Automatic fallback still gives up after 8 tries.
- Dialogue boost, off by default: the volume button in the player now opens a card with Dialogue boost and Mute. Boost makes voices clearer against loud music and effects, using a louder center channel, Dolby's own night mode and a gentle bass dip. Nothing in it pumps or distorts, and loud scenes can no longer clip. A green dot on the volume button shows when it's on.

### 0.6.6

- New Search, built for the remote: an on-screen keyboard (letters, or `123` for numbers and symbols) with Space, Delete and Clear. A Bluetooth keyboard or phone remote app can type straight in.
- Results appear as you type, with All / Movies / Series filters, a large top result you can play right away, and separate Series and Movies rows. Moving into the results folds the keyboard away so they get more room; Left or Back brings it back.
- Suggestions under the keyboard from your recent searches and matching titles. Before you type, Search shows what's trending this week and what you opened lately.

### 0.6.5

- Fire TV feels snappier: the focused poster no longer bobs (it kept the TV redrawing nonstop), big catalog and series lists load in the background instead of freezing scrolling, posters behind the player stay idle during playback, and page fades are quicker.
- Sidebar: Right takes you back to where you were before opening it. Picking a page closes the sidebar right away, even while the page loads, and moving around the sidebar no longer gets interrupted by focus jumping to the page. Leaving the Lookback decades closes it too.
- Pressing Up at the top of a page stays put instead of jumping into the sidebar.

### 0.6.4

- Fire TV: smoother playback. Video goes straight from the TV's hardware decoder to the screen, seeks land faster, and the player no longer redraws itself on every frame. If a file can't play that way, Dremio switches back to the old method on its own.
- Seeking speeds up the longer you go: quick presses or holding Left/Right (or the remote's rewind and fast-forward buttons) ramp from 10 seconds to minutes at a time. A marker on the timeline shows where you'll land, how far you're jumping, and whether it's the intro or credits; the jump happens when you stop pressing or press Select.
- Skip Intro: a button appears during intros and recaps, using the video's own chapters or community timestamps from TheIntroDB.
- Next Episode: when the credits start, a card for the next episode appears and plays it after 10 seconds, or choose Watch credits. Finishing an episode moves on to the next one.
- The player shows which episode you're watching, and a stream that stops moving mid-play is swapped for the next source automatically.

### 0.6.3

- Fire TV: the sidebar closes when you open a page, Search, or a Lookback decade. Coming back lands on that page. Right from the rail returns to the first poster of the row you left, scrolled out from under the bar. Down on Settings and Up on the profile stay in the rail.
- Rows: less space between them. Right moves along the row and scrolls with you; on the last poster it stays put instead of jumping to the row below.
- Search: Down stays in search and Enter focuses the first result. Movies and series are mixed together.

### 0.6.2

- Letterboxd: link your account in Settings by username (your diary must be public). Your avatar and name sit under the logo in the sidebar and open your History: what you've played in Dremio, your Letterboxd diary and your favorites.
- Orbit, a new tab under Home: what your friends have been watching, with their ratings on the posters, and a blend with each friend (a match score, films they loved that you haven't seen, and films you both loved), based on each person's last 50 diary entries. Import who you follow on Letterboxd or add friends by username.
- Log on Letterboxd: movie pages have a button for it, and finishing a movie offers to log and rate it. On Mac and Windows it opens in your browser; on Fire TV it shows a QR code to scan with your phone.

### 0.6.1

- Fire TV: the left sidebar replaces the top bar. Press Left from the start of a row to open it; Lookback works with the remote too.
- Player: a "Buffering…" spinner shows while a big file is still loading.
- Data Saver (Settings, under HDR): prefers files under 7 GB so playback starts faster, using bigger ones only when nothing smaller plays.
- Android updates: the download is checked for completeness and the right signing key before installing, with a clear message if something's wrong.
- Windows updates: Dremio only closes once the updater has actually started, so a blocked updater no longer leaves it closed. Unpacking is faster too.

### 0.6.0

- Mac and Windows: a new left sidebar with the logo at the top, the tabs in the middle and Settings at the bottom. It slides out on hover, and hovering an item shines a UFO-style spotlight on it.
- Lookback: pick a decade from the 1940s to the 2010s to get a home page of that decade's popular movies, with banners, the best of the decade, highest rated, top genres and a row for each year. Rows avoid repeating each other, the order reshuffles daily, and decades preload in the background so they open instantly.

### 0.5.6

- Windows: Alt+Enter is handled by the window itself, so it always toggles full screen, never presses the selected button, and doesn't play the error sound.
- Windows updates: Dremio checks it can write to its folder before closing, retries files Windows still has locked, always reopens afterwards, and explains in Settings if an update didn't finish.

### 0.5.5

- Mac and Windows: the window scales to the display, reading the usable screen area with display scaling (e.g. 125%) applied. Screens too small for 1440x900 open maximized; larger ones get about 75% of the screen.
- Windows: Alt+Enter no longer plays the error sound.

### 0.5.4

- Recommendations stay fresh when the app is left open: catalogs are rechecked when Dremio comes back to the foreground and hourly while idle, and Home picks up the daily reshuffle.

### 0.5.3

- Mac and Windows: the window opens sized to fit the screen, including with display scaling, so the title bar and its buttons stay reachable.

### 0.5.2

- Alt+Enter toggles full screen anywhere on Mac and Windows, without also pressing the selected button.
- Fire TV player: Back hides the controls when they're showing and only leaves the video when they're hidden.
- Player controls hide after 10 seconds without input, even when paused.
- Fire TV player: Down on the bottom row of controls stays there, and the volume slider is hidden (the remote has its own volume buttons).

### 0.5.1

- Settings: navigating back up from the bottom of the page reaches the top again.
- Player: only the progress bar's dot highlights when it's selected.

### 0.5.0

- Multiple sources: connect Debridio, Torrentio and Comet in Settings and choose which one is the default. Other connected sources are tried when the default has nothing playable.
- HDR setting under Resolution: turn it off to skip HDR and Dolby Vision streams.

### 0.4.0

- Resolved Fire TV bug fixes: remote navigation back to the top of the screen and through the player controls, plus faster artwork loading with less memory use.
- Implemented an episode view: Continue Watching shows each show's current episode and progress, and opens straight to that episode.

### 0.3.0

- Update button in Settings that checks GitHub releases and installs the new version.
- Volume slider, scroll-wheel volume, online subtitles when a source has none.


## Roku TV / Roku player

The native Roku edition lives in [`roku/`](roku/README.md). Build and sideload `Dremio-roku.zip` through Roku Developer Mode; Android APKs do not run on Roku. This version is under active device and interface testing, so it is not yet declared at full verified parity with the Flutter app. See the Roku README for installation, controls, and playback differences.
