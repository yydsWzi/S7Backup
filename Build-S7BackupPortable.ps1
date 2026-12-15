[CmdletBinding()]
param(
    [string]$BuildDirectory = (Join-Path $PSScriptRoot 'artifacts/build/S7Backup-3.0.0.0-zh-CN'),
    [string]$ReleaseDirectory = (Join-Path $PSScriptRoot 'artifacts/releases')
)

$ErrorActionPreference = 'Stop'

if (-not $IsWindows) {
    throw '请在 Windows 上使用 PowerShell 7 运行便携版构建。'
}

$frameworkDirectory = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$compiler = Join-Path $frameworkDirectory 'csc.exe'
$compressionLibrary = Join-Path $frameworkDirectory 'System.IO.Compression.dll'
if (-not (Test-Path -LiteralPath $compiler -PathType Leaf) -or
    -not (Test-Path -LiteralPath $compressionLibrary -PathType Leaf)) {
    throw '缺少 Windows .NET Framework 编译器或压缩库。'
}

$productName = 'S7Backup-3.0.0.0-zh-CN'
$portableName = "$productName-Portable.exe"
$portableSource = Join-Path $PSScriptRoot 'portable\PortableLauncher.cs'
$buildPath = (Get-Item -LiteralPath $BuildDirectory).FullName
$releasePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReleaseDirectory)
$buildPrefix = $buildPath.TrimEnd('\','/') + '\'
$releasePrefix = $releasePath.TrimEnd('\','/') + '\'
if ($releasePrefix.StartsWith($buildPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw '发布目录必须位于构建目录之外。'
}
[IO.Directory]::CreateDirectory($releasePath) | Out-Null
$stagingName = '.portable-build-' + [Guid]::NewGuid().ToString('N')
$staging = [IO.Directory]::CreateDirectory((Join-Path $releasePath $stagingName)).FullName

$portablePath = Join-Path $releasePath $portableName
$checksumPath = "$portablePath.sha256"
$stagedExe = Join-Path $staging $portableName
$stagedChecksum = "$stagedExe.sha256"
$previousExe = Join-Path $staging 'previous.exe'
$previousChecksum = Join-Path $staging 'previous.sha256'
$discardExe = Join-Path $staging 'discard.exe'
$keepStaging = $false
$publicationLock = $null

try {
    try {
        $publicationLock = [IO.FileStream]::new((Join-Path $releasePath ".$portableName.lock"),
            [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None,
            4096, [IO.FileOptions]::DeleteOnClose)
    }
    catch [IO.IOException] {
        throw "便携版发布目录正被另一个进程使用。$($_.Exception.Message)"
    }

    $archive = & (Join-Path $PSScriptRoot 'Publish-S7Backup.ps1') -BuildDirectory $buildPath -ReleaseDirectory $staging
    $compilerArguments = @(
        '/nologo', '/target:winexe', '/optimize+', '/platform:anycpu',
        '/reference:System.Windows.Forms.dll', "/reference:$compressionLibrary",
        "/resource:$($archive.Archive),AppPayload.zip", "/out:$stagedExe", $portableSource
    )
    & $compiler @compilerArguments
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $stagedExe -PathType Leaf)) {
        throw "便携版启动器编译失败，退出码 $LASTEXITCODE。"
    }

    $hash = (Get-FileHash -LiteralPath $stagedExe -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText($stagedChecksum, "$hash  $portableName" + [Environment]::NewLine, [Text.Encoding]::ASCII)

    $hadPreviousExe = [IO.File]::Exists($portablePath)
    if ($hadPreviousExe) {
        [IO.File]::Replace($stagedExe, $portablePath, $previousExe)
    } else {
        [IO.File]::Move($stagedExe, $portablePath)
    }

    try {
        if ([IO.File]::Exists($checksumPath)) {
            [IO.File]::Replace($stagedChecksum, $checksumPath, $previousChecksum)
        } else {
            [IO.File]::Move($stagedChecksum, $checksumPath)
        }
    }
    catch {
        $publishError = $_
        try {
            if ($hadPreviousExe) {
                [IO.File]::Replace($previousExe, $portablePath, $discardExe)
            } else {
                [IO.File]::Delete($portablePath)
            }
        }
        catch {
            $keepStaging = $true
            throw "发布校验文件失败，且无法恢复先前的便携版。请检查 $staging。$publishError"
        }
        throw $publishError
    }

    [pscustomobject]@{
        Portable = $portablePath
        Checksum = $checksumPath
        SHA256   = $hash
    }
}
finally {
    try {
        if (-not $keepStaging -and [IO.Directory]::Exists($staging)) {
            $stagingItem = Get-Item -LiteralPath $staging -Force
            if ($stagingItem.Parent.FullName -eq (Get-Item -LiteralPath $releasePath).FullName -and
                $stagingItem.Name -eq $stagingName -and
                -not ($stagingItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                [IO.Directory]::Delete($staging, $true)
            }
        }
    }
    finally {
        if ($null -ne $publicationLock) { $publicationLock.Dispose() }
    }
}
