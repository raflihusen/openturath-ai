; Mesin pemasangan OpenTurath AI. Dijalankan senyap oleh layar pemasang
; (openturath_installer); pengguna tidak melihat wizard ini.
#define MyAppName "OpenTurath AI"
#ifndef MyAppVersion
#define MyAppVersion "0.0.0"
#endif
#ifndef PayloadRoot
#define PayloadRoot "..\..\OpenTurath_AI_Windows"
#endif
#define MyAppPublisher "OpenTurath AI"
#define MyAppURL "https://openturath.id"
#define MyAppExeName "openturath_ai.exe"

[Setup]
AppId={{62908AC4-7835-4E7B-89E2-2E198516F71A}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
VersionInfoVersion={#MyAppVersion}.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription={#MyAppName} Installer Engine
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}
VersionInfoCopyright=Copyright (C) 2026 {#MyAppPublisher}. All rights reserved.
DefaultDirName={localappdata}\Programs\{#MyAppName}
UninstallDisplayIcon={app}\{#MyAppExeName}
SetupIconFile=runner\resources\app_icon.ico
DisableProgramGroupPage=yes
OutputDir=..\build\installer_core
OutputBaseFilename=OpenTurath_AI_Core_Setup
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#PayloadRoot}\{#MyAppExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PayloadRoot}\*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PayloadRoot}\data\*"; DestDir: "{app}\data"; Flags: ignoreversion recursesubdirs createallsubdirs
; Prasyarat resmi Microsoft disediakan oleh tool\package_windows.ps1. Berkas ini
; WAJIB ada: tanpa skipifsourcedoesntexist, kompilasi gagal bila paket dibuat
; lewat jalur lain yang tidak membawa runtime.
Source: "{#PayloadRoot}\prerequisites\vc_redist.x64.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall; Check: VCRedistNeeded
Source: "{#PayloadRoot}\prerequisites\MicrosoftEdgeWebview2Setup.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall; Check: WebView2Needed

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; shellexec agar Windows meminta elevasi untuk pemasang Microsoft (pemasang ini berjalan tanpa hak admin).
Filename: "{tmp}\vc_redist.x64.exe"; Parameters: "/install /quiet /norestart"; StatusMsg: "Memasang Microsoft Visual C++ Runtime..."; Flags: shellexec waituntilterminated; Check: VCRedistNeeded
Filename: "{tmp}\MicrosoftEdgeWebview2Setup.exe"; Parameters: "/silent /install"; StatusMsg: "Memasang Microsoft Edge WebView2 Runtime..."; Flags: shellexec waituntilterminated; Check: WebView2Needed
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
// Runtime VC++ 2015-2022 x64 terpasang bila Installed=1 pada kunci ini.
function VCRedistNeeded: Boolean;
var
  Installed: Cardinal;
begin
  Result := True;
  if RegQueryDWordValue(HKLM64, 'SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\x64', 'Installed', Installed) then
    Result := (Installed <> 1);
end;

// Microsoft Edge WebView2 Evergreen Runtime terpasang bila nilai pv ada dan tidak kosong.
function WebView2Needed: Boolean;
var
  Version: String;
begin
  Result := True;
  if RegQueryStringValue(HKLM, 'SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'pv', Version) and (Version <> '') and (Version <> '0.0.0.0') then
    Result := False
  else if RegQueryStringValue(HKCU, 'Software\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}', 'pv', Version) and (Version <> '') and (Version <> '0.0.0.0') then
    Result := False;
end;

// Daftarkan aturan Windows Defender Firewall Outbound saja (bukan Inbound),
// hanya pada instalasi interaktif (bukan /OTAUPDATE senyap agar tidak memicu UAC),
// dengan jalur penuh System32 PowerShell dan nama aturan tepat.
function IsOtaSilentMode: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
  begin
    if CompareText(ParamStr(I), '/OTAUPDATE') = 0 then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

procedure AddWindowsFirewallRules;
var
  ExePath, EscapedPath, PsExe, Params: String;
  ResultCode: Integer;
begin
  if IsOtaSilentMode then Exit;
  ExePath := ExpandConstant('{app}\{#MyAppExeName}');
  EscapedPath := ExePath;
  StringChangeEx(EscapedPath, '''', '''''', True);
  PsExe := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
  Params :=
    '-NoProfile -NonInteractive -WindowStyle Hidden -Command "' +
    '$e = ''' + EscapedPath + '''; ' +
    'Get-NetFirewallRule -DisplayName ''OpenTurath AI Outbound'',''OpenTurath AI Inbound'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue; ' +
    'New-NetFirewallRule -DisplayName ''OpenTurath AI Outbound'' -Direction Outbound -Program $e -Action Allow -Profile Any -Enabled True | Out-Null"';
  ShellExec('runas', PsExe, Params, '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
    AddWindowsFirewallRules;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  PsExe: String;
  ResultCode: Integer;
begin
  if CurUninstallStep = usPostUninstall then
  begin
    PsExe := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
    ShellExec('runas', PsExe,
      '-NoProfile -NonInteractive -WindowStyle Hidden -Command "Get-NetFirewallRule -DisplayName ''OpenTurath AI Outbound'',''OpenTurath AI Inbound'' -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue"',
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  end;
end;
