# Mirror loader + src into the executor workspace (readfile cannot reach this folder, and junctions are not followed).
$src = Split-Path $PSScriptRoot -Parent
$dst = Join-Path $env:LOCALAPPDATA "Potassium\workspace\Zeno Hub\Dev"
New-Item -ItemType Directory -Force (Join-Path $dst "src") | Out-Null
Copy-Item (Join-Path $src "loader.lua") $dst -Force
robocopy (Join-Path $src "src") (Join-Path $dst "src") *.lua /MIR /NJH /NJS /NFL /NDL | Out-Null
if ($LASTEXITCODE -ge 8) { Write-Error "robocopy failed ($LASTEXITCODE)"; exit 1 }  # robocopy: 0-7 = success
Write-Output "synced to $dst"
exit 0
