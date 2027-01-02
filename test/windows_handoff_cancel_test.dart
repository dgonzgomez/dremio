import 'dart:io';

import 'package:dremio/windows_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('leaving Settings before the restart cancels it', () async {
    final dir = await Directory.systemTemp.createTemp('dremio-cancel-test-');
    addTearDown(() => dir.delete(recursive: true));
    final archive = File('${dir.path}/update.zip');
    await archive.writeAsString('zip');
    final script = File('${dir.path}/helper.sh');
    await script.writeAsString(
      '#!/bin/sh\n'
      'touch started extracting checking backing-up ready\n'
      'i=0\n'
      'while [ ! -f commit ] && [ ! -f abort ] && [ \$i -lt 50 ]; do sleep 0.1; i=\$((i+1)); done\n'
      'if [ -f commit ]; then echo commit > "\$2.result"; else echo abort > "\$2.result"; fi\n',
    );
    expect((await Process.run('chmod', ['+x', script.path])).exitCode, 0);
    final shown = <String>[];
    await expectLater(
      prepareWindowsUpdate(
        helper: script,
        archive: archive,
        version: '7.0.4',
        parentPid: pid,
        status: shown.add,
        canRestart: () => false,
      ),
      throwsA(isA<UpdateError>().having((e) => e.message, 'message', contains('left Settings'))),
    );
    expect(shown, isNot(contains('Restarting Dremio…')));
    expect((await File('${archive.path}.result').readAsString()).trim(), 'abort');
  }, skip: Platform.isWindows);
}
