#Requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()]
    [string]$BuildDirectory,

    [ValidateNotNullOrEmpty()]
    [string]$ReleaseDirectory = (Join-Path $PSScriptRoot 'artifacts/releases'),

    [ValidateNotNullOrEmpty()]
    [string]$BootstrapAssetsDirectory,

    [switch]$Offline
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw '请在 Windows 上构建安装包。' }

$version = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'VERSION')).Trim()
$productName = "S7Backup-$version"
if (-not $BuildDirectory) { $BuildDirectory = Join-Path $PSScriptRoot "artifacts/build/$productName" }
$publicBootstrap = [bool]$BootstrapAssetsDirectory
$inputPath = $BuildDirectory
$recipeName = 'S7Backup.iss'
$sourceDefine = 'PayloadDirectory'
$setupBaseName = "$productName-Setup"
$iconRelativePath = 'Resources\S7 Backup.ico'
if ($publicBootstrap) {
    $inputPath = $BootstrapAssetsDirectory
    $recipeName = 'PublicSetup.iss'
    $sourceDefine = 'BootstrapAssetsDirectory'
    $setupBaseName = "$productName-WebSetup"
    $iconRelativePath = 'S7 Backup.ico'
}
$setupName = "$setupBaseName.exe"
$build = Get-Item -LiteralPath $inputPath
if ($build -isnot [IO.DirectoryInfo] -or ($build.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "安装包输入必须是普通构建目录 $inputPath"
}

$releasePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReleaseDirectory)
$buildPrefix = $build.FullName.TrimEnd('\', '/') + '\'
if (($releasePath.TrimEnd('\', '/') + '\').StartsWith($buildPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw '安装包输出目录必须位于应用构建目录之外。'
}

$cacheDirectory = Join-Path $PSScriptRoot '.cache'
$downloadsDirectory = Join-Path $cacheDirectory 'downloads'
[void][IO.Directory]::CreateDirectory($downloadsDirectory)
[void][IO.Directory]::CreateDirectory($releasePath)

function Get-S7BackupInstallerDependency {
    param([string]$Name, [string]$Uri, [string]$Sha256)

    $cachedFile = Join-Path $downloadsDirectory $Name
    if ((Test-Path -LiteralPath $cachedFile -PathType Leaf) -and
        (Get-FileHash -LiteralPath $cachedFile -Algorithm SHA256).Hash -eq $Sha256) {
        return $cachedFile
    }
    if ($Offline) {
        throw "离线缓存未找到校验通过的 $cachedFile。请先联网构建一次。"
    }
    $incomingFile = Join-Path $workDirectory $Name
    Write-Host "正在下载 $Name"
    Invoke-WebRequest -Uri $Uri -OutFile $incomingFile -TimeoutSec 180
    if ((Get-FileHash -LiteralPath $incomingFile -Algorithm SHA256).Hash -ne $Sha256) {
        throw "依赖的 SHA-256 校验失败 $Name"
    }
    [IO.File]::Move($incomingFile, $cachedFile, $true)
    return $cachedFile
}

$id = [Guid]::NewGuid().ToString('N')
$workDirectory = Join-Path $cacheDirectory "installer-$id"
$outputWorkDirectory = Join-Path $releasePath ".installer-$id"
$incomingSetup = Join-Path $outputWorkDirectory $setupName
$incomingChecksum = "$incomingSetup.sha256"
$previousSetup = Join-Path $outputWorkDirectory 'previous.exe'
$previousChecksum = "$previousSetup.sha256"
$rejectedSetup = Join-Path $outputWorkDirectory 'rejected.exe'
$releaseSetup = Join-Path $releasePath $setupName
$releaseChecksum = "$releaseSetup.sha256"
$savedPreviousSetup = $false

$buildLock = [IO.File]::Open((Join-Path $cacheDirectory 'build.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
$outputLock = $null
try {
    $outputLockPath = Join-Path $releasePath ('.' + $setupName + '.lock')
    $outputLock = [IO.FileStream]::new($outputLockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite,
        [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
    $linkedPayloadItem = Get-ChildItem -LiteralPath $build.FullName -Recurse -Force | Where-Object {
        $_.Attributes -band [IO.FileAttributes]::ReparsePoint
    } | Select-Object -First 1
    if ($linkedPayloadItem) { throw "安装包输入目录内含链接 $($linkedPayloadItem.FullName)" }
    if ($publicBootstrap) {
        $requiredFiles = @(
            'Prepare-OfficialPayload.ps1'
            'Patch.exe'
            'Mono.Cecil.dll'
            'Mono.Cecil.Rocks.dll'
            'S7BackupLocalization.dll'
            'S7 Backup.resources.dll'
            'MLogics.Forms.resources.dll'
            'runtime-translations.tsv'
            'runtime-scoped.tsv'
            'S7Backup Launcher.exe'
            'S7 Backup.ico'
            '7z.exe'
            '7z.dll'
            '7zip-License.txt'
            '7zip-Copying.txt'
            'Mono.Cecil-LICENSE.txt'
            'THIRD_PARTY.md'
            '使用说明.md'
        )
        $unexpectedAsset = Get-ChildItem -LiteralPath $build.FullName -Force | Where-Object {
            $_ -isnot [IO.FileInfo] -or $_.Name -notin $requiredFiles
        } | Select-Object -First 1
        if ($unexpectedAsset) {
            throw "公开安装器输入包含未识别的文件或目录 $($unexpectedAsset.Name)"
        }
    }
    else {
        $requiredFiles = @(
            'S7Backup Launcher.exe'
            'S7 Backup.exe'
            'S7Backup1500.exe'
            'S7BackupCmd.exe'
            'S7Backup1500Cmd.exe'
            'S7BackupLocalization.dll'
            $iconRelativePath
            'zh-CN/S7 Backup.resources.dll'
        )
    }
    foreach ($relativePath in $requiredFiles) {
        $item = Get-Item -LiteralPath (Join-Path $build.FullName $relativePath) -ErrorAction SilentlyContinue
        if ($item -isnot [IO.FileInfo] -or $item.Length -eq 0) {
            throw "应用构建缺少必需文件或文件为空 $relativePath"
        }
    }

    $optionalRuntime = Join-Path $build.FullName 'Dependencies/windowsdesktop-runtime-6.0.36-win-x64.exe'
    if (-not $publicBootstrap -and (Test-Path -LiteralPath $optionalRuntime)) {
        $runtimeFile = Get-Item -LiteralPath $optionalRuntime
        # Microsoft's .NET 6 release metadata lists the SHA-512 for the x64 Desktop Runtime installer.
        $runtimeSha512 = '86FA63997E7E0DC6F3BF609E00880388DCF8D985C8F6417D07EBBBB1ECC957BF90214C8FF93F559A0E762B5626BA8C56C581F4D506AA4DE7555F9792C2DA254D'
        if ($runtimeFile -isnot [IO.FileInfo] -or
            (Get-FileHash -LiteralPath $runtimeFile.FullName -Algorithm SHA512).Hash -ne $runtimeSha512) {
            throw '随包的 .NET 6.0.36 Desktop Runtime 安装程序未通过 Microsoft SHA-512 校验。'
        }
    }

    [void][IO.Directory]::CreateDirectory($workDirectory)
    [void][IO.Directory]::CreateDirectory($outputWorkDirectory)
    $innoSetup = Get-S7BackupInstallerDependency 'innosetup-6.6.1.exe' `
        'https://github.com/jrsoftware/issrc/releases/download/is-6_6_1/innosetup-6.6.1.exe' `
        'D243CE440C02705530699554FB9612B9B2BD7A2A90629CDB7F41E66F5FAEB91F'
    $chineseMessages = Get-S7BackupInstallerDependency 'innosetup-6.6.1-ChineseSimplified.isl' `
        'https://raw.githubusercontent.com/jrsoftware/issrc/is-6_6_1/Files/Languages/Unofficial/ChineseSimplified.isl' `
        '7D544B9BB1D142CFA11F2E5D3CC8ABE2E55F8E066C5124E3772675AA236E1278'

    $toolDirectory = Join-Path $workDirectory 'inno'
    $toolLog = Join-Path $workDirectory 'inno-install.log'
    $toolArguments = @(
        '/PORTABLE=1', '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOICONS', '/SP-'
        "/DIR=`"$toolDirectory`"", "/LOG=`"$toolLog`""
    )
    $toolProcess = Start-Process -FilePath $innoSetup -ArgumentList $toolArguments -WindowStyle Hidden -Wait -PassThru
    $compiler = Join-Path $toolDirectory 'ISCC.exe'
    if ($toolProcess.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $compiler -PathType Leaf)) {
        if (Test-Path -LiteralPath $toolLog) { Get-Content -LiteralPath $toolLog -Tail 15 | Write-Host }
        throw "无法准备 Inno Setup 6.6.1 编译器，退出码 $($toolProcess.ExitCode)。"
    }

    $recipe = Join-Path $PSScriptRoot "installer/$recipeName"
    $iconFile = Join-Path $build.FullName $iconRelativePath
    & $compiler '/Qp' "/O$outputWorkDirectory" "/D$sourceDefine=$($build.FullName)" `
        "/DChineseMessagesFile=$chineseMessages" "/DSetupIcon=$iconFile" `
        "/DProductVersion=$version" "/DSetupName=$setupBaseName" $recipe
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $incomingSetup -PathType Leaf)) {
        throw "安装包编译失败，退出码 $LASTEXITCODE。"
    }
    $hash = (Get-FileHash -LiteralPath $incomingSetup -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText($incomingChecksum, "$hash  $setupName" + [Environment]::NewLine, [Text.Encoding]::ASCII)

    $hadPrevious = [IO.File]::Exists($releaseSetup)
    if ($hadPrevious) { [IO.File]::Replace($incomingSetup, $releaseSetup, $previousSetup) }
    else { [IO.File]::Move($incomingSetup, $releaseSetup) }
    try {
        if ([IO.File]::Exists($releaseChecksum)) {
            [IO.File]::Replace($incomingChecksum, $releaseChecksum, $previousChecksum)
        } else {
            [IO.File]::Move($incomingChecksum, $releaseChecksum)
        }
    }
    catch {
        try {
            if ($hadPrevious) { [IO.File]::Replace($previousSetup, $releaseSetup, $rejectedSetup) }
            else { [IO.File]::Delete($releaseSetup) }
        }
        catch {
            $savedPreviousSetup = $true
            throw "无法写入校验文件或还原安装包。上一个安装包若存在，可在 $previousSetup 找到。"
        }
        throw
    }

    [pscustomobject]@{ Installer = $releaseSetup; Checksum = $releaseChecksum; SHA256 = $hash }
}
finally {
    try {
        $cleanup = @(@{ Path = $workDirectory; Parent = $cacheDirectory })
        if (-not $savedPreviousSetup) {
            $cleanup += @{ Path = $outputWorkDirectory; Parent = $releasePath }
        }
        foreach ($directory in $cleanup) {
            $item = Get-Item -LiteralPath $directory.Path -Force -ErrorAction SilentlyContinue
            $parent = Get-Item -LiteralPath $directory.Parent -Force
            if ($item -is [IO.DirectoryInfo] -and $item.Parent.FullName -eq $parent.FullName -and
                -not (($item.Attributes -bor $parent.Attributes) -band [IO.FileAttributes]::ReparsePoint)) {
                [IO.Directory]::Delete($item.FullName, $true)
            }
        }
    }
    finally {
        if ($outputLock) { $outputLock.Dispose() }
        $buildLock.Dispose()
    }
}
