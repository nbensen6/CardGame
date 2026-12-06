# Exit 1 if a beast's arena Ghost is missing or older than anything it is
# made from (the views code, the arena scenes and props, the 3D models);
# exit 0 if it is current. Used by edit_arena.cmd.
param([string]$Beast = "cinder_jackal")
$game = Join-Path $PSScriptRoot "..\game" | Resolve-Path
$ghost = Join-Path $game "arenas\$($Beast)_ghost.scn"
if (-not (Test-Path $ghost)) { Write-Host "No ghost yet."; exit 1 }
$baked = (Get-Item $ghost).LastWriteTime
$newer = Get-ChildItem (Join-Path $game "views"), (Join-Path $game "arenas"), (Join-Path $game "assets\3d") -Recurse -File |
	Where-Object { $_.Name -ne "$($Beast)_ghost.scn" -and $_.Extension -ne ".import" -and $_.LastWriteTime -gt $baked } |
	Select-Object -First 1
if ($newer) { Write-Host "Changed since the last bake: $($newer.Name)"; exit 1 }
exit 0
