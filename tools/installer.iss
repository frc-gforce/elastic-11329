; Makes GForce-Elastic-Setup.exe: one file that installs G-Force Elastic.
; Used by make-package.ps1, which gives AppDir (the app with the VC++ runtime), OutDir and Version.
#ifndef AppDir
  #error Run tools\make-package.ps1
#endif
#define Name "G-Force Elastic"
#define Exe "elastic_dashboard.exe"
#define Url "https://github.com/frc-gforce/elastic-11329"
#define Wpilib "C:\Users\Public\wpilib"

[Setup]
; Not the AppId of the original Elastic: both can be installed
AppId={{6B0C6E0E-2A5B-4C1B-9E5D-113292027E1A}
AppName={#Name}
AppVersion={#Version}
AppPublisher=G-Force 11329
AppPublisherURL={#Url}
AppSupportURL={#Url}
AppUpdatesURL={#Url}/releases
VersionInfoVersion={#Version}
VersionInfoProductName={#Name}
DefaultDirName={localappdata}\Programs\G-Force Elastic
DisableDirPage=yes
DisableProgramGroupPage=yes
; No administrator needed
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\{#Exe}
SetupIconFile=..\windows\runner\resources\app_icon.ico
OutputDir={#OutDir}
OutputBaseFilename=GForce-Elastic-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=force
RestartApplications=no
ShowLanguageDialog=auto

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "hebrew"; MessagesFile: "compiler:Languages\Hebrew.isl"

[CustomMessages]
english.DriverStation=Open it from the Driver Station (replaces the Elastic of WPILib, and keeps a copy)
hebrew.DriverStation=לפתוח מתוך ה-Driver Station (מחליף את ה-Elastic של WPILib ושומר עותק)
english.CannotReplace=Could not replace the Elastic of WPILib in %1. Close Elastic and the Driver Station and try again.
hebrew.CannotReplace=אי אפשר להחליף את ה-Elastic של WPILib בתיקייה %1. סגור את Elastic ואת ה-Driver Station ונסה שוב.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"
Name: "driverstation"; Description: "{cm:DriverStation}"; Check: HasWpilib

[Files]
Source: "{#AppDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
#define Year
#sub AddYear
Source: "{#AppDir}\*"; DestDir: "{#Wpilib}\{#Year}\elastic"; Flags: ignoreversion recursesubdirs createallsubdirs; Tasks: driverstation; Check: HasYear('{#Year}')
#endsub
#for {Year = 2026; Year <= 2030; Year++} AddYear

[Icons]
Name: "{autoprograms}\{#Name}"; Filename: "{app}\{#Exe}"
Name: "{autodesktop}\{#Name}"; Filename: "{app}\{#Exe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#Exe}"; Description: "{cm:LaunchProgram,{#Name}}"; Flags: nowait postinstall skipifsilent

[Code]
const
  FirstYear = 2026;
  LastYear = 2030;

function HasYear(Year: String): Boolean;
begin
  Result := DirExists('{#Wpilib}\' + Year);
end;

function HasWpilib: Boolean;
var
  Year: Integer;
begin
  Result := False;
  for Year := FirstYear to LastYear do
    Result := Result or HasYear(IntToStr(Year));
end;

function ElasticOf(Year: Integer): String;
begin
  Result := '{#Wpilib}\' + IntToStr(Year) + '\elastic';
end;

{ Before copying: the first time WPILib's own Elastic becomes "elastic.original", later our old one goes away. }
procedure CurStepChanged(CurStep: TSetupStep);
var
  Year: Integer;
  Folder: String;
  Done: Boolean;
begin
  if (CurStep <> ssInstall) or not WizardIsTaskSelected('driverstation') then
    Exit;
  for Year := FirstYear to LastYear do
  begin
    Folder := ElasticOf(Year);
    if DirExists(Folder) then
    begin
      if DirExists(Folder + '.original') then
        Done := DelTree(Folder, True, True, True)
      else
        Done := RenameFile(Folder, Folder + '.original');
      if not Done then
        RaiseException(FmtMessage(CustomMessage('CannotReplace'), [Folder]));
    end;
  end;
end;

{ Gives WPILib its own Elastic back. }
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Year: Integer;
  Folder: String;
begin
  if CurUninstallStep <> usPostUninstall then
    Exit;
  for Year := FirstYear to LastYear do
  begin
    Folder := ElasticOf(Year);
    if DirExists(Folder + '.original') and not FileExists(Folder + '\{#Exe}') then
    begin
      DelTree(Folder, True, True, True);
      RenameFile(Folder + '.original', Folder);
    end;
  end;
end;
