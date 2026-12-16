[CmdletBinding()]
param(
    [Alias('BuildPath')]
    [ValidateNotNullOrEmpty()]
    [string]$BuildDirectory,

    [Alias('OutputDirectory')]
    [ValidateNotNullOrEmpty()]
    [string]$ReleaseDirectory = (Join-Path $PSScriptRoot 'artifacts/releases')
)

$ErrorActionPreference = 'Stop'
$version = (Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'VERSION')).Trim()
$productName = "S7Backup-$version"
if (-not $BuildDirectory) { $BuildDirectory = Join-Path $PSScriptRoot "artifacts/build/$productName" }
$zipName = "$productName.zip"
$requiredFiles = @(
    'S7Backup Launcher.exe'
    'S7 Backup.exe'
    'S7BackupCmd.exe'
    'S7Backup1500.exe'
    'S7Backup1500.dll'
    'S7Backup1500.runtimeconfig.json'
    'S7Backup1500Cmd.exe'
    'S7Backup1500Cmd.dll'
    'S7Backup1500Cmd.runtimeconfig.json'
    'S7BackupLocalization.dll'
    '使用说明.md'
    'THIRD_PARTY.md'
    'DotNetSiemensPLCToolBoxLibrary.dll'
    'libnodave_jfkmod.dll'
    'libnodave_jfkmod64.dll'
    'Microsoft.Extensions.DependencyInjection.Abstractions.dll'
    'Microsoft.Extensions.Logging.Abstractions.dll'
    'MimeMapping.dll'
    'MLogics.Commons.dll'
    'MLogics.Forms.dll'
    'MLogics.S7Backup.dll'
    'MLogics.S7Backup1500.dll'
    'Newtonsoft.Json.dll'
    'Polenter.SharpSerializer.dll'
    'Siemens.Simatic.S7.Webserver.API.dll'
    'System.Diagnostics.DiagnosticSource.dll'
    'zh-CN/MLogics.Forms.resources.dll'
    'zh-CN/S7 Backup.resources.dll'
)

$build = Get-Item -LiteralPath $BuildDirectory
if ($build -isnot [System.IO.DirectoryInfo]) {
    throw "Build input must be a directory: $BuildDirectory"
}
if ($build.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
    throw "Build input is a directory link: $($build.FullName)"
}
$buildPrefix = $build.FullName.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
$releasePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($ReleaseDirectory)
$releasePrefix = $releasePath.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
if ($releasePrefix.StartsWith($buildPrefix, [StringComparison]::OrdinalIgnoreCase)) {
    throw 'The release directory must be outside the build directory.'
}

$items = @(Get-ChildItem -LiteralPath $build.FullName -Recurse -Force |
    Sort-Object FullName)
$linkedItem = $items | Where-Object { $_.Attributes -band [System.IO.FileAttributes]::ReparsePoint } |
    Select-Object -First 1
if ($linkedItem) {
    throw "Build contains a file or directory link: $($linkedItem.FullName)"
}
$missingFiles = foreach ($relativePath in $requiredFiles) {
    $file = Get-Item -LiteralPath (Join-Path $build.FullName $relativePath) -ErrorAction SilentlyContinue
    if ($file -isnot [System.IO.FileInfo] -or $file.Length -eq 0) {
        $relativePath
    }
}
if ($missingFiles) {
    throw ('Build is incomplete. Missing or empty files: ' + ($missingFiles -join ', '))
}

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Directory]::CreateDirectory($releasePath) | Out-Null
$lockPath = Join-Path $releasePath ".$productName.publish.lock"
$publicationLock = [IO.FileStream]::new($lockPath, [IO.FileMode]::OpenOrCreate,
    [IO.FileAccess]::ReadWrite, [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)

$zipPath = Join-Path $releasePath $zipName
$checksumPath = "$zipPath.sha256"
$temporaryPrefix = Join-Path $releasePath ('.' + $productName + '-' + [Guid]::NewGuid().ToString('N'))
$temporaryZip = "$temporaryPrefix.zip.tmp"
$temporaryChecksum = "$temporaryPrefix.sha256.tmp"
$previousZip = "$temporaryPrefix.zip.previous"
$previousChecksum = "$temporaryPrefix.sha256.previous"
$rejectedZip = "$temporaryPrefix.zip.rejected"
$keepPreviousZip = $false

try {
    $archive = [IO.Compression.ZipFile]::Open($temporaryZip, [IO.Compression.ZipArchiveMode]::Create)
    try {
        $rootEntry = $archive.CreateEntry("$productName/")
        $rootEntry.LastWriteTime = [DateTimeOffset]::new(1980, 1, 1, 0, 0, 0, [TimeSpan]::Zero)
        foreach ($item in $items) {
            $relativePath = $item.FullName.Substring($buildPrefix.Length).Replace('\', '/')
            $entryPath = "$productName/$relativePath"
            if ($item.PSIsContainer) {
                $directoryEntry = $archive.CreateEntry("$entryPath/")
                $directoryEntry.LastWriteTime = $rootEntry.LastWriteTime
            } else {
                [IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                    $archive, $item.FullName, $entryPath, [IO.Compression.CompressionLevel]::Optimal
                ) | Out-Null
            }
        }
    } finally {
        $archive.Dispose()
    }

    $archive = [IO.Compression.ZipFile]::OpenRead($temporaryZip)
    try {
        if ($archive.Entries.Count -ne ($items.Count + 1)) {
            throw 'The number of archived entries does not match the build.'
        }
        foreach ($relativePath in $requiredFiles) {
            $entry = $archive.GetEntry("$productName/$relativePath")
            if ($null -eq $entry -or $entry.Length -eq 0) {
                throw "Archive verification failed for $relativePath."
            }
        }
    } finally {
        $archive.Dispose()
    }

    $hash = (Get-FileHash -LiteralPath $temporaryZip -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText($temporaryChecksum, "$hash  $zipName" + [Environment]::NewLine, [Text.Encoding]::ASCII)
    $hadZip = [IO.File]::Exists($zipPath)
    if ($hadZip) {
        [IO.File]::Replace($temporaryZip, $zipPath, $previousZip)
    } else {
        [IO.File]::Move($temporaryZip, $zipPath)
    }
    try {
        if ([IO.File]::Exists($checksumPath)) {
            [IO.File]::Replace($temporaryChecksum, $checksumPath, $previousChecksum)
        } else {
            [IO.File]::Move($temporaryChecksum, $checksumPath)
        }
    } catch {
        $checksumError = $_
        try {
            if ($hadZip) {
                [IO.File]::Replace($previousZip, $zipPath, $rejectedZip)
            } else {
                [IO.File]::Delete($zipPath)
            }
        } catch {
            $keepPreviousZip = $true
            throw "Could not publish the checksum or restore the previous ZIP. Previous ZIP backup, if present: $previousZip. $checksumError"
        }
        throw $checksumError
    }

    [PSCustomObject]@{
        Archive  = $zipPath
        Checksum = $checksumPath
        SHA256   = $hash
    }
} finally {
    try {
        foreach ($temporaryPath in $temporaryZip, $temporaryChecksum, $previousChecksum, $rejectedZip) {
            [IO.File]::Delete($temporaryPath)
        }
        if (-not $keepPreviousZip) {
            [IO.File]::Delete($previousZip)
        }
    } finally {
        $publicationLock.Dispose()
    }
}
