// Called by the Windows integration fixture with a running copy of Dremio.
import 'dart:io';
import 'package:dremio/windows_update.dart';

Future<void> main(List<String> args) async {
  final stages = <String>[];
  final source = File(args[1]);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  var requests = 0;
  server.listen((req) async {
    final response = req.response;
    final length = await source.length();
    if (++requests == 1) {
      // Simulate a CDN connection dropping in the middle of the ZIP.
      final socket = await response.detachSocket(writeHeaders: false);
      socket.write('HTTP/1.1 200 OK\r\nContent-Length: $length\r\n\r\nPK');
      await socket.flush();
      socket.destroy();
      return;
    }
    response.contentLength = length;
    await response.addStream(source.openRead());
    await response.close();
  });
  final target = File('${File(args[0]).parent.parent.path}/download.zip');
  try {
    await downloadUpdate(
      Uri.parse('http://127.0.0.1:${server.port}/update'),
      target,
      (_) {},
    );
    if (requests != 2 || await target.length() != await source.length()) {
      throw StateError('Interrupted download was not recovered');
    }
    stdout.writeln('Interrupted ZIP retried and downloaded.');
  } finally {
    await server.close(force: true);
  }
  await prepareWindowsUpdate(
    helper: File(args[0]),
    archive: target,
    version: args[2],
    parentPid: int.parse(args[3]),
    status: stages.add,
  );
  if (stages.length != 6 || stages.last != 'Restarting Dremio…') {
    throw StateError(stages.toString());
  }
  stdout.writeln(stages.join(' '));
  exit(0);
}
