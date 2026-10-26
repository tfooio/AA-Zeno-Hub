# Mirror loader + src into the executor workspace (readfile cannot reach this folder, and junctions are not followed).
$src = Split-Path $PSScriptRoot -Parent
$dst = Join-Path $env:LOCALAPPDATA "Potassium\workspace\Zeno Hub\Dev"
New-Item -ItemType Directory -Force (Join-Path $dst "src") | Out-Null
Copy-Item (Join-Path $src "loader.lua") $dst -Force
robocopy (Join-Path $src "src") (Join-Path $dst "src") *.lua /MIR /NJH /NJS /NFL /NDL | Out-Null
if ($LASTEXITCODE -ge 8) { Write-Error "robocopy failed ($LASTEXITCODE)"; exit 1 }  # robocopy: 0-7 = success
# Version stamp the loader writes to the hub log: commit, how many files are uncommitted, when it was synced.
$rev = (git -C $src rev-parse --short HEAD) 2>$null
$dirty = @(git -C $src status --porcelain 2>$null).Count
$note = if ($dirty -gt 0) { " +$dirty uncommitted" } else { "" }
Set-Content -Path (Join-Path $dst "VERSION.txt") -Value ("{0}{1} synced {2}" -f $rev, $note, (Get-Date -Format "yyyy-MM-dd HH:mm")) -Encoding ASCII
Write-Output "synced to $dst"
exit 0
