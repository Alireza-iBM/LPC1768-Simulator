#define Product "LPC1768 Simulator"
#define Version "1.0.0"
[Setup]
#ifdef SignRelease
SignTool=lpcsign
SignedUninstaller=yes
#endif
AppId={{913F610B-7E3B-4D09-9481-55D293573B17}
AppName={#Product}
AppVersion={#Version}
AppPublisher=LPC1768 Simulator Team
AppPublisherURL=https://github.com/Alireza-iBM/LPC1768-Simulator
VersionInfoDescription={#Product} Setup
VersionInfoVersion={#Version}.1
SetupIconFile=..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\LPC1768.exe
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DefaultDirName={localappdata}\Programs\LPC1768 Simulator
DisableProgramGroupPage=yes
WizardStyle=modern
OutputDir=..\dist
OutputBaseFilename=LPC1768-Setup-{#Version}-x64
Compression=lzma2/fast
SolidCompression=yes
CloseApplicationsFilter=LPC1768.exe
[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
[Files]
Source: "..\build\pack\stage\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "\python\site-packages\bin\*,__pycache__\*,*.pyc"
[Icons]
Name: "{autoprograms}\{#Product}"; Filename: "{app}\LPC1768.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\{#Product}"; Filename: "{app}\LPC1768.exe"; WorkingDir: "{app}"; Tasks: desktopicon
[Run]
Filename: "{app}\LPC1768.exe"; Description: "{cm:LaunchProgram,{#Product}}"; Flags: nowait postinstall skipifsilent
