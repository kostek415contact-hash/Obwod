; Instalator dla bieżącego użytkownika. Wersja: ISCC /DVersion=x.y.z tools\windows.iss
[Setup]
AppId=pl.obwod.obwod
AppName=Obwód
AppVersion={#Version}
DefaultDirName={localappdata}\Programs\Obwod
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
CloseApplications=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\obwod.exe
OutputDir=..\dist
OutputBaseFilename=obwod-{#Version}-windows-setup

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\Obwód"; Filename: "{app}\obwod.exe"
Name: "{autodesktop}\Obwód"; Filename: "{app}\obwod.exe"

[Run]
Filename: "{app}\obwod.exe"; Description: "Uruchom Obwód"; Flags: nowait postinstall skipifsilent
Filename: "{app}\obwod.exe"; Flags: nowait skipifnotsilent
