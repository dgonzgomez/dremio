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
    $fixtureExe = Join-Path ([IO.Path]::GetTempPath()) ('Dremio-failed-' + [guid]::NewGuid() + '.exe')
    try {
      Add-Type -TypeDefinition $code -OutputAssembly $fixtureExe -OutputType WindowsApplication
      [IO.File]::Copy($fixtureExe, (Join-Path $payload 'Dremio.exe'))
    } finally { [IO.File]::Delete($fixtureExe) }
  }
  $zip = Join-Path $case 'update.zip'
  if ($mode -eq 'bad-zip') { [IO.File]::WriteAllText($zip, 'incomplete ZIP') }
  else {
    $zipRoot = if ($mode -in @('root-success','dart')) { $payload } else { Join-Path $case 'payload' }
    [IO.Compression.ZipFile]::CreateFromDirectory($zipRoot, $zip)
  }
  $helperExe = Join-Path $case 'DremioUpdater.exe'
  [IO.File]::Copy((Join-Path $target 'DremioUpdater.exe'), $helperExe)
  $parent = Start-TestApp $target
  if ($mode -eq 'dart') {
    try {
      # Exercise the exact archive sent to users. A stale file proves installation actually ran.
      $package = (Resolve-Path -LiteralPath 'Dremio-windows-x64.zip').Path
      $asset = 'data/flutter_assets/assets/dremio-mark.svg'
      $expectedHash = (Get-FileHash -LiteralPath (Join-Path $Bundle $asset)).Hash
      [IO.File]::WriteAllText((Join-Path $target $asset), 'old asset')
      & dart test/windows_handoff.dart (Join-Path $target 'DremioUpdater.exe') $package $version $parent.Id
      if ($LASTEXITCODE -ne 0) { throw 'The Settings handoff failed.' }
      Assert (-not $parent.HasExited) 'Dremio must remain open until it exits itself.'
      $parent.Kill(); $parent.WaitForExit(5000) | Out-Null
      $deadline = [DateTime]::UtcNow.AddSeconds(75)
      do {
        Start-Sleep -Milliseconds 250
        $opened = @(Get-Process -Name Dremio -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $target 'Dremio.exe') -and $_.MainWindowHandle -ne [IntPtr]::Zero }).Count -gt 0
      } until ($opened -or [DateTime]::UtcNow -ge $deadline)
      Assert $opened 'Dremio did not reopen after the Settings handoff.'
      Assert ((Get-FileHash -LiteralPath (Join-Path $target $asset)).Hash -eq $expectedHash) 'Settings did not install the packaged files.'
      Write-Output 'Settings handoff installs and reopens Dremio.'
    } finally { Stop-TestApp $target }
    return
  }
  $job = @{ Ready=(Join-Path $case 'ready'); Commit=(Join-Path $case 'commit'); Error=(Join-Path $case 'error.txt') }
  $start = New-Object Diagnostics.ProcessStartInfo
  $start.FileName = $helperExe
  $start.UseShellExecute = $false
  $start.WorkingDirectory = $case
  $expected = if ($mode -eq 'wrong-version') { '99.99.99' } else { $version }
  $start.Arguments = "$($parent.Id) `"$zip`" $expected"
  $helper = [Diagnostics.Process]::Start($start)
  try {
    if ($mode -in @('bad-zip','wrong-version')) {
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
    if ($mode -in @('success', 'root-success')) {
      Assert (-not (Test-Path -LiteralPath $job.Error)) 'The valid bundle must install and reopen.'
      Assert (([IO.File]::ReadAllText((Join-Path $target 'update-marker.txt'))) -eq 'new') 'New files were not installed.'
    } elseif ($mode -eq 'launch-failure') {
      Assert (Test-Path -LiteralPath $job.Error) 'A failed launch must report the failure.'
      Assert ((Get-FileHash -LiteralPath (Join-Path $target 'Dremio.exe')).Hash -eq $oldHash) 'A failed launch must restore the old executable.'
      Assert (([IO.File]::ReadAllText((Join-Path $target 'update-marker.txt'))) -eq 'old') 'A failed launch must restore the whole prior bundle.'
    }
    if ($mode -notin @('bad-zip','wrong-version')) {
      Assert (@(Get-Process -Name Dremio -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $target 'Dremio.exe') }).Count -gt 0) 'Dremio was left closed.'
    }
    Write-Output "$name passed."
  } finally {
    if (-not $parent.HasExited) { $parent.Kill(); $parent.WaitForExit(5000) | Out-Null }
    if (-not $helper.HasExited) { $helper.Kill(); $helper.WaitForExit(5000) | Out-Null }
    Stop-TestApp $target
  }
}
function Run-LegacyUpgrade {
  # Exercise the helper shipped in 0.6.10 against this release's root-level bundle.
  $oldDart = (& git show 'v0.6.10:lib/update.dart') -join "`n"
  if ($LASTEXITCODE -ne 0 -or $oldDart -notmatch "(?s)const _windowsScript = r'''(.*?)'''") {
    throw 'Could not read the updater from the published 0.6.10 tag.'
  }
  $oldScript = $Matches[1]
  $case = Join-Path ([IO.Path]::GetTempPath()) ('Dremio-legacy-update-' + [guid]::NewGuid())
  $target = Join-Path $case 'installed app'
  $payload = Join-Path $case 'payload'
  [IO.Directory]::CreateDirectory($target) | Out-Null
  [IO.Directory]::CreateDirectory($payload) | Out-Null
  Get-ChildItem -LiteralPath $Bundle -Force | Copy-Item -Destination $target -Recurse -Force
  Get-ChildItem -LiteralPath $Bundle -Force | Copy-Item -Destination $payload -Recurse -Force
  [IO.File]::WriteAllText((Join-Path $target 'update-marker.txt'), 'old')
  [IO.File]::WriteAllText((Join-Path $payload 'update-marker.txt'), 'new')
  $zip = Join-Path $case 'Dremio-windows-x64.zip'
  [IO.Compression.ZipFile]::CreateFromDirectory($payload, $zip)
  $helperScript = Join-Path $case 'legacy.ps1'
  [IO.File]::WriteAllText($helperScript, $oldScript, $utf8)
  $started = Join-Path $case 'started'
  $log = Join-Path $case 'failure.log'
  $parent = Start-TestApp $target
  $helper = $null
  function Q([string]$value) { return "'" + $value.Replace("'", "''") + "'" }
  $command = '& ' + (Q $helperScript) + ' -ProcessId ' + $parent.Id + ' -Zip ' + (Q $zip) + ' -Target ' + (Q $target) + ' -Exe ' + (Q (Join-Path $target 'Dremio.exe')) + ' -Log ' + (Q $log) + ' -Started ' + (Q $started)
  $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
  try {
    $helper = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) -PassThru -WindowStyle Hidden
    Wait-For $started $helper
    $parent.Kill(); $parent.WaitForExit(5000) | Out-Null
    Assert ($helper.WaitForExit(120000)) 'The 0.6.10 updater did not finish.'
    Assert (-not (Test-Path -LiteralPath $log)) 'The 0.6.10 updater reported a failure.'
    Assert (([IO.File]::ReadAllText((Join-Path $target 'update-marker.txt'))) -eq 'new') 'The 0.6.10 updater did not install the new bundle.'
    $deadline = [DateTime]::UtcNow.AddSeconds(45)
    $opened = $false
    while ([DateTime]::UtcNow -lt $deadline -and -not $opened) {
      $opened = @(Get-Process -Name Dremio -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $target 'Dremio.exe') -and $_.MainWindowHandle -ne [IntPtr]::Zero }).Count -gt 0
      if (-not $opened) { Start-Sleep -Milliseconds 200 }
    }
    Assert $opened 'The 0.6.10 updater did not reopen the new app.'
    Write-Output 'Published 0.6.10 updater installs and opens the new release.'
  } finally {
    if (-not $parent.HasExited) { $parent.Kill(); $parent.WaitForExit(5000) | Out-Null }
    if ($null -ne $helper -and -not $helper.HasExited) { $helper.Kill(); $helper.WaitForExit(5000) | Out-Null }
    Stop-TestApp $target
    Remove-Item -LiteralPath $case -Recurse -Force -ErrorAction SilentlyContinue
  }
}
function Run-PublishedUpgrade {
  # People on 7.0.2 update with the PowerShell helper that shipped in it, not with this release's helper.
  $oldDart = (& git show 'v7.0.2:lib/update.dart') -join "`n"
  if ($LASTEXITCODE -ne 0 -or $oldDart -notmatch "(?s)const _windowsScript = r'''(.*?)'''") {
    throw 'Could not read the updater from the published 7.0.2 tag.'
  }
  $oldScript = $Matches[1]
  $case = Join-Path $root 'from 7.0.2'
  $target = Join-Path $case 'installed app'
  $job = Join-Path $case 'job'
  [IO.Directory]::CreateDirectory($target) | Out-Null
  [IO.Directory]::CreateDirectory($job) | Out-Null
  Get-ChildItem -LiteralPath $Bundle -Force | Copy-Item -Destination $target -Recurse -Force
  $asset = 'data/flutter_assets/assets/dremio-mark.svg'
  $expectedHash = (Get-FileHash -LiteralPath (Join-Path $Bundle $asset)).Hash
  [IO.File]::WriteAllText((Join-Path $target $asset), 'old asset')
  # 7.0.2 has no standalone updater, so this also proves the new one gets installed.
  [IO.File]::Delete((Join-Path $target 'DremioUpdater.exe'))
  $zip = Join-Path $case 'Dremio-windows-x64.zip'
  [IO.File]::Copy((Resolve-Path -LiteralPath 'Dremio-windows-x64.zip').Path, $zip)
  $helperScript = Join-Path $job 'update.ps1'
  [IO.File]::WriteAllText($helperScript, $oldScript, $utf8)
  $failure = Join-Path $job 'error.txt'
  $parent = Start-TestApp $target
  $helper = $null
  try {
    $request = Join-Path $job 'request.json'
    $fields = @{
      ParentPid = $parent.Id; Zip = $zip; Target = $target; Exe = (Join-Path $target 'Dremio.exe'); Version = $version
      Log = (Join-Path $job 'failure.log'); Ready = (Join-Path $job 'ready'); Commit = (Join-Path $job 'commit')
      Abort = (Join-Path $job 'abort'); Error = $failure; Silent = $true
    }
    [IO.File]::WriteAllText($request, ($fields | ConvertTo-Json), $utf8)
    $command = "& '" + $helperScript.Replace("'", "''") + "' -Request '" + $request.Replace("'", "''") + "'"
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
    $helper = Start-Process powershell.exe -ArgumentList @('-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-EncodedCommand', $encoded) -PassThru -WindowStyle Hidden
    Wait-For $fields.Ready $helper
    [IO.File]::WriteAllText($fields.Commit, 'install')
    $parent.Kill(); $parent.WaitForExit(5000) | Out-Null
    Assert ($helper.WaitForExit(120000)) 'The 7.0.2 updater did not finish.'
    if (Test-Path -LiteralPath $failure) { throw "The 7.0.2 updater failed: $([IO.File]::ReadAllText($failure))" }
    Assert ((Get-FileHash -LiteralPath (Join-Path $target $asset)).Hash -eq $expectedHash) 'The 7.0.2 updater did not install the new files.'
    Assert (Test-Path -LiteralPath (Join-Path $target 'DremioUpdater.exe')) 'The new updater was not installed.'
    Assert (@(Get-Process -Name Dremio -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq (Join-Path $target 'Dremio.exe') }).Count -gt 0) 'The 7.0.2 updater did not reopen Dremio.'
    Write-Output 'Published 7.0.2 updater installs and opens the new release.'
  } finally {
    if (-not $parent.HasExited) { $parent.Kill(); $parent.WaitForExit(5000) | Out-Null }
    if ($null -ne $helper -and -not $helper.HasExited) { $helper.Kill(); $helper.WaitForExit(5000) | Out-Null }
    Stop-TestApp $target
  }
}
try {
  Run-Case 'Broken ZIP keeps app open' 'bad-zip'
  Run-Case 'Version mismatch keeps app open' 'wrong-version'
  Run-Case 'Release ZIP updates and reopens' 'root-success'
  Run-Case 'Nested ZIP updates and reopens' 'success'
  Run-Case 'Failed launch restores previous version' 'launch-failure'
  Run-Case 'Settings handoff' 'dart'
  Run-LegacyUpgrade
  Run-PublishedUpgrade
} finally { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
