#ifndef PayloadDirectory
  #error "Supply PayloadDirectory to ISCC. Use Build-S7BackupInstaller.ps1."
#endif
#ifndef ChineseMessagesFile
  #error "Supply ChineseMessagesFile to ISCC. Use Build-S7BackupInstaller.ps1."
#endif

#define ProductName "S7 Backup 简体中文版（非官方）"
#define ProductVersion "3.0.0.0"
#define SetupName "S7Backup-3.0.0.0-zh-CN-Setup"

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
UninstallDisplayIcon={app}\S7 Backup.exe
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
Source: "{#PayloadDirectory}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\S7 Backup（经典版）"; Filename: "{app}\S7 Backup.exe"; WorkingDir: "{app}"
Name: "{group}\S7 Backup 1500"; Filename: "{app}\S7Backup1500.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\S7 Backup 简体中文版"; Filename: "{app}\S7 Backup.exe"; WorkingDir: "{app}"; Tasks: desktopicon
