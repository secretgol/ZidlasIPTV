#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{8F4C7A21-6E3B-4B9D-9F12-0E7A4C2B19D4}
AppName=Open IPTV
AppVersion={#AppVersion}
AppVerName=Open IPTV {#AppVersion}
AppPublisher=Open IPTV
AppPublisherURL=https://github.com/secretgol/workflows
AppSupportURL=https://github.com/secretgol/workflows/releases
DefaultDirName={autopf}\Open IPTV
DefaultGroupName=Open IPTV
AllowNoIcons=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=..\dist_installer
OutputBaseFilename=OpenIPTV-Setup-{#AppVersion}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
UninstallDisplayIcon={app}\open_iptv.exe

[Languages]
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Open IPTV"; Filename: "{app}\open_iptv.exe"
Name: "{group}\{cm:UninstallProgram,Open IPTV}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Open IPTV"; Filename: "{app}\open_iptv.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\open_iptv.exe"; Description: "{cm:LaunchProgram,Open IPTV}"; Flags: nowait postinstall skipifsilent
