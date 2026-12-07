import 'dart:async';
import 'dart:io';

import 'package:dremio/update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the release page redirect gives the latest tag', () {
    expect(releaseTag('https://github.com/dgonzgomez/dremio/releases/tag/v0.6.9'), 'v0.6.9');
    expect(releaseTag('https://github.com/dgonzgomez/dremio/releases'), isNull);
    expect(releaseTag(null), isNull);
  });

  test('update failures say briefly why', () {
    expect(connectionProblem(TimeoutException('slow')), 'it took too long');
    expect(connectionProblem(const SocketException('down')), 'no connection');
    expect(connectionProblem(const HttpException('HTTP 403')), 'HTTP 403');
  });
}
