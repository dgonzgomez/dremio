import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'net.dart';

const _repo = 'dgonzgomez/dremio';
const _channel = MethodChannel('dremio/update');

/// An update failure with a message worth showing as is.
class UpdateError implements Exception {
  const UpdateError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Release {
  const Release(this.version, this.download);
  final String version;
  final Uri? download;
}

String get _assetName => Platform.isAndroid
    ? 'Dremio-android-arm.apk'
    : Platform.isWindows
    ? 'Dremio-windows-x64.zip'
    : 'Dremio-macos.zip';

Future<String> currentVersion() async => (await PackageInfo.fromPlatform()).version;

/// The newest published GitHub release, with the download for this platform if it has one.
Future<Release> latestRelease() async {
  try {
    return await _latestFromApi();
  } catch (_) {
    // The API allows 60 unauthenticated requests an hour per internet connection, which a shared or
    // carrier-grade address can use up. The release page has no such limit and tells the same story.
    return latestFromPage();
  }
}

/// The latest release from github.com itself: /releases/latest redirects to its tag, and the asset's
/// download link redirects only if that file was published.
Future<Release> latestFromPage({HttpClient? client}) async {
  final http = client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 10));
  try {
    Future<HttpClientResponse> head(Uri uri) async {
      final request = await http.headUrl(uri);
      request.followRedirects = false;
      request.headers.set('User-Agent', userAgent);
      final response = await request.close().timeout(const Duration(seconds: 15));
      await response.drain<void>();
      return response;
    }

    final latest = await head(Uri.parse('https://github.com/$_repo/releases/latest'));
    final tag = releaseTag(latest.headers.value('location'));
    if (tag == null) throw HttpException('No release (HTTP ${latest.statusCode})');
    final asset = Uri.parse('https://github.com/$_repo/releases/download/$tag/$_assetName');
    final file = await head(asset);
    return Release(tag.substring(1), file.isRedirect || file.statusCode == 200 ? asset : null);
  } finally {
    if (client == null) http.close(force: true);
  }
}

/// "v0.6.9" from a /releases/tag/v0.6.9 redirect.
String? releaseTag(String? location) => RegExp(r'/releases/tag/(v\d[\w.+-]*)$').firstMatch(location ?? '')?.group(1);

/// A few words on why reaching GitHub failed, for the update status line.
String connectionProblem(Object error) => switch (error) {
  TimeoutException() => 'it took too long',
  HandshakeException() => 'secure connection failed',
  SocketException() => 'no connection',
  HttpException(:final message) => message,
  _ => error.runtimeType.toString(),
};

Future<Release> _latestFromApi() async {
  final release = await getJson('https://api.github.com/repos/$_repo/releases/latest');
  if (release is! Map) throw const FormatException('Unexpected release');
  final version = '${release['tag_name'] ?? ''}'.replaceFirst(RegExp('^v'), '');
  Uri? download;
  for (final asset in release['assets'] is List ? release['assets'] as List : const []) {
    if (asset is! Map || asset['name'] != _assetName) continue;
    final uri = Uri.tryParse('${asset['browser_download_url'] ?? ''}');
    if (uri != null && uri.scheme == 'https' && uri.host == 'github.com' && uri.path.startsWith('/$_repo/releases/download/')) download = uri;
  }
  return Release(version, download);
}

/// Whether dotted version [a] is newer than [b].
bool isNewer(String a, String b) {
  List<int> parts(String v) => v.split(RegExp(r'[.+-]')).take(3).map((p) => int.tryParse(p) ?? 0).toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final l = i < x.length ? x[i] : 0, r = i < y.length ? y[i] : 0;
    if (l != r) return l > r;
  }
  return false;
}

Future<File> download(Uri url, void Function(double progress) onProgress) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
  await dir.create(recursive: true);
  final file = File('${dir.path}/${Platform.isAndroid ? 'dremio.apk' : _assetName}');
  if (await file.exists()) await file.delete();
  final client = HttpClient();
  try {
    final request = await client.getUrl(url);
    request.headers.set('User-Agent', userAgent);
    final response = await request.close();
    if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
    final total = response.contentLength;
    var received = 0;
    final sink = file.openWrite();
    await for (final chunk in response) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) onProgress(received / total);
    }
    await sink.close();
    if (total > 0 && received != total) {
      await file.delete();
      throw const UpdateError('The download was cut short. Try again.');
    }
    return file;
  } finally {
    client.close();
  }
}

/// Windows PowerShell expects UTF-16LE for EncodedCommand.
String windowsUpdateCommand(String script, String request) {
  String quote(String value) => "'${value.replaceAll("'", "''")}'";
  final command = '& ${quote(script)} -Request ${quote(request)}';
  return base64Encode([for (final unit in command.codeUnits) ...[unit & 255, unit >> 8]]);
}

/// Hands the download to the platform. Returns a message to show, or null when the app is about to restart.
Future<String?> install(File file, String version) async {
  if (Platform.isAndroid) {
    final bool started;
    try {
      started = await _channel.invokeMethod<bool>('install') ?? false;
    } on PlatformException catch (e) {
      if (await file.exists()) await file.delete();
      throw UpdateError(e.message ?? 'The update didn’t finish. Try again.');
    }
    return started ? 'Confirm the install on screen.' : 'Allow Dremio to install apps, then try again.';
  }
  if (Platform.isWindows) {
    final folder = File(Platform.resolvedExecutable).parent;
    try {
      final probe = File('${folder.path}/.dremio-update-check');
      await probe.writeAsString('');
      await probe.delete();
    } on FileSystemException {
      return 'Dremio can’t update itself in ${folder.path}. Move the Dremio folder somewhere like Documents, or download the new zip from GitHub.';
    }
    final job = await Directory.systemTemp.createTemp('dremio-update-');
    final script = File('${job.path}/update.ps1');
    // Windows PowerShell 5.1 needs a BOM to read non-ASCII text reliably.
    await script.writeAsString('\ufeff$_windowsScript', flush: true);
    final ready = File('${job.path}/ready');
    final commit = File('${job.path}/commit');
    final abort = File('${job.path}/abort');
    final failure = File('${job.path}/error.txt');
    final request = File('${job.path}/request.json');
    await request.writeAsString(jsonEncode({
      'ParentPid': pid,
      'Zip': file.absolute.path,
      'Target': folder.path,
      'Exe': Platform.resolvedExecutable,
      'Log': _windowsLog.path,
      'Version': version,
      'Ready': ready.path,
      'Commit': commit.path,
      'Abort': abort.path,
      'Error': failure.path,
    }), flush: true);
    // EncodedCommand avoids Windows command-line quoting problems with spaces,
    // apostrophes and non-ASCII names in a user's temporary/install folders.
    final encoded = windowsUpdateCommand(script.path, request.path);
    await Process.start('powershell.exe', [
      '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass',
      '-WindowStyle', 'Hidden', '-EncodedCommand', encoded,
    ], mode: ProcessStartMode.detached);
    // The helper unpacks, validates and backs up the bundle while Dremio stays open.
    final deadline = DateTime.now().add(const Duration(seconds: 90));
    while (DateTime.now().isBefore(deadline)) {
      if (await failure.exists()) {
        throw UpdateError((await failure.readAsString()).trim());
      }
      if (await ready.exists()) {
        await commit.writeAsString('install', flush: true);
        exit(0);
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await abort.writeAsString('cancel', flush: true);
    return 'The update couldn’t get ready. Dremio has stayed open. Try again, or download Dremio-windows-x64.zip from GitHub.';
  }

  // The Mac app is sandboxed and can't replace itself, so unpack the new one into Downloads and show it.
  final downloads = await getDownloadsDirectory();
  if (downloads == null) throw const FileSystemException('No Downloads folder');
  final target = Directory('${downloads.path}/Dremio $version');
  if (await target.exists()) await target.delete(recursive: true);
  await target.create(recursive: true);
  final unzip = await Process.run('/usr/bin/ditto', ['-x', '-k', file.path, target.path]);
  if (unzip.exitCode != 0) throw const FileSystemException('Couldn’t unpack the update');
  await file.delete();
  await Process.run('/usr/bin/open', ['-R', '${target.path}/Dremio.app']);
  return 'Dremio $version is in Downloads. Quit Dremio and drag the new app into Applications to replace it.';
}

/// Written by the Windows update script when it fails; read and cleared by [lastUpdateFailure].
File get _windowsLog => File('${Directory.systemTemp.path}/dremio-update.log');

/// Why the last Windows update didn't finish, if it didn't.
Future<String?> lastUpdateFailure() async {
  if (!Platform.isWindows) return null;
  try {
    final log = _windowsLog;
    if (!await log.exists()) return null;
    final reason = (await log.readAsString()).replaceFirst('\ufeff', '').trim();
    await log.delete();
    return reason.isEmpty ? 'unknown error' : reason;
  } catch (_) {
    return null;
  }
}

// Validates before shutdown and restores the previous bundle if copying or launch fails.
const _windowsScript = r'''
param([Parameter(Mandatory=$true)][string]$Request)
$ErrorActionPreference = 'Stop'
$job = $null
$committed = $false
$parentExited = $false
$changed = $false
$restarted = $false
$staging = Join-Path $PSScriptRoot 'staging'
$backup = Join-Path $PSScriptRoot 'backup'
$files = @()
$oldFiles = @()
$phase = 'preparing the update'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Write-Failure([string]$message) {
  if ($null -ne $job) {
    [IO.File]::WriteAllText($job.Error, $message, $utf8)
    [IO.File]::WriteAllText($job.Log, $message, $utf8)
  }
}
function Copy-File([string]$from, [string]$to) {
  [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to)) | Out-Null
  [IO.File]::Copy($from, $to, $true)
}
function Start-Dremio([string]$path) {
  $start = New-Object Diagnostics.ProcessStartInfo
  $start.FileName = $path
  $start.WorkingDirectory = [IO.Path]::GetDirectoryName($path)
  $start.UseShellExecute = $false
  $process = [Diagnostics.Process]::Start($start)
  $deadline = [DateTime]::UtcNow.AddSeconds(45)
  while ([DateTime]::UtcNow -lt $deadline) {
    $process.Refresh()
    if ($process.HasExited) { throw "Dremio exited during startup (code $($process.ExitCode))." }
    if ($process.MainWindowHandle -ne [IntPtr]::Zero) { return $process }
    Start-Sleep -Milliseconds 200
  }
  # Do not leave a hidden failed launch locking the files needed for recovery.
  $process.Kill()
  $process.WaitForExit(5000) | Out-Null
  throw 'Dremio did not open a window after the update.'
}
try {
  $job = Get-Content -LiteralPath $Request -Raw -Encoding UTF8 | ConvertFrom-Json
  foreach ($property in @('Zip', 'Target', 'Exe', 'Log', 'Ready', 'Commit', 'Abort', 'Error', 'Version')) {
    if ([string]::IsNullOrWhiteSpace([string]$job.$property)) { throw "Missing update request field: $property" }
  }
  $parent = Get-Process -Id ([int]$job.ParentPid) -ErrorAction Stop
  # Keep the process handle open before it exits; PID lookup afterward races shutdown.
  $null = $parent.Handle
  if (-not [IO.Directory]::Exists($job.Target)) { throw 'The installed Dremio folder is missing.' }
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  [IO.Directory]::CreateDirectory($staging) | Out-Null
  $archive = [IO.Compression.ZipFile]::OpenRead($job.Zip)
  try {
    $prefix = [IO.Path]::GetFullPath($staging) + [IO.Path]::DirectorySeparatorChar
    foreach ($entry in $archive.Entries) {
      $name = $entry.FullName.Replace('\', '/')
      $destination = [IO.Path]::GetFullPath([IO.Path]::Combine($staging, $name))
      if (-not $destination.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'The update ZIP contains an invalid file path.'
      }
    }
  } finally { $archive.Dispose() }
  [IO.Compression.ZipFile]::ExtractToDirectory($job.Zip, $staging)
  $source = $staging
  if (-not [IO.File]::Exists((Join-Path $source 'Dremio.exe'))) {
    $folders = @(Get-ChildItem -LiteralPath $staging -Directory)
    if ($folders.Count -eq 1 -and [IO.File]::Exists((Join-Path $folders[0].FullName 'Dremio.exe'))) {
      $source = $folders[0].FullName
    }
  }
  foreach ($required in @('Dremio.exe', 'flutter_windows.dll', 'data/icudtl.dat', 'data/app.so', 'data/flutter_assets')) {
    if (-not (Test-Path -LiteralPath (Join-Path $source $required))) { throw "The update ZIP is missing $required." }
  }
  $newExe = Join-Path $source 'Dremio.exe'
  $productVersion = [Diagnostics.FileVersionInfo]::GetVersionInfo($newExe).ProductVersion
  if ($productVersion -notmatch '^(\d+\.\d+\.\d+)' -or $Matches[1] -ne $job.Version) {
    throw 'The downloaded app version does not match the release.'
  }
  $files = @(Get-ChildItem -LiteralPath $source -Recurse -File -Force | ForEach-Object {
    $_.FullName.Substring($source.Length).TrimStart([char[]]'\/')
  })
  # Back up just the files this release replaces, not unrelated files in the install folder.
  foreach ($relative in $files) {
    $current = Join-Path $job.Target $relative
    if ([IO.File]::Exists($current)) {
      Copy-File $current (Join-Path $backup $relative)
      $oldFiles += $relative
    }
  }
  if (Test-Path -LiteralPath $job.Abort) { return }
  [IO.File]::WriteAllText($job.Ready, 'ready', $utf8)
  $deadline = [DateTime]::UtcNow.AddSeconds(120)
  while (-not (Test-Path -LiteralPath $job.Commit)) {
    if ((Test-Path -LiteralPath $job.Abort) -or [DateTime]::UtcNow -ge $deadline) { return }
    $parent.Refresh()
    if ($parent.HasExited) { return }
    Start-Sleep -Milliseconds 100
  }
  $committed = $true
  $phase = 'waiting for Dremio to close'
  if (-not $parent.WaitForExit(30000)) { throw 'Dremio did not close. No files were replaced.' }
  $parentExited = $true
  $phase = 'waiting for Windows to release the app files'
  $unlocked = $false
  for ($attempt = 0; $attempt -lt 30 -and -not $unlocked; $attempt++) {
    try {
      foreach ($relative in $oldFiles) {
        $handle = [IO.File]::Open((Join-Path $job.Target $relative), [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
        $handle.Dispose()
      }
      $unlocked = $true
    } catch { Start-Sleep -Milliseconds 500 }
  }
  if (-not $unlocked) { throw 'Windows is still using some app files. The previous version was kept.' }
  $phase = 'replacing the app files'
  $changed = $true
  foreach ($relative in $files) { Copy-File (Join-Path $source $relative) (Join-Path $job.Target $relative) }
  $phase = 'reopening Dremio'
  Start-Dremio (Join-Path $job.Target 'Dremio.exe') | Out-Null
  $restarted = $true
  Remove-Item -LiteralPath $job.Zip -Force -ErrorAction SilentlyContinue
} catch {
  $reason = "Update failed while ${phase}: $($_.Exception.Message)"
  if ($changed) {
    try {
      foreach ($relative in $files) {
        if ($oldFiles -contains $relative) { Copy-File (Join-Path $backup $relative) (Join-Path $job.Target $relative) }
        else { Remove-Item -LiteralPath (Join-Path $job.Target $relative) -Force -ErrorAction SilentlyContinue }
      }
      $reason += ' The previous version was restored.'
      $changed = $false
    } catch { $reason += " Recovery also failed. The backup is in $backup. $($_.Exception.Message)" }
  }
  Write-Failure $reason
} finally {
  if ($committed -and $parentExited -and -not $restarted) {
    try { Start-Dremio $job.Exe | Out-Null; $restarted = $true }
    catch {
      Write-Failure "Dremio could not reopen: $($_.Exception.Message) Check $($job.Log). Backup: $backup"
      try {
        if ($job.Silent) { throw 'Silent recovery check' }
        Add-Type -AssemblyName System.Windows.Forms
        [Windows.Forms.MessageBox]::Show("Dremio could not reopen. Open it from its folder, or replace that folder with a fresh release ZIP. Details are in $($job.Log).", 'Dremio update') | Out-Null
      } catch {}
    }
  }
  if (-not $committed) {
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $backup -Recurse -Force -ErrorAction SilentlyContinue
  }
  # Leave failed-update backups in place for manual recovery.
  if ($restarted -and -not $changed) { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
  if ($restarted -and -not (Test-Path -LiteralPath $job.Error)) {
    Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $backup -Recurse -Force -ErrorAction SilentlyContinue
  }
}
''';
