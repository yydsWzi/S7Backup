#ifndef BootstrapAssetsDirectory
  #error "Supply BootstrapAssetsDirectory to ISCC. Use Build-S7BackupInstaller.ps1 -BootstrapAssetsDirectory."
#endif

#include "S7Backup.iss"

[Code]
var
  SourcePage: TInputOptionWizardPage;
  OriginalInstaller: String;
  PayloadPrepared: Boolean;

procedure InitializeWizard;
begin
  OriginalInstaller := ExpandConstant('{param:ORIGINALINSTALLER|}');
  SourcePage := CreateInputOptionPage(
    wpWelcome, '获取 MLogics 原版安装包', '选择原版安装包来源',
    '需要 MLogics S7 Backup 3.0.0.0。安装程序将验证原包，再生成简体中文版。',
    True, False);
  SourcePage.Add('从 MLogics 官网下载');
  SourcePage.Add('使用已下载的原版安装包');
  if OriginalInstaller = '' then
    SourcePage.SelectedValueIndex := 0
  else
    SourcePage.SelectedValueIndex := 1;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if WizardSilent or (CurPageID <> SourcePage.ID) then
    Exit;

  if SourcePage.SelectedValueIndex = 0 then begin
    OriginalInstaller := '';
    Exit;
  end;

  if OriginalInstaller = '' then
    OriginalInstaller := 'S7 Backup Setup 3.0.0.0.exe';
  Result := GetOpenFileName(
    '选择 MLogics S7 Backup 3.0.0.0 原版安装包', OriginalInstaller,
    ExpandConstant('{userdocs}'), 'Windows 安装程序 (*.exe)|*.exe', 'exe');
end;

procedure ExtractBootstrapAssets;
begin
  ExtractTemporaryFile('Prepare-OfficialPayload.ps1');
  ExtractTemporaryFile('Patch.exe');
  ExtractTemporaryFile('Mono.Cecil.dll');
  ExtractTemporaryFile('Mono.Cecil.Rocks.dll');
  ExtractTemporaryFile('S7BackupLocalization.dll');
  ExtractTemporaryFile('S7 Backup.resources.dll');
  ExtractTemporaryFile('MLogics.Forms.resources.dll');
  ExtractTemporaryFile('runtime-translations.tsv');
  ExtractTemporaryFile('runtime-scoped.tsv');
  ExtractTemporaryFile('S7Backup Launcher.exe');
  ExtractTemporaryFile('7z.exe');
  ExtractTemporaryFile('7z.dll');
  ExtractTemporaryFile('7zip-License.txt');
  ExtractTemporaryFile('7zip-Copying.txt');
  ExtractTemporaryFile('Mono.Cecil-LICENSE.txt');
  ExtractTemporaryFile('THIRD_PARTY.md');
  ExtractTemporaryFile('使用说明.md');
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  TempPath: String;
  OutputPath: String;
  ErrorPath: String;
  PowerShellPath: String;
  Arguments: String;
  ExitCode: Integer;
  Detail: AnsiString;
begin
  Result := '';
  if PayloadPrepared then
    Exit;

  if WizardSilent and (OriginalInstaller = '') and
     (ExpandConstant('{param:DOWNLOAD|}') <> '1') then begin
    Result := '静默安装请用 /ORIGINALINSTALLER 指定原版安装包，或用 /DOWNLOAD=1 同意从 MLogics 官网下载。';
    Exit;
  end;

  TempPath := ExpandConstant('{tmp}');
  OutputPath := AddBackslash(TempPath) + 's7backup-application';
  ErrorPath := AddBackslash(TempPath) + 's7backup-bootstrap-error.txt';
  PowerShellPath := ExpandConstant('{sysnative}\WindowsPowerShell\v1.0\powershell.exe');
  try
    WizardForm.PreparingLabel.Caption := '正在验证原版安装包并生成简体中文版，请稍候。';
    ExtractBootstrapAssets;
    if FileExists(ErrorPath) then
      DeleteFile(ErrorPath);
    Arguments := '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' +
      AddBackslash(TempPath) + 'Prepare-OfficialPayload.ps1" -OutputDirectory "' + OutputPath + '"';
    if OriginalInstaller <> '' then
      Arguments := Arguments + ' -OriginalInstaller "' + OriginalInstaller + '"';
    if not Exec(PowerShellPath, Arguments, TempPath, SW_HIDE, ewWaitUntilTerminated, ExitCode) then begin
      Result := '无法启动 Windows PowerShell。' + SysErrorMessage(ExitCode);
      Exit;
    end;
    if ExitCode <> 0 then begin
      if LoadStringFromFile(ErrorPath, Detail) then
        Result := Trim(Utf8Decode(Detail));
      if Result = '' then
        Result := '准备 S7 Backup 失败。错误代码 ' + IntToStr(ExitCode) + '。';
      Exit;
    end;
    if not FileExists(AddBackslash(OutputPath) + 'S7Backup Launcher.exe') or
       not FileExists(AddBackslash(OutputPath) + 'S7 Backup.exe') or
       not FileExists(AddBackslash(OutputPath) + 'S7Backup1500.exe') then begin
      Result := '生成的程序文件不完整。请重新运行安装程序。';
      Exit;
    end;
    PayloadPrepared := True;
  except
    Result := GetExceptionMessage;
  end;
end;
