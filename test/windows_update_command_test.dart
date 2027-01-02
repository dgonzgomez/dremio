import 'dart:io';
import 'package:dremio/windows_update.dart';
import 'package:dremio/update.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves [body], cutting the connection partway through the first [drops] requests.
Future<(HttpServer, List<String>)> _serve(List<int> body, {int drops = 0, int status = 200}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final requests = <String>[];
  server.listen((request) async {
    requests.add(request.uri.path);
    final response = request.response;
    if (requests.length <= drops) {
      final socket = await response.detachSocket(writeHeaders: false);
      socket.write('HTTP/1.1 200 OK\r\nContent-Length: ${body.length}\r\n\r\nPK');
      await socket.flush();
      socket.destroy();
      return;
    }
    response.statusCode = status;
    response.contentLength = body.length;
    response.add(body);
    await response.close();
  });
  return (server, requests);
}

void main() {
  group('download', () {
    late Directory dir;
    late File target;
    final body = List<int>.generate(200000, (i) => i % 251);
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('dremio-download-test-');
      target = File('${dir.path}/update.zip');
    });
    tearDown(() => dir.delete(recursive: true));
    Uri at(HttpServer server) => Uri.parse('http://127.0.0.1:${server.port}/update.zip');
    Matcher failsWith(String message) =>
        throwsA(isA<UpdateError>().having((e) => e.message, 'message', contains(message)));

    test('a dropped connection is retried and replaces an old download', () async {
      await target.writeAsString('old');
      final (server, requests) = await _serve(body, drops: 1);
      addTearDown(() => server.close(force: true));
      final progress = <double>[];
      await downloadUpdate(at(server), target, progress.add);
      expect(requests, hasLength(2));
      expect(await target.readAsBytes(), body);
      expect(progress.last, 1);
      expect(await File('${target.path}.partial').exists(), isFalse);
    });

    test('two dropped connections say so and leave no partial ZIP', () async {
      final (server, requests) = await _serve(body, drops: 2);
      addTearDown(() => server.close(force: true));
      await expectLater(downloadUpdate(at(server), target, (_) {}), failsWith('interrupted twice'));
      expect(requests, hasLength(2));
      expect(await dir.list().toList(), isEmpty);
    });

    test('a missing file is reported without retrying', () async {
      final (server, requests) = await _serve(const [1], status: 404);
      addTearDown(() => server.close(force: true));
      await expectLater(downloadUpdate(at(server), target, (_) {}), failsWith('HTTP 404'));
      expect(requests, hasLength(1));
    });
  });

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
