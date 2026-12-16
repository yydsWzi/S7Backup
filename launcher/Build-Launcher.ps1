#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$OutputPath,

    [Parameter(Mandatory)]
    [string]$IconPath,

    [string]$PortableArchive,

    [switch]$WebPortable
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw '请在 Windows 上编译 S7 Backup 启动器。' }
$frameworkDirectory = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$compiler = Join-Path $frameworkDirectory 'csc.exe'
if (-not (Test-Path -LiteralPath $compiler -PathType Leaf)) {
    throw '缺少 Windows .NET Framework 编译器。'
}

$outputFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$iconFile = Get-Item -LiteralPath $IconPath
if ($iconFile -isnot [IO.FileInfo] -or $iconFile.Extension -ine '.ico') {
    throw '启动器图标必须是 ICO 文件。'
}
$projectRoot = Split-Path -Parent $PSScriptRoot
$version = (Get-Content -Raw -LiteralPath (Join-Path $projectRoot 'VERSION')).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+\.\d+$') { throw "无效的发行版本号 $version。" }
$outputDirectory = [IO.Path]::GetDirectoryName($outputFile)
[void][IO.Directory]::CreateDirectory($outputDirectory)
$versionSource = Join-Path $outputDirectory ('LauncherVersion-' + [Guid]::NewGuid().ToString('N') + '.cs')
$compilerArguments = @(
    '/nologo', '/target:winexe', '/optimize+', '/platform:anycpu', '/codepage:65001',
    '/reference:System.Windows.Forms.dll', '/reference:System.Drawing.dll',
    "/win32icon:$($iconFile.FullName)",
    "/out:$outputFile",
    $versionSource,
    (Join-Path $PSScriptRoot 'Launcher.cs'),
    (Join-Path $PSScriptRoot 'DesktopRuntime.cs')
)
if ($PortableArchive) {
    $archive = Get-Item -LiteralPath $PortableArchive
    if ($archive -isnot [IO.FileInfo] -or $archive.Length -eq 0) { throw '便携版应用包为空。' }
    $compressionLibrary = Join-Path $frameworkDirectory 'System.IO.Compression.dll'
    $compilerArguments += @(
        '/define:PORTABLE',
        "/reference:$compressionLibrary",
        "/resource:$($archive.FullName),AppPayload.zip",
        (Join-Path (Split-Path -Parent $PSScriptRoot) 'portable\PortableLauncher.cs')
    )
    if ($WebPortable) {
        $compilerArguments += @(
            '/define:WEBPORTABLE',
            (Join-Path (Split-Path -Parent $PSScriptRoot) 'portable\WebPortablePayload.cs')
        )
    }
}

try {
    @"
using System.Reflection;

[assembly: AssemblyVersion("$version")]
[assembly: AssemblyFileVersion("$version")]
[assembly: AssemblyInformationalVersion("$version")]

internal static class LauncherRelease
{
    internal const string PayloadPrefix = "S7Backup-$version/";
}
"@ | Set-Content -LiteralPath $versionSource -Encoding utf8
    & $compiler @compilerArguments
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $outputFile -PathType Leaf)) {
        throw "S7 Backup 启动器编译失败，退出码 $LASTEXITCODE。"
    }
}
finally {
    [IO.File]::Delete($versionSource)
}
