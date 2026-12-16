[CmdletBinding()]
param(
    [string]$BuildDirectory,
    [string]$ReleaseDirectory = (Join-Path $PSScriptRoot 'artifacts/releases'),
    [string]$BootstrapAssetsDirectory
)

$ErrorActionPreference = 'Stop'

if (-not $IsWindows) {
    throw '请在 Windows 上使用 PowerShell 7 运行便携版构建。'
}

$version = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'VERSION')).Trim()
$productName = "S7Backup-$version"
if (-not $BuildDirectory) { $BuildDirectory = Join-Path $PSScriptRoot "artifacts/build/$productName" }
$portableName = if ($BootstrapAssetsDirectory) { "$productName-WebPortable.exe" } else { "$productName-Portable.exe" }
$buildLauncher = Join-Path $PSScriptRoot 'launcher\Build-Launcher.ps1'
$sourceDirectory = if ($BootstrapAssetsDirectory) { $BootstrapAssetsDirectory } else { $BuildDirectory }
$buildPath = (Get-Item -LiteralPath $sourceDirectory).FullName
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

    if ($BootstrapAssetsDirectory) {
        $assets = @(
            'Prepare-OfficialPayload.ps1', 'Patch.exe', 'Mono.Cecil.dll', 'Mono.Cecil.Rocks.dll',
            'S7BackupLocalization.dll', 'S7 Backup.resources.dll', 'MLogics.Forms.resources.dll',
            'runtime-translations.tsv', 'runtime-scoped.tsv', 'S7Backup Launcher.exe', '7z.exe',
            '7z.dll', '7zip-License.txt', '7zip-Copying.txt', 'Mono.Cecil-LICENSE.txt', 'THIRD_PARTY.md', '使用说明.md'
        )
        $bootstrapZip = Join-Path $staging 'BootstrapAssets.zip'
        $zip = [IO.Compression.ZipFile]::Open($bootstrapZip, 'Create')
        try {
            foreach ($name in $assets) {
                $asset = Get-Item -LiteralPath (Join-Path $buildPath $name) -Force
                if ($asset -isnot [IO.FileInfo] -or $asset.Length -eq 0 -or
                    ($asset.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                    throw "便携启动包的构建文件无效 $name"
                }
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $asset.FullName, "$productName/$name")
            }
        }
        finally { $zip.Dispose() }
        & $buildLauncher -OutputPath $stagedExe -IconPath (Join-Path $buildPath 'S7 Backup.ico') -PortableArchive $bootstrapZip -WebPortable
    } else {
        $nativeIcon = Join-Path $buildPath 'Resources\S7 Backup.ico'
        $archive = & (Join-Path $PSScriptRoot 'Publish-S7Backup.ps1') -BuildDirectory $buildPath -ReleaseDirectory $staging
        & $buildLauncher -OutputPath $stagedExe -IconPath $nativeIcon -PortableArchive $archive.Archive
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
