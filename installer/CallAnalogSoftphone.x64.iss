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
