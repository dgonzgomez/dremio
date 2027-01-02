// Handoff between Dremio and the updater program, using a small shell script as the updater.
// The real DremioUpdater.exe is covered on Windows by windows_updater_integration.ps1.
import 'dart:io';

import 'package:dremio/windows_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late File archive;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp("dremio handoff's ü ");
    archive = File('${dir.path}/update file.zip');
    await archive.writeAsString('zip');
  });
  tearDown(() => dir.delete(recursive: true));

  /// Runs in the private job folder with the arguments: parent pid, archive, version.
  Future<File> helper(String body) async {
    final file = File('${dir.path}/helper.sh');
    await file.writeAsString('#!/bin/sh\npwd > "\$2.job"\n$body\n');
    final chmod = await Process.run('chmod', ['+x', file.path]);
    expect(chmod.exitCode, 0);
    return file;
  }

  Future<Directory> jobFolder() async => Directory((await File('${archive.path}.job').readAsString()).trim());

  Matcher failsWith(String message) => throwsA(isA<UpdateError>().having((e) => e.message, 'message', contains(message)));

  test('every stage is shown and the updater is told to go ahead', () async {
    final script = await helper(
      'touch started extracting checking backing-up ready\n'
      'i=0\n'
      'while [ ! -f commit ] && [ \$i -lt 50 ]; do sleep 0.1; i=\$((i+1)); done\n'
      '[ -f commit ] && echo "\$1 \$3" > "\$2.committed"',
    );
    final shown = <String>[];
    await prepareWindowsUpdate(helper: script, archive: archive, version: '7.0.4', parentPid: 4321, status: shown.add);
    expect(shown, [
      'Starting updater…',
      'Connecting to Dremio…',
      'Unpacking the download…',
      'Checking the new version…',
      'Backing up the installed app…',
      'Restarting Dremio…',
    ]);
    final job = await jobFolder();
    expect(await File('${job.path}/abort').exists(), isFalse);
    final committed = File('${archive.path}.committed');
    for (var i = 0; i < 40 && !await committed.exists(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect((await committed.readAsString()).trim(), '4321 7.0.4');
    await job.delete(recursive: true);
  }, skip: Platform.isWindows);

  test('the reason the updater gives is shown and its folder is removed', () async {
    final script = await helper('touch started extracting\nprintf "Missing flutter_windows.dll" > error.txt\nexit 1');
    await expectLater(
      prepareWindowsUpdate(helper: script, archive: archive, version: '7.0.4', parentPid: pid, status: (_) {}),
      failsWith('Missing flutter_windows.dll'),
    );
    expect(await (await jobFolder()).exists(), isFalse);
  }, skip: Platform.isWindows);

  test('a stuck updater is stopped, never told to go ahead, and its folder is removed', () async {
    final script = await helper('touch started extracting\nexec sleep 20');
    await expectLater(
      prepareWindowsUpdate(
        helper: script,
        archive: archive,
        version: '7.0.4',
        parentPid: pid,
        status: (_) {},
        stageTimeout: const Duration(seconds: 1),
      ),
      failsWith('Timed out while unpacking the download'),
    );
    expect(await (await jobFolder()).exists(), isFalse);
  }, skip: Platform.isWindows);
}
