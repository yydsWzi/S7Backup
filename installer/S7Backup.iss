#ifndef BootstrapAssetsDirectory
  #ifndef PayloadDirectory
    #error "Supply PayloadDirectory to ISCC. Use Build-S7BackupInstaller.ps1."
  #endif
#endif
#ifndef ChineseMessagesFile
  #error "Supply ChineseMessagesFile to ISCC. Use Build-S7BackupInstaller.ps1."
#endif

#define ProductName "S7 Backup 简体中文版（非官方）"
#define ProductVersion "3.0.0.0"
#ifdef BootstrapAssetsDirectory
  #define SetupName "S7Backup-3.0.0.0-zh-CN-WebSetup"
#else
  #define SetupName "S7Backup-3.0.0.0-zh-CN-Setup"
#endif

[Setup]
AppId={{5ADC026C-9FDA-4585-8E57-BFCA24293E6B}
AppName={#ProductName}
AppVersion={#ProductVersion}
AppPublisher=S7 Backup 简体中文项目
DefaultDirName={localappdata}\Programs\S7Backup-zh-CN
DefaultGroupName=S7 Backup 简体中文版
DisableProgramGroupPage=yes
AllowNoIcons=yes
PrivilegesRequired=lowest
UninstallDisplayIcon={app}\S7Backup Launcher.exe
OutputBaseFilename={#SetupName}
VersionInfoVersion={#ProductVersion}
WizardStyle=modern
Compression=lzma2
SolidCompression=yes

[Languages]
Name: "zh_CN"; MessagesFile: "{#ChineseMessagesFile}"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; Flags: unchecked

[Files]
#ifdef BootstrapAssetsDirectory
Source: "{#BootstrapAssetsDirectory}\*"; Flags: dontcopy
Source: "{tmp}\s7backup-application\*"; DestDir: "{app}"; ExternalSize: 12582912; Flags: external ignoreversion recursesubdirs createallsubdirs
#else
Source: "{#PayloadDirectory}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
#endif

[InstallDelete]
Type: files; Name: "{group}\S7 Backup（经典版）.lnk"
Type: files; Name: "{group}\S7 Backup 1500.lnk"
Type: files; Name: "{userdesktop}\S7 Backup 简体中文版.lnk"

[Icons]
Name: "{group}\S7 Backup 简体中文版"; Filename: "{app}\S7Backup Launcher.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\S7 Backup 简体中文版"; Filename: "{app}\S7Backup Launcher.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\S7Backup Launcher.exe"; Description: "打开 S7 Backup"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent unchecked
