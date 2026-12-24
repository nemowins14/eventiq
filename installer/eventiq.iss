; Makes one setup file for Windows (Inno Setup)
[Setup]
AppName=EventIQ
AppVersion=1.2.0
AppPublisher=EventIQ student project
DefaultDirName={autopf}\EventIQ
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
SetupIconFile=..\mobile\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\eventiq.exe
OutputDir=..\output
OutputBaseFilename=EventIQ-Windows-Setup
Compression=lzma2
SolidCompression=yes

[Files]
Source: "..\mobile\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{autoprograms}\EventIQ"; Filename: "{app}\eventiq.exe"
Name: "{autodesktop}\EventIQ"; Filename: "{app}\eventiq.exe"

[Run]
Filename: "{app}\eventiq.exe"; Description: "Open EventIQ"; Flags: nowait postinstall skipifsilent
