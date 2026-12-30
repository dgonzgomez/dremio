param([string]$Bundle = 'build/windows/x64/runner/Release')
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') { throw 'Run this check on Windows.' }
Add-Type -AssemblyName System.IO.Compression.FileSystem
$Bundle = (Resolve-Path -LiteralPath $Bundle).Path
$version = [Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $Bundle 'Dremio.exe')).ProductVersion
if ($version -notmatch '^(\d+\.\d+\.\d+)') { throw 'Missing app version.' }
$version = $Matches[1]
$root = Join-Path ([IO.Path]::GetTempPath()) ("Dremio updater's ü [checks] " + [guid]::NewGuid())
[IO.Directory]::CreateDirectory($root) | Out-Null
$dart = Get-Content -LiteralPath 'lib/update.dart' -Raw
if ($dart -notmatch "(?s)const _windowsScript = r'''(.*?)'''") { throw 'Missing updater helper.' }
$script = $Matches[1]
$utf8 = New-Object Text.UTF8Encoding($true)
function Assert([bool]$ok, [string]$message) { if (-not $ok) { throw $message } }
function Wait-For([string]$path, [Diagnostics.Process]$helper) {
  $deadline = [DateTime]::UtcNow.AddSeconds(90)
  while (-not (Test-Path -LiteralPath $path)) {
    if ($helper.HasExited) {
      $errorFile = Join-Path ([IO.Path]::GetDirectoryName($path)) 'error.txt'
      $reason = if (Test-Path -LiteralPath $errorFile) { [IO.File]::ReadAllText($errorFile) } else { 'No error file.' }
      throw "Updater exited before writing ${path}: $reason"
    }
    if ([DateTime]::UtcNow -ge $deadline) { $helper.Kill(); throw "Timed out waiting for $path" }
    Start-Sleep -Milliseconds 100
  }
}
function Stop-TestApp([string]$target) {
  foreach ($process in @(Get-Process -Name Dremio -ErrorAction SilentlyContinue)) {
    if ($process.Path -eq (Join-Path $target 'Dremio.exe')) { $process.Kill(); $process.WaitForExit(5000) | Out-Null }
  }
}
function Start-TestApp([string]$target) {
  $start = New-Object Diagnostics.ProcessStartInfo
  $start.FileName = Join-Path $target 'Dremio.exe'
  $start.WorkingDirectory = $target
  $start.UseShellExecute = $false
  $app = [Diagnostics.Process]::Start($start)
  $deadline = [DateTime]::UtcNow.AddSeconds(45)
  while ([DateTime]::UtcNow -lt $deadline) {
    $app.Refresh()
    if ($app.HasExited) { throw "Test app exited before opening a window (code $($app.ExitCode))." }
    if ($app.MainWindowHandle -ne [IntPtr]::Zero) { return $app }
    Start-Sleep -Milliseconds 200
  }
  $app.Kill()
  throw 'Test app did not open a window.'
}
function Run-Case([string]$name, [string]$mode) {
  $case = Join-Path $root $name
  $target = Join-Path $case 'installed app'
  [IO.Directory]::CreateDirectory($target) | Out-Null
  Get-ChildItem -LiteralPath $Bundle -Force | Copy-Item -Destination $target -Recurse -Force
  [IO.File]::WriteAllText((Join-Path $target 'update-marker.txt'), 'old')
  $oldHash = (Get-FileHash -LiteralPath (Join-Path $target 'Dremio.exe')).Hash
  $payload = Join-Path $case 'payload/Dremio Release'
  [IO.Directory]::CreateDirectory($payload) | Out-Null
  Get-ChildItem -LiteralPath $Bundle -Force | Copy-Item -Destination $payload -Recurse -Force
  [IO.File]::WriteAllText((Join-Path $payload 'update-marker.txt'), 'new')
  if ($mode -eq 'launch-failure') {
    Remove-Item -LiteralPath (Join-Path $payload 'Dremio.exe')
    $code = @"
using System;
using System.Reflection;
[assembly: AssemblyInformationalVersion("$version")]
public static class FailedDremio { public static void Main() { Environment.Exit(23); } }
"@
    Add-Type -TypeDefinition $code -OutputAssembly (Join-Path $payload 'Dremio.exe') -OutputType WindowsApplication
  }
  $zip = Join-Path $case 'update.zip'
  if ($mode -eq 'bad-zip') { [IO.File]::WriteAllText($zip, 'incomplete ZIP') }
  else { [IO.Compression.ZipFile]::CreateFromDirectory((Join-Path $case 'payload'), $zip) }
  $helperScript = Join-Path $case 'update.ps1'
  [IO.File]::WriteAllText($helperScript, $script, $utf8)
  $parent = Start-TestApp $target
  $job = @{ ParentPid=$parent.Id; Zip=$zip; Target=$target; Exe=(Join-Path $target 'Dremio.exe'); Log=(Join-Path $case 'failure.log'); Ready=(Join-Path $case 'ready'); Commit=(Join-Path $case 'commit'); Abort=(Join-Path $case 'abort'); Error=(Join-Path $case 'error.txt'); Version=$version; Silent=$true }
  $request = Join-Path $case 'request.json'
  [IO.File]::WriteAllText($request, ($job | ConvertTo-Json), $utf8)
  $command = "& '" + $helperScript.Replace("'", "''") + "' -Request '" + $request.Replace("'", "''") + "'"
  $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
  $helper = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) -PassThru -WindowStyle Hidden
  try {
    if ($mode -eq 'bad-zip') {
      Wait-For $job.Error $helper
      Assert (-not $parent.HasExited) 'A broken ZIP must leave the old app open.'
      Assert (-not (Test-Path -LiteralPath $job.Ready)) 'A broken ZIP must not authorize shutdown.'
      Assert (([IO.File]::ReadAllText((Join-Path $target 'update-marker.txt'))) -eq 'old') 'A broken ZIP must not modify installed files.'
    } else {
      Wait-For $job.Ready $helper
      Assert (-not $parent.HasExited) 'Preparation must not close the parent app.'
      Assert (([IO.File]::ReadAllText((Join-Path $target 'update-marker.txt'))) -eq 'old') 'Preparation must not replace installed files.'
      [IO.File]::WriteAllText($job.Commit, 'install')
      $parent.Kill(); $parent.WaitForExit(5000) | Out-Null
    }
    Assert ($helper.WaitForExit(120000)) 'Updater did not finish.'
    if ($mode -eq 'success') {
      Assert (-not (Test-Path -LiteralPath $job.Error)) 'The valid bundle must install and reopen.'
      Assert (([IO.File]::ReadAllText((Join-Path $target 'update-marker.txt'))) -eq 'new') 'New files were not installed.'
    } elseif ($mode -eq 'launch-failure') {
      Assert (Test-Path -LiteralPath $job.Error) 'A failed launch must report the failure.'
      Assert ((Get-FileHash -LiteralPath (Join-Path $target 'Dremio.exe')).Hash -eq $oldHash) 'A failed launch must restore the old executable.'
      Assert (([IO.File]::ReadAllText((Join-Path $target 'update-marker.txt'))) -eq 'old') 'A failed launch must restore the whole prior bundle.'
    }
    if ($mode -ne 'bad-zip') {
      Assert (@(Get-Process -Name Dremio -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $target 'Dremio.exe') }).Count -gt 0) 'Dremio was left closed.'
    }
    Write-Output "$name passed."
  } finally {
    if (-not $parent.HasExited) { $parent.Kill(); $parent.WaitForExit(5000) | Out-Null }
    if (-not $helper.HasExited) { $helper.Kill(); $helper.WaitForExit(5000) | Out-Null }
    Stop-TestApp $target
  }
}
try {
  Run-Case 'Broken ZIP keeps app open' 'bad-zip'
  Run-Case 'Nested ZIP updates and reopens' 'success'
  Run-Case 'Failed launch restores previous version' 'launch-failure'
} finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
