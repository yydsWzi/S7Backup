#Requires -Version 7.0
[CmdletBinding()]
param(
    [string]$ApplicationDirectory,
    [string]$AssetsDirectory
)
$ErrorActionPreference = 'Stop'

$project = (Get-Item -LiteralPath (Join-Path $PSScriptRoot '..')).FullName
$version = (Get-Content -Raw -LiteralPath (Join-Path $project 'VERSION')).Trim()
if (-not $ApplicationDirectory) { $ApplicationDirectory = Join-Path $project "artifacts/build/S7Backup-$version" }
$application = (Get-Item -LiteralPath $ApplicationDirectory).FullName
$downloads = Join-Path $project '.cache\downloads'
$source = Join-Path $project 'src\localization'
$work = Join-Path $project ('.cache\public-bootstrap-' + [Guid]::NewGuid().ToString('N'))
if (-not $AssetsDirectory) { $AssetsDirectory = Join-Path $work 'assets' }
$assets = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($AssetsDirectory)
if (Test-Path -LiteralPath $assets) { throw "Bootstrap assets directory already exists: $assets" }

function Get-VerifiedAsset([string]$Name, [string]$Hash) {
    $path = Join-Path $downloads $Name
    if ((Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ne $Hash) {
        throw "Bootstrap dependency failed verification: $Name"
    }
    $path
}

function Save-VerifiedNotice([string]$Uri, [string]$Path, [string]$Hash) {
    Invoke-WebRequest -Uri $Uri -OutFile $Path -TimeoutSec 30
    if ((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $Hash) {
        throw "License text failed verification: $Uri"
    }
}

[void][IO.Directory]::CreateDirectory($work)
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tools = @(
    @{ Name='7-zip.commandline.25.1.0.nupkg'; Key='7za'; Hash='FF4901E41CECF902C2D49B06CC836A2CB170D09AB934DC9E5D2FC5BFED7878A9' },
    @{ Name='microsoft.net.compilers.toolset.4.11.0.nupkg'; Key='roslyn'; Hash='DB165C75F0D0386D078D01448F96C93F8222320633E4FE828F5D1BF8C99B7D6F' },
    @{ Name='microsoft.netframework.referenceassemblies.net461.1.0.3.nupkg'; Key='framework'; Hash='BD52289E5FB8765090BB189B399A06477A350C0863018A455B5E5D9E45298CC9' },
    @{ Name='mono.cecil.0.11.6.nupkg'; Key='cecil'; Hash='D2A23832AAA948BA9A01ACC42B5726E34C5F995958F1B30D45C0E7C70B3A72D5' }
)
foreach ($tool in $tools) {
    $package = Get-VerifiedAsset $tool.Name $tool.Hash
    [IO.Compression.ZipFile]::ExtractToDirectory($package, (Join-Path $work $tool.Key))
}

$sevenZipInstaller = Get-VerifiedAsset '7z2501-x64.exe' '78AFA2A1C773CAF3CF7EDF62F857D2A8A5DA55FB0FFF5DA416074C0D28B2B55F'
$sevenZip = Join-Path $work '7zip'
& (Join-Path $work '7za\tools\x64\7za.exe') x $sevenZipInstaller '7z.exe' '7z.dll' 'License.txt' "-o$sevenZip" -y | Out-Host
if ($LASTEXITCODE -ne 0) { throw '7-Zip dependency extraction failed.' }

$staging = Join-Path $work 'payload'
[void][IO.Directory]::CreateDirectory($staging)
$cecil = Join-Path $work 'cecil\lib\net40'
$cecilNames = 'Mono.Cecil.dll', 'Mono.Cecil.Rocks.dll'
foreach ($name in $cecilNames) {
    Copy-Item -LiteralPath (Join-Path $cecil $name) -Destination $staging
}
$framework = Join-Path $work 'framework\build\.NETFramework\v4.6.1'
$compiler = Join-Path $work 'roslyn\tasks\netcore\bincore\csc.dll'
$patcher = Join-Path $staging 'Patch.exe'
$references = @(
    foreach ($name in 'mscorlib','System','System.Core') {
        '-reference:' + (Join-Path $framework "$name.dll")
    }
    foreach ($name in $cecilNames) {
        '-reference:' + (Join-Path $cecil $name)
    }
)
& dotnet $compiler -nologo -nostdlib+ -langversion:9 -target:exe -deterministic "-out:$patcher" @references (Join-Path $source 'Patch.cs')
if ($LASTEXITCODE -ne 0) { throw 'Bootstrap patcher compilation failed.' }

foreach ($name in '7z.exe','7z.dll') {
    Copy-Item -LiteralPath (Join-Path $sevenZip $name) -Destination $staging
}
Copy-Item -LiteralPath (Join-Path $sevenZip 'License.txt') -Destination (Join-Path $staging '7zip-License.txt')
Save-VerifiedNotice 'https://raw.githubusercontent.com/ip7z/7zip/25.01/DOC/copying.txt' (Join-Path $staging '7zip-Copying.txt') 'DC626520DCD53A22F727AF3EE42C770E56C97A64FE3ADB063799D8AB032FE551'
Save-VerifiedNotice 'https://raw.githubusercontent.com/jbevain/cecil/0.11.6/LICENSE.txt' (Join-Path $staging 'Mono.Cecil-LICENSE.txt') '13D58ECBED676511C0C4C4009BFF107025E50007FF5E7901DC562700EC62509E'

foreach ($name in 'S7Backup Launcher.exe','S7BackupLocalization.dll','THIRD_PARTY.md','使用说明.md') {
    Copy-Item -LiteralPath (Join-Path $application $name) -Destination $staging
}
Copy-Item -LiteralPath (Join-Path $application 'Resources\S7 Backup.ico') -Destination $staging
foreach ($name in 'S7 Backup.resources.dll','MLogics.Forms.resources.dll') {
    Copy-Item -LiteralPath (Join-Path $application "zh-CN\$name") -Destination $staging
}
foreach ($name in 'runtime-translations.tsv','runtime-scoped.tsv') {
    Copy-Item -LiteralPath (Join-Path $source $name) -Destination $staging
}
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'Prepare-OfficialPayload.ps1') -Destination $staging

[void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($assets))
[IO.Directory]::Move($staging, $assets)
$assets
