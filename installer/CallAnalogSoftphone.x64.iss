; CallAnalog Softphone — Inno Setup 6 installer (Windows 7 SP1 x64 only)
; Packages the self-contained win-x64 publish output. Does not install OS
; updates, VC++, or any other prerequisites.
; Keep #define MyAppVersion in sync with VERSION at the repo root.
;
; Compile (after publishing):
;   "%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe" installer\CallAnalogSoftphone.x64.iss
; Output:
;   installer\output\CallAnalog-2.3.0-64bit.exe
;
; Signing: uncomment SignTool / SignedUninstaller after a code-signing
; certificate is installed. See docs/CODE_SIGNING.md.

#define MyAppName "CallAnalog Softphone"
#define MyAppVersion "2.3.0"
#define MyAppPublisher "CallAnalog"
#define MyAppExeName "CallAnalog.Softphone.exe"
#define MyAppMutex "Global\CallAnalog.Softphone.SingleInstance"

; SDK publish folder for TargetFramework net6.0-windows, RID win-x64.
; Multi-file self-contained layout: CallAnalog.Softphone.exe plus runtime DLLs,
; appsettings.json, Assets, and CallAnalog.Watchdog.exe.
#define PublishDir "..\bin\Release\net6.0-windows\win-x64\publish"
; Same watchdog binary the publish step copies into PublishDir. Listed again so
; the installer still includes it if that copy is missing from the publish folder.
#define WatchdogExe "..\tools\CallAnalog.Watchdog\bin\Release\publish-win-x64\CallAnalog.Watchdog.exe"

; Same AppId as installer\CallAnalogSoftphone.iss so 64-bit upgrades replace
; the previous 64-bit install (distinct from the 32-bit AppId).
#define MyAppId "{{8F3C1A72-6D4E-4B9A-9C21-2E7F5A91B0C4}"

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppCopyright=Copyright (C) {#MyAppPublisher}
VersionInfoVersion={#MyAppVersion}
VersionInfoProductName={#MyAppName}
VersionInfoCompany={#MyAppPublisher}
VersionInfoCopyright=Copyright (C) {#MyAppPublisher}

DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
MinVersion=6.1sp1
OnlyBelowVersion=6.2

OutputDir=output
OutputBaseFilename=CallAnalog-{#MyAppVersion}-64bit
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}

UsePreviousAppDir=yes
UsePreviousGroup=yes
CloseApplications=yes
RestartApplications=no
AppMutex={#MyAppMutex}

; User settings, logs, recordings, and credentials live under
; %LOCALAPPDATA%\CallAnalog (not {app}). This installer never deletes that folder.

; SignTool=signtool sign /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 /a $f
; SignedUninstaller=yes

#if FileExists("..\CallAnalog.Softphone.ico")
SetupIconFile=..\CallAnalog.Softphone.ico
#endif

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Files]
; Install the full multi-file publish tree. Exclude debug symbols.
Source: "{#PublishDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "*.pdb"
Source: "{#WatchdogExe}"; DestDir: "{app}"; Flags: ignoreversion skipifsourcedoesntexist

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Comment: "{#MyAppName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; WorkingDir: "{app}"; Comment: "{#MyAppName}"

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  Tls12ClientKey =
    'SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\TLS 1.2\Client';
  Tls12BackupKey = 'Software\CallAnalog\SoftphoneX64Tls12';
  Tls12EnabledName = 'Enabled';
  Tls12DisabledByDefaultName = 'DisabledByDefault';
  BackupPresentName = 'BackupPresent';
  BackupKeyExistedName = 'KeyExisted';
  BackupEnabledExistedName = 'EnabledExisted';
  BackupEnabledValueName = 'EnabledOriginal';
  BackupDisabledExistedName = 'DisabledByDefaultExisted';
  BackupDisabledValueName = 'DisabledByDefaultOriginal';
  AppliedEnabledName = 'AppliedEnabled';
  AppliedDisabledName = 'AppliedDisabledByDefault';

function IsWindows7Sp1X64: Boolean;
var
  WinVer: TWindowsVersion;
begin
  GetWindowsVersionEx(WinVer);
  Result :=
    IsWin64 and
    WinVer.NTPlatform and
    (WinVer.Major = 6) and
    (WinVer.Minor = 1) and
    (WinVer.ServicePackMajor >= 1) and
    (WinVer.Build >= 7601);
end;

function InitializeSetup: Boolean;
begin
  Result := False;

  if not IsWindows7Sp1X64 then
  begin
    MsgBox('This installer is for 64-bit Windows 7 Service Pack 1 only.'#13#10 +
      'It cannot be used on Windows 7 32-bit, Windows 8 / 8.1, Windows 10, or Windows 11.',
      mbError, MB_OK);
    Exit;
  end;

  Result := True;
end;

function BackupDwordValue(
  const SourceKey, ValueName, ExistedName, OriginalName: string): Boolean;
var
  Value: Cardinal;
begin
  Result := False;
  if RegQueryDWordValue(HKLM64, SourceKey, ValueName, Value) then
  begin
    if not RegWriteDWordValue(HKLM64, Tls12BackupKey, ExistedName, 1) then
      Exit;
    if not RegWriteDWordValue(HKLM64, Tls12BackupKey, OriginalName, Value) then
      Exit;
    Log(Format('TLS 1.2 Client %s original DWORD=%d', [ValueName, Value]));
  end
  else
  begin
    if not RegWriteDWordValue(HKLM64, Tls12BackupKey, ExistedName, 0) then
      Exit;
    Log(Format('TLS 1.2 Client %s did not exist before install', [ValueName]));
  end;
  Result := True;
end;

function SaveTls12OriginalState: Boolean;
begin
  Result := False;
  if RegKeyExists(HKLM64, Tls12ClientKey) then
  begin
    if not RegWriteDWordValue(HKLM64, Tls12BackupKey, BackupKeyExistedName, 1) then
      Exit;
  end
  else if not RegWriteDWordValue(HKLM64, Tls12BackupKey, BackupKeyExistedName, 0) then
    Exit;

  if not BackupDwordValue(Tls12ClientKey, Tls12EnabledName,
       BackupEnabledExistedName, BackupEnabledValueName) then
    Exit;
  if not BackupDwordValue(Tls12ClientKey, Tls12DisabledByDefaultName,
       BackupDisabledExistedName, BackupDisabledValueName) then
    Exit;
  if not RegWriteDWordValue(HKLM64, Tls12BackupKey, BackupPresentName, 1) then
    Exit;
  Result := True;
end;

function WriteAndVerifyDword(const ValueName: string; Expected: Cardinal): Boolean;
var
  Actual: Cardinal;
begin
  Result := False;
  if not RegWriteDWordValue(HKLM64, Tls12ClientKey, ValueName, Expected) then
  begin
    Log(Format('Failed to write TLS 1.2 Client %s', [ValueName]));
    Exit;
  end;
  if not RegQueryDWordValue(HKLM64, Tls12ClientKey, ValueName, Actual) then
  begin
    Log(Format('Failed to read back TLS 1.2 Client %s', [ValueName]));
    Exit;
  end;
  if Actual <> Expected then
  begin
    Log(Format('TLS 1.2 Client %s read back %d, expected %d', [ValueName, Actual, Expected]));
    Exit;
  end;
  Result := True;
end;

function ConfigureTls12Client: string;
begin
  Result := '';
  if not SaveTls12OriginalState then
  begin
    Result := 'Could not save the original TLS 1.2 Schannel Client registry values. Setup did not change TLS settings.';
    Exit;
  end;

  if not WriteAndVerifyDword(Tls12EnabledName, 1) then
  begin
    Result := 'Could not enable TLS 1.2 for Schannel Client (Enabled=1). Setup did not complete TLS configuration.';
    Exit;
  end;
  if not WriteAndVerifyDword(Tls12DisabledByDefaultName, 0) then
  begin
    Result := 'Could not enable TLS 1.2 for Schannel Client (DisabledByDefault=0). Setup did not complete TLS configuration.';
    Exit;
  end;

  if not RegWriteDWordValue(HKLM64, Tls12BackupKey, AppliedEnabledName, 1) then
  begin
    Result := 'TLS 1.2 was written, but Setup could not record the applied Enabled value.';
    Exit;
  end;
  if not RegWriteDWordValue(HKLM64, Tls12BackupKey, AppliedDisabledName, 0) then
  begin
    Result := 'TLS 1.2 was written, but Setup could not record the applied DisabledByDefault value.';
    Exit;
  end;

  Log('TLS 1.2 Schannel Client configured: Enabled=1, DisabledByDefault=0. No reboot requested.');
end;

function PrepareToInstall(var NeedsRestart: Boolean): string;
begin
  NeedsRestart := False;
  Result := '';
  { Installer is already Windows 7 SP1 x64-only; still gate so Win10/11 TLS is never touched. }
  if not IsWindows7Sp1X64 then
    Exit;
  Result := ConfigureTls12Client;
end;

function CurrentMatchesApplied(const ValueName, AppliedName: string): Boolean;
var
  Current, Applied: Cardinal;
begin
  Result := False;
  if not RegQueryDWordValue(HKLM64, Tls12ClientKey, ValueName, Current) then
    Exit;
  if not RegQueryDWordValue(HKLM64, Tls12BackupKey, AppliedName, Applied) then
    Exit;
  Result := Current = Applied;
end;

procedure RestoreDwordValue(
  const ValueName, ExistedName, OriginalName, AppliedName: string);
var
  Existed, Original: Cardinal;
begin
  if not CurrentMatchesApplied(ValueName, AppliedName) then
  begin
    Log(Format('Leaving TLS 1.2 Client %s unchanged; it no longer matches the CallAnalog-installed value.', [ValueName]));
    Exit;
  end;

  if not RegQueryDWordValue(HKLM64, Tls12BackupKey, ExistedName, Existed) then
  begin
    Log(Format('No backup existed-flag for TLS 1.2 Client %s; leaving value in place.', [ValueName]));
    Exit;
  end;

  if Existed = 1 then
  begin
    if not RegQueryDWordValue(HKLM64, Tls12BackupKey, OriginalName, Original) then
    begin
      Log(Format('Backup original for TLS 1.2 Client %s is missing; leaving current value.', [ValueName]));
      Exit;
    end;
    if RegWriteDWordValue(HKLM64, Tls12ClientKey, ValueName, Original) then
      Log(Format('Restored TLS 1.2 Client %s to original DWORD=%d', [ValueName, Original]))
    else
      Log(Format('Failed to restore TLS 1.2 Client %s', [ValueName]));
  end
  else
  begin
    if RegDeleteValue(HKLM64, Tls12ClientKey, ValueName) then
      Log(Format('Removed TLS 1.2 Client %s created by CallAnalog (it did not exist before install).', [ValueName]))
    else
      Log(Format('Failed to remove TLS 1.2 Client %s created by CallAnalog.', [ValueName]));
  end;
end;

procedure RestoreTls12Client;
var
  BackupPresent, KeyExisted: Cardinal;
begin
  if not IsWin64 then
    Exit;
  if not RegQueryDWordValue(HKLM64, Tls12BackupKey, BackupPresentName, BackupPresent) then
    Exit;
  if BackupPresent <> 1 then
    Exit;

  RestoreDwordValue(Tls12EnabledName, BackupEnabledExistedName,
    BackupEnabledValueName, AppliedEnabledName);
  RestoreDwordValue(Tls12DisabledByDefaultName, BackupDisabledExistedName,
    BackupDisabledValueName, AppliedDisabledName);

  if RegQueryDWordValue(HKLM64, Tls12BackupKey, BackupKeyExistedName, KeyExisted)
     and (KeyExisted = 0) then
  begin
    { Only remove the Client key if CallAnalog created it and both values are gone. }
    if (not RegValueExists(HKLM64, Tls12ClientKey, Tls12EnabledName)) and
       (not RegValueExists(HKLM64, Tls12ClientKey, Tls12DisabledByDefaultName)) then
    begin
      if RegDeleteKeyIncludingSubkeys(HKLM64, Tls12ClientKey) then
        Log('Removed TLS 1.2 Client key created by CallAnalog.')
      else
        Log('Left TLS 1.2 Client key in place (could not delete or it still has other values).');
    end;
  end;

  RegDeleteKeyIncludingSubkeys(HKLM64, Tls12BackupKey);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    RestoreTls12Client;
end;
