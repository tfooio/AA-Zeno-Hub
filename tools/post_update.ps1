# Posts an update log to a Discord channel as an embed (title "Anime Adventures", the changelog as the body, footer "Zeno Hub * date").
#   powershell -File tools/post_update.ps1 -File tools/changelog/2026-11-23.txt             preview: prints what would be posted, sends nothing
#   powershell -File tools/post_update.ps1 -File tools/changelog/2026-11-23.txt -Post       sends it
#   the "Update Ping" role (1574295504651690104) is pinged above the embed every time; -NoPing leaves it out (for a test), -Role <id> pings another role
# The webhook URL lives only in the DISCORD_UPDATES_WEBHOOK environment variable of this PC (setx DISCORD_UPDATES_WEBHOOK "<url>", then a new terminal). Never put it in the repo.
# The changelog file: plain lines grouped like the Plusmate / Nousigi posts: a header line, then "- Added ..." / "- Fixed ..." lines. Discord allows 4,096 characters in an embed body.
param([Parameter(Mandatory = $true)][string]$File, [switch]$Post, [string]$Role = "1574295504651690104", [switch]$NoPing) # the default role is "Update Ping" in the script server (a role id is not a secret); -NoPing leaves the ping out for a test
$ErrorActionPreference = "Stop"
if (-not (Test-Path $File)) { Write-Error "Missing changelog file: $File" }
$raw = ([System.IO.File]::ReadAllText((Resolve-Path $File), [System.Text.Encoding]::UTF8)).Trim()
# Layout (user, 2026-11-23: simple like the Nousigi posts, no emoji): every line that is not a "- " bullet is a section header, shown in bold with a blank line before it;
# bullets stay as they are. The file itself stays plain text.
$out = New-Object System.Collections.Generic.List[string]
foreach ($line in ($raw -split "`r?`n")) {
    $l = $line.TrimEnd()
    if ($l -eq "") { continue }
    if ($l.StartsWith("- ")) { $out.Add($l) }
    else { if ($out.Count -gt 0) { $out.Add("") } $out.Add("**" + $l + "**") }
}
$text = ($out -join "`n")
if ($text.Length -gt 4096) { Write-Error "The changelog is $($text.Length) characters; Discord allows 4096 in one embed." }
$payload = @{
    username = "Zeno Hub"
    embeds   = @(@{ title = "Anime Adventures"; description = $text; color = 5793266; footer = @{ text = ("Zeno Hub * " + (Get-Date -Format "MM/dd/yyyy")) } })
}
if ($NoPing) { $Role = "" }
if ($Role -match "^\d+$") { $payload.content = "<@&$Role>"; $payload.allowed_mentions = @{ roles = @($Role) } }
elseif ($Role) { Write-Error "-Role must be the numeric role id." }
Write-Output ("--- preview ({0} characters) ---" -f $text.Length)
if ($payload.content) { Write-Output "(pings role $Role)" }
Write-Output "Anime Adventures"
Write-Output $text
Write-Output ("Zeno Hub * " + (Get-Date -Format "MM/dd/yyyy"))
if (-not $Post) { Write-Output "--- preview only: nothing sent. Add -Post to send. ---"; return }
$url = $env:DISCORD_UPDATES_WEBHOOK
if (-not $url) { $url = [Environment]::GetEnvironmentVariable("DISCORD_UPDATES_WEBHOOK", "User") } # setx only reaches NEW terminals: read the saved value directly
if (-not $url) { Write-Error "DISCORD_UPDATES_WEBHOOK is not set. Run: setx DISCORD_UPDATES_WEBHOOK ""<webhook url>""   then open a new terminal." }
$bytes = [System.Text.Encoding]::UTF8.GetBytes(($payload | ConvertTo-Json -Depth 6 -Compress))
Invoke-RestMethod -Method Post -Uri $url -ContentType "application/json; charset=utf-8" -Body $bytes | Out-Null
Write-Output "Posted."
