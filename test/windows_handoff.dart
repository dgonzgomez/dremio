// Called by the Windows integration fixture with a running copy of Dremio.
import 'dart:io';
import 'package:dremio/windows_update.dart';

Future<void> main(List<String> args) async {
  final stages = <String>[];
  await prepareWindowsUpdate(
    helper: File(args[0]),
    archive: File(args[1]),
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
