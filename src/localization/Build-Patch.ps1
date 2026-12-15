param(
    [Parameter(Mandatory)][string]$OriginalPayload,
    [Parameter(Mandatory)][string]$StagingDirectory,
    [Parameter(Mandatory)][string]$CompilerPath,
    [Parameter(Mandatory)][string]$FrameworkReferences,
    [Parameter(Mandatory)][string]$DotNetReferences,
    [Parameter(Mandatory)][string]$CecilDirectory
)

$ErrorActionPreference = 'Stop'
$scratchDirectory = Join-Path ([IO.Path]::GetTempPath()) ('S7Backup-zh-CN-build-' + $PID)
New-Item -ItemType Directory -Force -Path $scratchDirectory,$StagingDirectory | Out-Null
$translationFile = Join-Path $PSScriptRoot 'runtime-translations.tsv'
$flagFile = Join-Path $PSScriptRoot 'flag-cn.png'
$resourceArgument = @("-resource:$flagFile,flag-cn.png")
if (Test-Path -LiteralPath $translationFile) {
    $resourceArgument += "-resource:$translationFile,runtime-translations.tsv"
}
$helperDll = Join-Path $StagingDirectory 'S7BackupLocalization.dll'
$desktopReferences = 'mscorlib','System','System.Core','System.Windows.Forms','System.Drawing' |
    ForEach-Object { '-reference:' + (Join-Path $FrameworkReferences "$_.dll") }
$compilerArguments = @($CompilerPath, '-nologo', '-nostdlib+', '-langversion:9', '-target:library', "-out:$helperDll")
$compilerArguments += $desktopReferences + $resourceArgument
$compilerArguments += (Join-Path $PSScriptRoot 'Localization.cs'), (Join-Path $PSScriptRoot 'errors.cs')
& dotnet @compilerArguments
if ($LASTEXITCODE -ne 0) { throw 'Localization helper build failed.' }

$cecilReferences = 'Mono.Cecil.dll','Mono.Cecil.Rocks.dll' | ForEach-Object {
    Copy-Item -LiteralPath (Join-Path $CecilDirectory $_) -Destination $scratchDirectory -Force
    '-reference:' + (Join-Path $scratchDirectory $_)
}
$managedReferences = Get-ChildItem -LiteralPath $DotNetReferences -Filter '*.dll' -File |
    ForEach-Object { '-reference:' + $_.FullName }
$patcher = Join-Path $scratchDirectory 'Patch.dll'
$patcherArguments = @($CompilerPath, '-nologo', '-nostdlib+', '-langversion:9', '-target:exe', "-out:$patcher")
$patcherArguments += $managedReferences + $cecilReferences + (Join-Path $PSScriptRoot 'Patch.cs')
& dotnet @patcherArguments
if ($LASTEXITCODE -ne 0) { throw 'Application patcher build failed.' }
@'
{"runtimeOptions":{"tfm":"net8.0","framework":{"name":"Microsoft.NETCore.App","version":"8.0.0"}}}
'@ | Set-Content -LiteralPath (Join-Path $scratchDirectory 'Patch.runtimeconfig.json') -Encoding utf8
& dotnet $patcher $OriginalPayload $StagingDirectory $helperDll $translationFile (Join-Path $PSScriptRoot 'runtime-scoped.tsv')
if ($LASTEXITCODE -ne 0) { throw 'Patching failed.' }

foreach ($appName in 'S7Backup1500','S7Backup1500Cmd') {
    $configName = "$appName.runtimeconfig.json"
    $config = Get-Content -LiteralPath (Join-Path $OriginalPayload $configName) -Raw | ConvertFrom-Json
    $config.runtimeOptions | Add-Member -MemberType NoteProperty -Name rollForward -Value 'Major' -Force
    $config | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $StagingDirectory $configName) -Encoding utf8NoBOM
}
