import 'dart:async';
import 'dart:io';

class UpdateError implements Exception {
  const UpdateError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Run a private copy so that even the installed updater can be replaced.
/// The child may only touch installed files after commit AND parent exit.
Future<void> prepareWindowsUpdate({
  required File helper,
  required File archive,
  required String version,
  required int parentPid,
  required void Function(String) status,
  Duration startupTimeout = const Duration(seconds: 10),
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
      if (child != null) {
        await child.exitCode.timeout(
          const Duration(seconds: 1),
          onTimeout: () {
            child?.kill();
            return -1;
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
