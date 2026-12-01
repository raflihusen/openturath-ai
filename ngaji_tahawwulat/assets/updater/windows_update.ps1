param([Parameter(Mandatory=$true)][string]$Plan)
$ErrorActionPreference = 'Stop'
$cfg = Get-Content -LiteralPath $Plan -Raw -Encoding UTF8 | ConvertFrom-Json
$target = [IO.Path]::GetFullPath([string]$cfg.target)
$package = [IO.Path]::GetFullPath([string]$cfg.package)
$stage = [IO.Path]::GetFullPath([string]$cfg.stage)
$oldPid = [int]$cfg.parentPid
try {
if ($target.Contains('"') -or $target.Contains("`n") -or $target.Contains("`r")) { throw 'Invalid target' }
if (!(Test-Path -LiteralPath (Join-Path $target 'openturath_ai.exe'))) { throw 'Installed application not found' }
if ((Split-Path $stage -Parent) -ne (Split-Path $target -Parent)) { throw 'Invalid staging location' }
if ((Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash.ToLower() -ne $cfg.sha256) { throw 'Package checksum changed' }
if (!$cfg.allowAdhocTest) {
  $signature = Get-AuthenticodeSignature -LiteralPath $package
  $oldSignature = Get-AuthenticodeSignature -LiteralPath (Join-Path $target 'openturath_ai.exe')
  if ($oldSignature.Status -eq 'Valid') {
    if ($signature.Status -ne 'Valid') { throw 'Installer signature is not trusted' }
    if ($oldSignature.SignerCertificate.Subject -ne $signature.SignerCertificate.Subject) { throw 'Installer publisher changed' }
  } else {
    # Rilis gratis saat ini tidak memakai sertifikat komersial (NotSigned) dan
    # dilindungi oleh verifikasi SHA-256 ketat di atas. Tolak bila bertanda tangan
    # rusak/tidak valid/diubah (HashMismatch, NotTrusted, UnknownError, dsb.).
    if ($signature.Status -notin @('Valid', 'NotSigned')) {
      throw "Installer signature status rejected: $($signature.Status)"
    }
  }
}
$status = Join-Path $stage 'status'
$backup = Join-Path $stage 'previous'
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Get-ChildItem -LiteralPath $target -Force | Where-Object { $_.Name -notlike '*.WebView2' } | Copy-Item -Destination $backup -Recurse -Force
'waiting' | Set-Content -LiteralPath $status
New-Item -ItemType File -Path (Join-Path $stage 'ready') | Out-Null
$process = Get-Process -Id $oldPid -ErrorAction SilentlyContinue
$quitDeadline = (Get-Date).AddSeconds(120)
while ($process -and !$process.HasExited) {
  if (Test-Path -LiteralPath (Join-Path $stage 'cancelled')) { throw 'Install cancelled' }
  if ((Get-Date) -gt $quitDeadline) { throw 'Application did not close' }
  Start-Sleep -Milliseconds 200
}
if (Test-Path -LiteralPath (Join-Path $stage 'cancelled')) { throw 'Install cancelled' }
$targetPrefix = $target.TrimEnd('\') + '\'
$waitDeadline = (Get-Date).AddSeconds(3)
while ((Get-Date) -lt $waitDeadline) {
  $lingering = Get-Process -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -and $_.Path.StartsWith($targetPrefix, [StringComparison]::OrdinalIgnoreCase)
  }
  if (!$lingering) { break }
  $lingering | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 250
}
$replaced = $false
try {
  $replaced = $true
  $arguments = '/OTAUPDATE /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /OTADIR="' + $target + '"'
  $install = Start-Process -FilePath $package -ArgumentList $arguments -Wait -PassThru
  if ($install.ExitCode -ne 0) { throw "Installer failed: $($install.ExitCode)" }
  'installed' | Set-Content -LiteralPath $status
  $newProcess = Start-Process -FilePath (Join-Path $target 'openturath_ai.exe') -WorkingDirectory $target -PassThru
  $deadline = (Get-Date).AddSeconds(90)
  while (!(Test-Path -LiteralPath (Join-Path $stage 'confirmed'))) {
    if ((Get-Date) -gt $deadline -or $newProcess.HasExited) { throw 'Updated application did not confirm startup' }
    Start-Sleep -Milliseconds 500
  }
  $replaced = $false
  'confirmed' | Set-Content -LiteralPath $status
} catch {
  if ($newProcess -and !$newProcess.HasExited) {
    Stop-Process -Id $newProcess.Id -Force -ErrorAction SilentlyContinue
    try { $newProcess.WaitForExit(5000) | Out-Null } catch {}
  }
  $targetPrefix = $target.TrimEnd('\') + '\'
  Get-Process -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -and $_.Path.StartsWith($targetPrefix, [StringComparison]::OrdinalIgnoreCase)
  } | Stop-Process -Force -ErrorAction SilentlyContinue
  if ($replaced -and (Test-Path -LiteralPath $backup)) {
    # Restore the previous application, never the user profile or cookies.
    $failedDir = Join-Path $stage 'failed'
    for ($attempt = 0; $attempt -lt 6; $attempt++) {
      try {
        if (Test-Path -LiteralPath $target) {
          Move-Item -LiteralPath $target -Destination $failedDir -Force
        }
        Move-Item -LiteralPath $backup -Destination $target -Force
        break
      } catch {
        if ($attempt -eq 5) { throw }
        Start-Sleep -Milliseconds 500
      }
    }
    'rolled_back' | Set-Content -LiteralPath $status
    Start-Process -FilePath (Join-Path $target 'openturath_ai.exe') -WorkingDirectory $target
  }
  throw
}

} catch {
  try {
    $_.Exception.Message | Set-Content -LiteralPath (Join-Path $stage 'handoff_error.txt') -Encoding UTF8
  } catch {}
  'failed' | Set-Content -LiteralPath (Join-Path $stage 'handoff_failed')
  throw
}
