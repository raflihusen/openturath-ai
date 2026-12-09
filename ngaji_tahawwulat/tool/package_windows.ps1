$ErrorActionPreference = 'Stop'
$bundle = Join-Path $PSScriptRoot '../build/windows/x64/runner/Release'
$armBundle = Join-Path $PSScriptRoot '../build/windows/arm64/runner/Release'
if (!(Test-Path $bundle) -and (Test-Path $armBundle)) {
  throw "Terdeteksi build ARM64 di $armBundle. Firebase C++ SDK hanya mendukung Windows x64 — gunakan Flutter SDK x64 & VS 2022 x64 Build Tools (satu installer x64 berjalan di PC x64 dan ARM64)."
}
foreach ($required in @('ngaji_tahawwulat.exe', 'flutter_windows.dll', 'data/icudtl.dat', 'data/app.so', 'data/flutter_assets')) {
  if (!(Test-Path (Join-Path $bundle $required))) { throw "Missing bundle component: $required" }
}
$prerequisites = Join-Path $bundle 'prerequisites'
New-Item -ItemType Directory -Force -Path $prerequisites | Out-Null
# Official signed Microsoft installers; no installation or public deployment here.
$downloads = @{
  'MicrosoftEdgeWebview2Setup.exe' = 'https://go.microsoft.com/fwlink/p/?LinkId=2124703'
  'vc_redist.x64.exe' = 'https://aka.ms/vs/17/release/vc_redist.x64.exe'
}
foreach ($name in $downloads.Keys) {
  $file = Join-Path $prerequisites $name
  Invoke-WebRequest -Uri $downloads[$name] -OutFile $file
  $signature = Get-AuthenticodeSignature $file
  if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
    throw "Invalid Microsoft signature: $name"
  }
}
@'
Maktabah Fikih Tahawwulat — Windows x64

1. Ekstrak seluruh isi ZIP ke folder yang dapat ditulisi. Pertahankan folder data dan semua berkas DLL.
2. Pasang prerequisites/vc_redist.x64.exe jika Microsoft Visual C++ Runtime belum tersedia.
3. Pasang prerequisites/MicrosoftEdgeWebview2Setup.exe jika WebView2 Runtime belum tersedia.
4. Jalankan ngaji_tahawwulat.exe.

Paket rilis langsung website Maktabah Fikih Tahawwulat (https://maktabah.openturath.id).
'@ | Set-Content (Join-Path $bundle 'README-Windows.txt') -Encoding utf8
$files = Get-ChildItem $bundle -Recurse -File
$files | ForEach-Object {
  $relative = [IO.Path]::GetRelativePath($bundle, $_.FullName)
  "$((Get-FileHash $_.FullName -Algorithm SHA256).Hash)  $relative"
} | Set-Content (Join-Path $bundle 'SHA256SUMS.txt')
$archive = Join-Path $PSScriptRoot '../build/windows/Maktabah_Tahawwulat_Windows_x64.zip'
Compress-Archive -Path (Join-Path $bundle '*') -DestinationPath $archive -Force
$zipHash = (Get-FileHash $archive -Algorithm SHA256).Hash.ToLower()
"$zipHash  Maktabah_Tahawwulat_Windows_x64.zip" | Set-Content "$archive.sha256" -Encoding ascii
Get-FileHash $archive -Algorithm SHA256
