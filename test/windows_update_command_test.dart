import 'dart:convert';
import 'package:dremio/update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('7.0.0 is offered to 6-series installs without a downgrade', () {
    expect(isNewer('7.0.0', '0.6.10'), isTrue);
    expect(isNewer('7.0.0', '6.9.9'), isTrue);
    expect(isNewer('7.0.0', '7.0.0'), isFalse);
    expect(isNewer('0.6.10', '7.0.0'), isFalse);
  });
  test('PowerShell handoff preserves Unicode paths and quotes apostrophes', () {
    const script = "C:\\Users\\Sam O'Neil\\Dremio ü\\update.ps1";
    const request = r'C:\Users\Sam O\$data [1]\request.json';
    final bytes = base64Decode(windowsUpdateCommand(script, request));
    final decoded = String.fromCharCodes([for (var i = 0; i < bytes.length; i += 2) bytes[i] | bytes[i + 1] << 8]);
    expect(decoded, "& 'C:\\Users\\Sam O''Neil\\Dremio ü\\update.ps1' -Request '$request'");
    expect(decoded.contains(r'$data'), isTrue);
  });
}
