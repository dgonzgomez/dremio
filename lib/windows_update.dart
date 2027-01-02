import 'dart:async';
import 'dart:io';

class UpdateError implements Exception {
  const UpdateError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Stream with backpressure. Only expose a complete download to the installer.
/// A stalled or truncated connection gets one fresh request, including redirects.
Future<File> downloadUpdate(
  Uri url,
  File file,
  void Function(double) progress, {
  Duration idleTimeout = const Duration(seconds: 30),
}) async {
  final partial = File('${file.path}.partial');
  for (var attempt = 0; ; attempt++) {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(url).timeout(idleTimeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'Dremio updater');
      final response = await request.close().timeout(idleTimeout);
      if (response.statusCode != 200) {
        if (response.statusCode >= 500) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        throw UpdateError(
          'Download failed (HTTP ${response.statusCode}). Check for updates again.',
        );
      }
      final total = response.contentLength;
      var received = 0;
      // Write chunk by chunk rather than through an IOSink: closing a sink whose source failed
      // reports a file error, which would hide the dropped connection and skip the retry.
      final out = await partial.open(mode: FileMode.write);
      try {
        await for (final chunk in response.timeout(idleTimeout)) {
          await out.writeFrom(chunk);
          received += chunk.length;
          if (total > 0) progress(received / total);
        }
      } finally {
        await out.close();
      }
      if (received == 0 || total > 0 && received != total) {
        throw const HttpException('Incomplete update');
      }
      return await partial.rename(file.path);
    } on FileSystemException {
      throw const UpdateError(
        'Could not save the update. Check free space and folder permissions.',
      );
    } catch (e) {
      if (e is UpdateError) rethrow;
      if (e is! HttpException &&
          e is! SocketException &&
          e is! HandshakeException &&
          e is! TimeoutException) {
        rethrow;
      }
      if (attempt > 0) {
        throw const UpdateError(
          'The download was interrupted twice. Check your connection and try again.',
        );
      }
      progress(0);
    } finally {
      client.close(force: true);
      if (await partial.exists()) await partial.delete();
    }
  }
}

/// Run a private copy so that even the installed updater can be replaced.
/// The child may only touch installed files after commit AND parent exit.
Future<void> prepareWindowsUpdate({
  required File helper,
  required File archive,
  required String version,
  required int parentPid,
  required void Function(String) status,
  bool Function()? canRestart,
  Duration startupTimeout = const Duration(seconds: 30),
  Duration stageTimeout = const Duration(seconds: 90),
}) async {
  if (!await helper.exists()) {
    throw const UpdateError(
      'DremioUpdater.exe is missing. Extract the complete Windows ZIP and reopen Dremio.',
    );
  }
  final job = await Directory.systemTemp.createTemp('dremio-update-');
  File marker(String name) => File('${job.path}/$name');
  final timer = Stopwatch()..start();
  var phase = 'starting the updater';
  Process? child;
  try {
    status('Starting updater…');
    final copy = await helper.copy(marker('DremioUpdater.exe').path);
    final process = await Process.start(copy.path, [
      '$parentPid',
      archive.absolute.path,
      version,
    ], workingDirectory: job.path).timeout(startupTimeout);
    child = process;
    // Antivirus can hold a new program while it is scanned; don't charge that to the updater.
    timer.reset();
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    unawaited(process.stdin.close());
    int? exitCode;
    unawaited(
      process.exitCode.then<void>((code) {
        exitCode = code;
      }),
    );
    const stages = {
      'started': 'connecting to Dremio',
      'extracting': 'unpacking the download',
      'checking': 'checking the new version',
      'backing-up': 'backing up the installed app',
    };
    var pending = 0;
    while (true) {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      final code = exitCode;
      if (code != null) {
        final failure = marker('error.txt');
        if (await failure.exists()) {
          throw UpdateError((await failure.readAsString()).trim());
        }
        throw UpdateError(
          'Updater stopped while $phase (Windows exit code $code). Dremio stayed open.',
        );
      }
      while (pending < stages.length &&
          await marker(stages.keys.elementAt(pending)).exists()) {
        phase = stages.values.elementAt(pending++);
        timer.reset();
        status('${phase[0].toUpperCase()}${phase.substring(1)}…');
      }
      if (await marker('ready').exists()) {
        if (canRestart?.call() == false) {
          throw const UpdateError('The update wasn’t installed because you left Settings. Choose Update to try again.');
        }
        status('Restarting Dremio…');
        await marker('commit').writeAsString('install', flush: true);
        return;
      }
      if (timer.elapsed >= (pending == 0 ? startupTimeout : stageTimeout)) {
        throw UpdateError(
          'Timed out while $phase. Dremio stayed open. Try again or open the downloaded ZIP.',
        );
      }
    }
  } catch (error) {
    try {
      await marker('abort').writeAsString('cancel', flush: true);
      final process = child;
      if (process != null) {
        await process.exitCode.timeout(
          const Duration(seconds: 1),
          onTimeout: () {
            process.kill();
            // Wait for it to go, or its files can't be deleted.
            return process.exitCode.timeout(const Duration(seconds: 3), onTimeout: () => -1);
          },
        );
      }
      await job.delete(recursive: true);
    } on FileSystemException {
      // A running child may still hold the helper. It cannot install without commit.
    }
    if (error is UpdateError) rethrow;
    if (error is ProcessException) {
      throw UpdateError(
        'Windows could not start the updater (error ${error.errorCode}). Dremio stayed open.',
      );
    }
    if (error is TimeoutException) {
      throw const UpdateError(
        'Windows did not start the updater. Dremio stayed open.',
      );
    }
    if (error is FileSystemException) {
      throw UpdateError(
        'Could not prepare update files while $phase. ${error.osError?.message ?? error.message}',
      );
    }
    rethrow;
  }
}
