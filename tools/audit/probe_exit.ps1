$p = Start-Process -FilePath "$env:ComSpec" -ArgumentList '/c','exit 7' -NoNewWindow -PassThru -Wait
$p.Refresh()
Write-Output ("TYPE=" + $p.GetType().FullName + " EXIT=[" + $p.ExitCode + "] HAS=" + $p.HasExited)
$g = Join-Path (Split-Path (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path -Parent) 'godot\Godot_v4.7.2-stable_win64_console.exe'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
$out = Join-Path $PSScriptRoot 'probe_exit.out.txt'
$err = Join-Path $PSScriptRoot 'probe_exit.err.txt'
$q = Start-Process -FilePath $g -ArgumentList '--headless','--path',$root,'--script','res://tools/print_version.gd' -WorkingDirectory $root -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
$ok = $q.WaitForExit(15000)
if (-not $ok) { $q.Kill(); $q.WaitForExit() }
$q.Refresh()
Write-Output ("GODOT_EXIT=[" + $q.ExitCode + "] HAS=" + $q.HasExited + " FINISHED=" + $ok)
