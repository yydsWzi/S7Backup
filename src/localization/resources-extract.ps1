param(
    [Parameter(Mandatory = $true)] [string] $Payload,
    [Parameter(Mandatory = $true)] [string] $OutputDirectory
)

$ErrorActionPreference = 'Stop'
$payloadPath = (Resolve-Path -LiteralPath $Payload).Path
foreach ($name in 'S7 Backup.exe', 'S7Backup1500.dll', 'S7BackupCmd.exe',
        'S7Backup1500Cmd.dll', 'MLogics.Forms.dll', 'MLogics.Commons.dll',
        'MLogics.S7Backup.dll', 'MLogics.S7Backup1500.dll',
        'DotNetSiemensPLCToolBoxLibrary.dll') {
    $assemblyPath = Join-Path $payloadPath $name
    if (-not (Test-Path -LiteralPath $assemblyPath)) { continue }
    $assembly = [Reflection.Assembly]::ReflectionOnlyLoadFrom($assemblyPath)
    foreach ($resourceName in $assembly.GetManifestResourceNames()) {
        if (-not $resourceName.EndsWith('.resources')) { continue }
        $resourceDirectory = Join-Path $OutputDirectory $name
        New-Item -ItemType Directory -Force -Path $resourceDirectory | Out-Null
        $resource = $assembly.GetManifestResourceStream($resourceName)
        $outputPath = Join-Path $resourceDirectory $resourceName
        $file = [IO.File]::Create($outputPath)
        try { $resource.CopyTo($file) }
        finally { $file.Dispose(); $resource.Dispose() }
    }
}
