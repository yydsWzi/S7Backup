[CmdletBinding()]
param(
    [string]$InstallerPath = (Join-Path $PSScriptRoot 'vendor\MLogics\S7 Backup Setup 3.0.0.0.exe'),
    [string]$RuntimeInstallerPath,
    [switch]$Offline,
    [switch]$SkipTests
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$installerHash = '216F5F31B8CCF94F9072D2886CCDCEA7EA53F0D43913ED89F0AEF502DBEE5AEB'
$version = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'VERSION')).Trim()
$outputName = "S7Backup-$version"
$runtimeInstallerName = 'windowsdesktop-runtime-6.0.36-win-x64.exe'
$runtimeInstallerHash = '0D20DEBB26FC8B2BC84F25FBD9D4596A6364AF8517EBF012E8B871127B798941'

function Assert-S7BackupHash {
    param([string]$Path, [string]$ExpectedHash)

    $actualHash = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
    if ($actualHash -ne $ExpectedHash) {
        throw "SHA-256 校验失败 $Path（应为 $ExpectedHash，实际为 $actualHash）。"
    }
}

function Get-S7BackupDependency {
    param([string]$Name, [string]$Uri, [string]$ExpectedHash)

    $cachedFile = Join-Path $downloadsDirectory $Name
    if (Test-Path -LiteralPath $cachedFile -PathType Leaf) {
        try {
            Assert-S7BackupHash $cachedFile $ExpectedHash
            return $cachedFile
        }
        catch {
            if ($Offline) { throw }
            Write-Warning "缓存校验失败，将重新下载 $Name。"
        }
    }
    if ($Offline) {
        throw "离线缓存缺少 $cachedFile。请先联网执行一次构建，或将依赖放入缓存目录。"
    }

    $temporaryDownload = Join-Path $workDirectory $Name
    Write-Host "正在下载 $Name"
    Invoke-WebRequest -Uri $Uri -OutFile $temporaryDownload -TimeoutSec 180
    Assert-S7BackupHash $temporaryDownload $ExpectedHash
    [IO.File]::Move($temporaryDownload, $cachedFile, $true)
    return $cachedFile
}

function Get-S7BackupNuGetDependency {
    param([string]$Id, [string]$Version, [string]$ExpectedHash)

    $idLower = $Id.ToLowerInvariant()
    $fileName = "$idLower.$Version.nupkg"
    $uri = "https://api.nuget.org/v3-flatcontainer/$idLower/$Version/$fileName"
    Get-S7BackupDependency $fileName $uri $ExpectedHash
}

function Invoke-S7BackupProgram {
    param([string]$FilePath, [string[]]$Arguments)

    & $FilePath @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "构建命令失败 $FilePath（退出码 $LASTEXITCODE）。"
    }
}

function Assert-S7BackupDirectChild {
    param([string]$Path, [string]$Parent)

    $resolvedParent = Get-Item -LiteralPath $Parent -Force
    $resolvedPath = Get-Item -LiteralPath $Path -Force
    if (-not $resolvedPath.PSIsContainer -or
        $resolvedPath.Parent.FullName -ne $resolvedParent.FullName -or
        ($resolvedParent.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
        ($resolvedPath.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "无法验证构建目录的位置 $Path。"
    }
}

function Remove-S7BackupBuildDirectory {
    param([string]$Path, [string]$Parent)

    if ((Test-Path -LiteralPath $Path) -or (Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue)) {
        Assert-S7BackupDirectChild $Path $Parent
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
}

if ($PSVersionTable.PSVersion.Major -lt 7 -or -not $IsWindows) {
    throw '请在 Windows 上使用 PowerShell 7（pwsh）运行此脚本。'
}
$python = Get-Command python -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $python) { throw '请安装 Python 3.9 或更高版本，并确保可调用 python 命令。' }
& $python.Source -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)'
if ($LASTEXITCODE -ne 0) { throw '构建需要 Python 3.9 或更高版本。' }
$dotnet = Get-Command dotnet -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $dotnet -or -not ((& $dotnet.Source --list-runtimes) -match '^Microsoft\.NETCore\.App 8\.')) {
    throw '请安装 .NET 8 Runtime，并确保可调用 dotnet 命令。'
}
$legacyCompiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $legacyCompiler -PathType Leaf)) {
    throw "缺少 .NET Framework 编译器 $legacyCompiler。"
}

$installer = Get-Item -LiteralPath $InstallerPath
if ($installer.PSIsContainer) { throw '请输入原版安装包的文件路径。' }
Assert-S7BackupHash $installer.FullName $installerHash
$runtimeInstaller = $null
if (-not $PSBoundParameters.ContainsKey('RuntimeInstallerPath')) {
    $defaultRuntimeInstaller = Join-Path $PSScriptRoot $runtimeInstallerName
    if (Test-Path -LiteralPath $defaultRuntimeInstaller -PathType Leaf) {
        $RuntimeInstallerPath = $defaultRuntimeInstaller
    }
}
if ($RuntimeInstallerPath) {
    $runtimeInstaller = Get-Item -LiteralPath $RuntimeInstallerPath
    if ($runtimeInstaller -isnot [IO.FileInfo]) { throw '请选择 .NET Windows Desktop Runtime 安装文件。' }
    Assert-S7BackupHash $runtimeInstaller.FullName $runtimeInstallerHash
}

$cacheDirectory = Join-Path $PSScriptRoot '.cache'
$downloadsDirectory = Join-Path $cacheDirectory 'downloads'
$artifactsDirectory = Join-Path $PSScriptRoot 'artifacts'
$buildDirectory = Join-Path $artifactsDirectory 'build'
$sourcesDirectory = Join-Path $PSScriptRoot 'src\localization'
$distributionDocs = Join-Path $PSScriptRoot 'docs\distribution'
New-Item -ItemType Directory -Force -Path $cacheDirectory, $downloadsDirectory, $artifactsDirectory, $buildDirectory | Out-Null
Assert-S7BackupDirectChild $cacheDirectory $PSScriptRoot
Assert-S7BackupDirectChild $downloadsDirectory $cacheDirectory
Assert-S7BackupDirectChild $artifactsDirectory $PSScriptRoot
Assert-S7BackupDirectChild $buildDirectory $artifactsDirectory

$buildId = [Guid]::NewGuid().ToString('N')
$workDirectory = Join-Path $cacheDirectory "build-$buildId"
$originalPayload = Join-Path $workDirectory 'original'
$stagingDirectory = Join-Path $workDirectory 'application'
$supportDirectory = Join-Path $workDirectory 'tools'
$outputDirectory = Join-Path $buildDirectory $outputName
$previousOutput = Join-Path $buildDirectory ".$outputName-previous-$buildId"

try {
    $buildLock = [IO.File]::Open((Join-Path $cacheDirectory 'build.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
}
catch [IO.IOException] {
    throw "无法获取构建锁 .cache\build.lock。请检查是否有其他构建进程正在运行。$($_.Exception.Message)"
}

try {
    New-Item -ItemType Directory -Path $originalPayload, $stagingDirectory, $supportDirectory | Out-Null

    $sevenZipCli = Get-S7BackupNuGetDependency '7-Zip.CommandLine' '25.1.0' 'FF4901E41CECF902C2D49B06CC836A2CB170D09AB934DC9E5D2FC5BFED7878A9'
    $sevenZipSetup = Get-S7BackupDependency '7z2501-x64.exe' 'https://www.7-zip.org/a/7z2501-x64.exe' '78AFA2A1C773CAF3CF7EDF62F857D2A8A5DA55FB0FFF5DA416074C0D28B2B55F'
    $roslynPackage = Get-S7BackupNuGetDependency 'Microsoft.Net.Compilers.Toolset' '4.11.0' 'DB165C75F0D0386D078D01448F96C93F8222320633E4FE828F5D1BF8C99B7D6F'
    $dotnetRefPackage = Get-S7BackupNuGetDependency 'Microsoft.NETCore.App.Ref' '8.0.7' 'AB7E587B4C3962A5F5D8938C5DE017A7B71EE27BD9425BF42B818DEA1482CF98'
    $frameworkRefPackage = Get-S7BackupNuGetDependency 'Microsoft.NETFramework.ReferenceAssemblies.net461' '1.0.3' 'BD52289E5FB8765090BB189B399A06477A350C0863018A455B5E5D9E45298CC9'
    $cecilPackage = Get-S7BackupNuGetDependency 'Mono.Cecil' '0.11.6' 'D2A23832AAA948BA9A01ACC42B5726E34C5F995958F1B30D45C0E7C70B3A72D5'

    $sevenZipCliDirectory = Join-Path $supportDirectory '7za'
    $roslynDirectory = Join-Path $supportDirectory 'compiler'
    $dotnetRefDirectory = Join-Path $supportDirectory 'net8-ref'
    $frameworkRefDirectory = Join-Path $supportDirectory 'net461-ref'
    $cecilDirectory = Join-Path $supportDirectory 'cecil'
    foreach ($package in @(
        @{ Path = $sevenZipCli; Destination = $sevenZipCliDirectory }
        @{ Path = $roslynPackage; Destination = $roslynDirectory }
        @{ Path = $dotnetRefPackage; Destination = $dotnetRefDirectory }
        @{ Path = $frameworkRefPackage; Destination = $frameworkRefDirectory }
        @{ Path = $cecilPackage; Destination = $cecilDirectory }
    )) {
        [IO.Compression.ZipFile]::ExtractToDirectory($package.Path, $package.Destination)
    }

    $sevenZipCliExe = Join-Path $sevenZipCliDirectory 'tools\x64\7za.exe'
    $sevenZipDirectory = Join-Path $supportDirectory '7zip'
    Invoke-S7BackupProgram $sevenZipCliExe @('x', $sevenZipSetup, '7z.exe', '7z.dll', "-o$sevenZipDirectory", '-y')

    Write-Host '正在解包原版 S7 Backup 3.0.0.0 安装包'
    $sevenZipExe = Join-Path $sevenZipDirectory '7z.exe'
    Invoke-S7BackupProgram $sevenZipExe @('x', '-tNSIS', $installer.FullName, "-o$originalPayload", '-y')
    Get-ChildItem -LiteralPath $originalPayload -Force |
        Where-Object { $_.Name -notin '$PLUGINSDIR', 'Uninstall.exe' } |
        Copy-Item -Destination $stagingDirectory -Recurse -Force

    Write-Host '正在生成简体中文资源并应用诊断补丁'
    $savedTemp = [Environment]::GetEnvironmentVariable('TEMP', 'Process')
    $savedTmp = [Environment]::GetEnvironmentVariable('TMP', 'Process')
    try {
        [Environment]::SetEnvironmentVariable('TEMP', $workDirectory, 'Process')
        [Environment]::SetEnvironmentVariable('TMP', $workDirectory, 'Process')
        $resourceScript = Join-Path $sourcesDirectory 'resources-satellites.py'
        Invoke-S7BackupProgram $python.Source @($resourceScript, $originalPayload, $stagingDirectory)
        $patchParameters = @{
            OriginalPayload = $originalPayload
            StagingDirectory = $stagingDirectory
            CompilerPath = Join-Path $roslynDirectory 'tasks\netcore\bincore\csc.dll'
            FrameworkReferences = Join-Path $frameworkRefDirectory 'build\.NETFramework\v4.6.1'
            DotNetReferences = Join-Path $dotnetRefDirectory 'ref\net8.0'
            CecilDirectory = Join-Path $cecilDirectory 'lib\netstandard2.0'
        }
        & (Join-Path $sourcesDirectory 'Build-Patch.ps1') @patchParameters
    }
    finally {
        [Environment]::SetEnvironmentVariable('TEMP', $savedTemp, 'Process')
        [Environment]::SetEnvironmentVariable('TMP', $savedTmp, 'Process')
    }

    $nativeIcon = Join-Path $stagingDirectory 'Resources\S7 Backup.ico'
    if (-not (Test-Path -LiteralPath $nativeIcon -PathType Leaf)) { throw '原版程序中缺少 S7 Backup.ico。' }
    & (Join-Path $PSScriptRoot 'launcher\Build-Launcher.ps1') -OutputPath (Join-Path $stagingDirectory 'S7Backup Launcher.exe') -IconPath $nativeIcon
    if ($runtimeInstaller) {
        $dependenciesDirectory = Join-Path $stagingDirectory 'Dependencies'
        [void][IO.Directory]::CreateDirectory($dependenciesDirectory)
        Copy-Item -LiteralPath $runtimeInstaller.FullName -Destination (Join-Path $dependenciesDirectory $runtimeInstallerName)
    }

    $stagingDocs = Join-Path $stagingDirectory 'Documentation'
    [IO.Directory]::CreateDirectory($stagingDocs) | Out-Null
    Copy-Item -LiteralPath (Join-Path $distributionDocs '使用说明.md') -Destination $stagingDirectory
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'THIRD_PARTY.md') -Destination $stagingDirectory
    Copy-Item -LiteralPath (Join-Path $distributionDocs '第三方许可证') -Destination $stagingDocs -Recurse
    foreach ($name in 'Command Line Usage.zh-CN.txt', 'S7Backup Release Notes.zh-CN.pdf') {
        $localDocumentation = Join-Path $distributionDocs "Documentation\$name"
        if (Test-Path -LiteralPath $localDocumentation -PathType Leaf) {
            Copy-Item -LiteralPath $localDocumentation -Destination $stagingDocs
        }
    }

    if (-not $SkipTests) {
        Write-Host '正在运行离线界面和异常诊断测试'
        $testSource = Join-Path $PSScriptRoot 'tests\Test-Classic.cs'
        $testExe = Join-Path $stagingDirectory 'Test-Classic.exe'
        $helperDll = Join-Path $stagingDirectory 'S7BackupLocalization.dll'
        $testCompilerArguments = @(
            '/nologo', '/target:exe', "/out:$testExe", "/reference:$helperDll",
            '/reference:System.Windows.Forms.dll', '/reference:System.Drawing.dll', $testSource
        )
        Invoke-S7BackupProgram $legacyCompiler $testCompilerArguments
        $cultureOverride = [Environment]::GetEnvironmentVariable('S7BACKUP_UI_CULTURE', 'Process')
        try {
            [Environment]::SetEnvironmentVariable('S7BACKUP_UI_CULTURE', 'zh-CN', 'Process')
            Invoke-S7BackupProgram $testExe
        }
        finally {
            [Environment]::SetEnvironmentVariable('S7BACKUP_UI_CULTURE', $cultureOverride, 'Process')
            Remove-Item -LiteralPath $testExe -Force
        }
    }

    Assert-S7BackupDirectChild $stagingDirectory $workDirectory
    $hadPreviousOutput = Test-Path -LiteralPath $outputDirectory
    if ($hadPreviousOutput) {
        Assert-S7BackupDirectChild $outputDirectory $buildDirectory
        [IO.Directory]::Move($outputDirectory, $previousOutput)
    }
    try {
        [IO.Directory]::Move($stagingDirectory, $outputDirectory)
    }
    catch {
        if ($hadPreviousOutput) { [IO.Directory]::Move($previousOutput, $outputDirectory) }
        throw
    }
    if ($hadPreviousOutput) { Remove-S7BackupBuildDirectory $previousOutput $buildDirectory }
    Write-Host "构建完成 $outputDirectory"
}
finally {
    try {
        Remove-S7BackupBuildDirectory $workDirectory $cacheDirectory
    }
    finally {
        $buildLock.Dispose()
    }
}
