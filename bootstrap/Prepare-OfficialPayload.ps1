#Requires -Version 5.1
[CmdletBinding()]
param(
    [string]$OriginalInstaller,
    [Parameter(Mandatory)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
$bootstrapError = Join-Path $PSScriptRoot 's7backup-bootstrap-error.txt'
$utf8 = [Text.UTF8Encoding]::new($false)
if ([IO.File]::Exists($bootstrapError)) { [IO.File]::Delete($bootstrapError) }
$scratch = Join-Path $PSScriptRoot ('source-' + [Guid]::NewGuid().ToString('N'))
$expectedHash = '216F5F31B8CCF94F9072D2886CCDCEA7EA53F0D43913ED89F0AEF502DBEE5AEB'
$originalName = 'S7 Backup Setup 3.0.0.0.exe'

try {
    Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Management\Microsoft.PowerShell.Management.psd1')
    Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Utility\Microsoft.PowerShell.Utility.psd1')
    [void][IO.Directory]::CreateDirectory($scratch)
    $verifiedInstaller = Join-Path $scratch $originalName
    if ($OriginalInstaller) {
        Copy-Item -LiteralPath $OriginalInstaller -Destination $verifiedInstaller
    }
    else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $officialUrl = 'https://www.mlogics-automation.com/MLogics/Install%20Center/S7%20Backup%20Setup%203.0.0.0.exe'
        try { Invoke-WebRequest -UseBasicParsing -Uri $officialUrl -OutFile $verifiedInstaller -TimeoutSec 45 }
        catch { throw ('从 MLogics 官网下载原版失败。请检查网络，或在安装向导中选择已下载的官方原包。' + [Environment]::NewLine + $_.Exception.Message) }
    }
    if ((Get-FileHash -LiteralPath $verifiedInstaller -Algorithm SHA256).Hash -ne $expectedHash) {
        throw '原版安装包的 SHA-256 不匹配。请从 MLogics 官网取得 S7 Backup Setup 3.0.0.0.exe。'
    }

    $raw = Join-Path $scratch 'original'
    & (Join-Path $PSScriptRoot '7z.exe') x -tNSIS $verifiedInstaller "-o$raw" -y | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "无法解开 MLogics 原版安装包。7-Zip 退出码 $LASTEXITCODE。" }
    $application = Join-Path $scratch 'application'
    [void][IO.Directory]::CreateDirectory($application)
    Get-ChildItem -LiteralPath $raw -Force |
        Where-Object { $_.Name -notin '$PLUGINSDIR','Uninstall.exe' } |
        Copy-Item -Destination $application -Recurse -Force

    $helper = Join-Path $application 'S7BackupLocalization.dll'
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'S7BackupLocalization.dll') -Destination $helper
    & (Join-Path $PSScriptRoot 'Patch.exe') $raw $application $helper (Join-Path $PSScriptRoot 'runtime-translations.tsv') (Join-Path $PSScriptRoot 'runtime-scoped.tsv') | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "应用简体中文补丁失败。退出码 $LASTEXITCODE。" }

    $culture = Join-Path $application 'zh-CN'
    [void][IO.Directory]::CreateDirectory($culture)
    foreach ($name in 'S7 Backup.resources.dll','MLogics.Forms.resources.dll') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $culture
    }
    foreach ($name in 'S7Backup Launcher.exe','THIRD_PARTY.md','使用说明.md') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $application
    }
    $notices = Join-Path $application 'Documentation\第三方许可证'
    [void][IO.Directory]::CreateDirectory($notices)
    foreach ($name in '7zip-License.txt','7zip-Copying.txt','Mono.Cecil-LICENSE.txt') {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination $notices
    }
    foreach ($appName in 'S7Backup1500','S7Backup1500Cmd') {
        $path = Join-Path $application "$appName.runtimeconfig.json"
        $config = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
        $config.runtimeOptions | Add-Member -MemberType NoteProperty -Name rollForward -Value 'Major' -Force
        [IO.File]::WriteAllText($path, ($config | ConvertTo-Json -Depth 8), $utf8)
    }
    $destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
    [IO.Directory]::Move($application, $destination)
}
catch {
    [IO.File]::WriteAllText($bootstrapError, $_.Exception.Message, $utf8)
    exit 1
}
finally {
    if ([IO.Directory]::Exists($scratch) -and
        [IO.Path]::GetDirectoryName($scratch) -eq $PSScriptRoot -and
        -not ((Get-Item -LiteralPath $scratch).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        Remove-Item -LiteralPath $scratch -Recurse -Force -ErrorAction SilentlyContinue
    }
}
