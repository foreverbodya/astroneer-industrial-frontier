[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$Destination,
  [string]$RepakArchive,
  [ValidateSet('Client','Server')][string]$Role='Client'
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Destination).Path
if(!(Test-Path "$root\Astro\Binaries\Win64\ue4ss\Mods\IndustrialFrontier\Scripts\placement.lua")){
  throw 'Expected an isolated Frontier 0.11 installation.'
}
if((Get-Content -LiteralPath "$root\build.version" -First 1) -notmatch '^1\.47\.12\.0 '){throw 'Unsupported game build.'}
$kind=if($Role -eq 'Client'){'WindowsNoEditor'}else{'WindowsServer'}
$dir="$root\Astro\Content\Paks"
$pak="$dir\pakchunk0-$kind.pak"
$out="$dir\900-IndustrialFrontier_P.pak"
if(!(Test-Path -LiteralPath $pak) -or (Test-Path -LiteralPath $out)){throw 'Missing source or existing Frontier package.'}
$stage=Join-Path ([IO.Path]::GetTempPath()) ('IF-native-'+[guid]::NewGuid().ToString('N'))
New-Item $stage -ItemType Directory | Out-Null
if(!$RepakArchive){
  $RepakArchive="$stage\repak.zip"
  Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/trumank/repak/releases/download/v0.2.3/repak_cli-x86_64-pc-windows-msvc.zip' -OutFile $RepakArchive
}
if((Get-FileHash -LiteralPath $RepakArchive -Algorithm SHA256).Hash -ne '6720d602144d75df477a99d5bedb6ea780997546afc335901d4937cafeaa73fa'){
  throw 'Unexpected repak archive.'
}
Expand-Archive -LiteralPath $RepakArchive -DestinationPath "$stage\bin"
$repak="$stage\bin\repak.exe"
$includes=@()
foreach($name in 'InitialUnlocks_Generous','Components_Medium/Storage_Medium','Components/Actuators/Actuator_Button','Items/ItemTypes/Actuators/Actuator_Button_IT','Items/ItemTypes/Components/StorageRack_Medium','Items/ItemTypes/MasterItemList','Components_Small/Printer_Breadboards_T1'){
  foreach($ext in 'uasset','uexp'){$includes+='-i';$includes+="Astro/Content/$name.$ext"}
}
& $repak unpack $pak -o "$stage\source" @includes
if($LASTEXITCODE){throw 'Cannot stage the base object definitions.'}
& dotnet build "$PSScriptRoot\native\Frontier.csproj" --artifacts-path "$stage\build" -c Release -v:q
if($LASTEXITCODE){throw 'Install .NET 10 SDK and check NuGet access.'}
& dotnet "$stage\build\bin\Frontier\release\Frontier.dll" "$stage\source" "$stage\patch"
if($LASTEXITCODE){throw 'Failed to generate Frontier objects.'}
& $repak pack "$stage\patch" "$stage\frontier.pak" --version V11
if($LASTEXITCODE){throw 'Failed to pack the patch.'}
$entries=& $repak list "$stage\frontier.pak"
if($LASTEXITCODE -or $entries.Count -ne 26){throw 'Incomplete Frontier package.'}
Copy-Item -LiteralPath "$stage\frontier.pak" -Destination $out
Write-Output "Installed locally generated $Role patch at $out. Keep it with this test installation."
