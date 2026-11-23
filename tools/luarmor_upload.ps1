# Checks the Luarmor script (and tries to replace its source with dist\ZenoHub.luarmor.lua). RESULT 2026-11-23: the lookup works (key + whitelisted IP), but Luarmor refuses the replace with
# "Missing x-turnstile-token header": that PUT needs a Cloudflare Turnstile (human check) token only a browser can make, which a script must not fake. So the upload stays manual in the dashboard.
#   powershell -File tools/luarmor_upload.ps1            dry run: finds the project and script, reads the file, sends NOTHING
#   powershell -File tools/luarmor_upload.ps1 -Upload    replaces the script (PUT /v3/projects/:project/scripts/:script)
# Needs (never commit either): the account API key in the LUARMOR_API_KEY environment variable (setx LUARMOR_API_KEY <key>, then a new terminal),
# and this PC's public IP whitelisted in the Luarmor dashboard (the API is closed to other addresses).
# Docs read 2026-11-23 (docs.luarmor.net): the body field is `script` (raw source); `ffa`, `silent`, `heartbeat`, `lightning` are optional booleans. It is not documented whether an
# omitted flag keeps its value, so ffa and silent are sent back as read from the account and Heartbeat is sent on (the hub's setup: Heartbeat on, the rest off).
# The dry run is still useful: it proves the key and IP work and shows the project, script and version.
param([switch]$Upload)
$ErrorActionPreference = "Stop"
$scriptId = "f7c8e9e8479f09da274d06d9ecbfc33e"   # the id in the Luarmor loader URL (public)
$key = $env:LUARMOR_API_KEY
if (-not $key) { $key = [Environment]::GetEnvironmentVariable("LUARMOR_API_KEY", "User") } # setx only reaches NEW terminals: read the saved value directly
if (-not $key) { Write-Error "LUARMOR_API_KEY is not set. Run: setx LUARMOR_API_KEY <your key>   then open a new terminal." }
$file = Join-Path (Split-Path $PSScriptRoot -Parent) "dist\ZenoHub.luarmor.lua"
if (-not (Test-Path $file)) { Write-Error "Missing $file. Run tools\release.ps1 first." }
$code = [System.IO.File]::ReadAllText($file, [System.Text.Encoding]::UTF8)

# 1. find the project that holds the script (the account details list every project with its scripts)
$details = Invoke-RestMethod -Method Get -Uri "https://api.luarmor.net/v3/keys/$key/details" -Headers @{ Authorization = $key }
$project, $script = $null, $null
foreach ($p in @($details.projects)) {
    foreach ($s in @($p.scripts)) { if ($s.script_id -eq $scriptId) { $project, $script = $p, $s } }
}
if (-not $script) { Write-Error "Script $scriptId was not found in this account's projects." }
$pid_ = if ($project.project_id) { $project.project_id } elseif ($project.id) { $project.id } else { $null }
if (-not $pid_) { Write-Error "The project id is not in the details reply (fields: $(($project | Get-Member -MemberType NoteProperty).Name -join ', '))." }
Write-Output ("Found script '{0}' (version {1}, ffa={2}, silent={3}) in project '{4}'." -f $script.script_name, $script.script_version, $script.ffa, $script.silent, $project.name)
Write-Output ("File: {0} ({1:N0} KB)" -f $file, ($code.Length / 1KB))
if (-not $Upload) { Write-Output "Dry run: nothing sent. Add -Upload to replace the script."; return }

# 2. replace it
$body = @{ script = $code; heartbeat = $true; lightning = $false; ffa = [bool]$script.ffa; silent = [bool]$script.silent } | ConvertTo-Json -Compress
$bytes = [System.Text.Encoding]::UTF8.GetBytes($body)
try {
    $res = Invoke-RestMethod -Method Put -Uri "https://api.luarmor.net/v3/projects/$pid_/scripts/$scriptId" -Headers @{ Authorization = $key } -ContentType "application/json" -Body $bytes
    Write-Output ("Uploaded. Reply: " + ($res | ConvertTo-Json -Compress -Depth 4))
} catch {
    $msg = $_.ErrorDetails.Message
    if ($msg -match "turnstile") {
        Write-Output "Luarmor refused the upload: it wants a Cloudflare Turnstile token, which only a browser can produce. Nothing was changed. Upload dist\ZenoHub.luarmor.lua in the Luarmor dashboard instead."
    } else { throw }
}
