import 'dart:io';
import 'package:dremio/windows_update.dart';
import 'package:dremio/update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('7.0.0 is offered to 6-series installs without a downgrade', () {
    expect(isNewer('7.0.0', '0.6.10'), isTrue);
    expect(isNewer('7.0.0', '6.9.9'), isTrue);
    expect(isNewer('7.0.0', '7.0.0'), isFalse);
    expect(isNewer('0.6.10', '7.0.0'), isFalse);
  });
  test(
    'a missing helper leaves Dremio running with a specific error',
    () async {
      await expectLater(
        prepareWindowsUpdate(
          helper: File('missing-updater.exe'),
          archive: File('unused.zip'),
          version: '7.0.3',
          parentPid: pid,
          status: (_) {},
        ),
        throwsA(
          isA<UpdateError>().having(
            (e) => e.message,
            'message',
            contains('missing'),
          ),
        ),
      );
    },
  );

  test(
    'silent helper exit reports the exit code without waiting for timeout',
    () async {
      final helper = Platform.isWindows
          ? File(Platform.environment['SystemRoot']! + r'\System32\whoami.exe')
          : File('/usr/bin/false');
      await expectLater(
        prepareWindowsUpdate(
          helper: helper,
          archive: File('unused.zip'),
          version: '7.0.3',
          parentPid: pid,
          status: (_) {},
        ),
        throwsA(
          isA<UpdateError>().having(
            (e) => e.message,
            'message',
            contains('exit code'),
          ),
        ),
      );
    },
    timeout: const Timeout(Duration(seconds: 8)),
  );
}
