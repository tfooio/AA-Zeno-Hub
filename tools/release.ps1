# One step to a Luarmor release: compile check -> bundle -> opens dist\ZenoHub.luarmor.lua. Then upload that file to the Luarmor script by hand.
#   powershell -File tools/release.ps1
# The two values below are public (the key page and the loader link), no secrets. Add a game: new script in the same Luarmor project, new build line.
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Set-Location $root
$keyLink = 'https://ads.luarmor.net/get_key?for=Free_Key_Lootlabs-WEMIAVnInAFs'
$boot = 'loadstring(game:HttpGet("https://api.luarmor.net/files/v4/loaders/f7c8e9e8479f09da274d06d9ecbfc33e.lua"))()'

lune run tools/check
if ($LASTEXITCODE -ne 0) { Write-Error "Compile check failed, nothing built."; exit 1 }
python tools/build_bundle.py --key-link $keyLink --boot $boot
if ($LASTEXITCODE -ne 0) { Write-Error "Build failed."; exit 1 }
$out = Join-Path $root "dist\ZenoHub.luarmor.lua"
explorer.exe /select,$out
Write-Output "Done. Upload $out to the Luarmor script 'Anime Adventures' (Heartbeat on, the rest off)."
