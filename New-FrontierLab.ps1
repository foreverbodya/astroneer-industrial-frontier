[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$Source,
  [Parameter(Mandatory=$true)][string]$Destination,
  [string]$UE4SSArchive,
  [string]$RepakArchive,
  [ValidateSet('Client','Server')][string]$Role='Client'
)
$ErrorActionPreference='Stop'
$root=(Resolve-Path -LiteralPath $Source).Path
$out=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
if((Test-Path -LiteralPath $out) -or $out.StartsWith($root.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)){
  throw 'Choose a new test directory outside the source installation.'
}
$binary=if($Role -eq 'Client'){'Astro-Win64-Shipping.exe'}else{'AstroServer-Win64-Shipping.exe'}
$sub='Astro\Binaries\Win64'
if(!(Test-Path -LiteralPath "$root\$sub\$binary")){throw "Not a $Role installation"}
if((Get-Content -LiteralPath "$root\build.version" -First 1) -notmatch '^1\.47\.12\.0 '){throw 'Only 1.47.12.0 has been tested.'}
if((Test-Path -LiteralPath "$root\$sub\dwmapi.dll") -or (Test-Path -LiteralPath "$root\$sub\ue4ss")){
  throw 'Use an unmodified source installation. Existing loaders are not overwritten.'
}
if(!$UE4SSArchive){
  $UE4SSArchive=Join-Path ([IO.Path]::GetTempPath()) ('IF-UE4SS-'+[guid]::NewGuid().ToString('N')+'.zip')
  Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip' -OutFile $UE4SSArchive
}
if((Get-FileHash -LiteralPath $UE4SSArchive -Algorithm SHA256).Hash -ne '251ad0d1381a241750e036f5918cbf2b5d7ec58ebc608cb2dd09d459d0c81e45'){
  throw 'Unexpected UE4SS archive. Installation aborted.'
}
New-Item -Path $out -ItemType Directory | Out-Null
& robocopy.exe $root $out /E /XJ /NFL /NDL /NJH /NP /R:1 /W:1 /XD Saved steamapps _CommonRedist
if($LASTEXITCODE -ge 8){throw "Copy failed ($LASTEXITCODE). Leave original installation untouched."}
$bin="$out\$sub"
Expand-Archive -LiteralPath $UE4SSArchive -DestinationPath $bin
Copy-Item -LiteralPath "$PSScriptRoot\mod\IndustrialFrontier" -Destination "$bin\ue4ss\Mods" -Recurse
Set-Content -LiteralPath "$bin\ue4ss\Mods\mods.txt" -Value 'IndustrialFrontier : 1' -Encoding ascii
& "$PSScriptRoot\Build-Native.ps1" -Destination $out -Role $Role -RepakArchive $RepakArchive
if($Role -eq 'Client'){
  Copy-Item -LiteralPath "$PSScriptRoot\Start-Frontier.cmd" -Destination $out
}
Write-Output "Installed test copy at $out. See PLAY.md before starting."
