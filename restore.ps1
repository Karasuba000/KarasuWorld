# 乌羽世界 / KarasuWorld —— 从快照恢复
#
# 用法：
#   powershell -ExecutionPolicy Bypass -File .\restore.ps1                        # 只列快照，不动任何文件
#   powershell -ExecutionPolicy Bypass -File .\restore.ps1 -Snapshot 20261229-141500
#   powershell -ExecutionPolicy Bypass -File .\restore.ps1 -Snapshot 20261229-141500 -Force
#   powershell -ExecutionPolicy Bypass -File .\restore.ps1 -Snapshot <名字> -Target "E:\乌羽世界\试验" -DryRun
#
# 行为：
#   1) 不带 -Snapshot 就列出全部快照（带 manifest 摘要），直接退出。
#   2) 带 -Snapshot 但没 -Force：只做 /L 预览（列出会被改动的文件数），不改任何东西。
#   3) 带 -Force 才真正执行。执行前会先自动打一份 "before-restore" 快照，
#      所以"恢复错了"还能再恢复回来。
#   4) .git 和 .godot 不参与镜像：前者保住提交历史，后者让 Godot 自己重建导入缓存。
#
# 注意：恢复是镜像（/MIR）——目标目录里快照没有的文件会被删除，这正是"回滚到那一刻"的含义。

[CmdletBinding()]
param(
    [string]$Snapshot = "",
    [string]$Target = "",
    [switch]$Force,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

$repo = $PSScriptRoot
$root = Split-Path $repo -Parent
$destRoot = Join-Path $root "backups"

if (-not (Test-Path -LiteralPath $destRoot)) { throw "没有快照目录：$destRoot（先跑 backup.ps1）" }
$snaps = Get-ChildItem -LiteralPath $destRoot -Directory | Sort-Object Name -Descending

if (-not $Snapshot) {
    Write-Host "现有快照（新 -> 旧）："
    foreach ($s in $snaps) {
        $mf = Join-Path $s.FullName "manifest.json"
        if (Test-Path -LiteralPath $mf) {
            $j = Get-Content -LiteralPath $mf -Raw | ConvertFrom-Json
            Write-Host ("  {0}  {1} 个文件  {2:N1} MB  版本 {3}  HEAD {4}" -f $j.snapshot, $j.files, ($j.bytes / 1MB), $j.version, ([string]$j.git_head).Substring(0, [Math]::Min(8, ([string]$j.git_head).Length)))
        } else {
            Write-Host "  $($s.Name)  (无 manifest)"
        }
    }
    Write-Host ""
    Write-Host "加参数恢复，例如："
    Write-Host "  .\restore.ps1 -Snapshot $($snaps[0].Name) -Force"
    return
}

$src = Join-Path $destRoot $Snapshot
if (-not (Test-Path -LiteralPath $src)) {
    Write-Host "找不到快照 $Snapshot，现有："
    $snaps | ForEach-Object { Write-Host "  $($_.Name)" }
    return
}

if (-not $Target) { $Target = $repo }
$Target = [System.IO.Path]::GetFullPath($Target)

if ($Target -eq $repo -and -not $Force -and -not $DryRun) {
    Write-Host "目标就是工程本体，为了不手滑，必须加 -Force 才会真的写。先给你看预览："
    $DryRun = $true
}

if ($Target -ne $repo -and -not $Force -and -not $DryRun) {
    Write-Host "目标不是工程本体（$Target），仍要求加 -Force 或 -DryRun 明确意图。"
    return
}

# 恢复前反向快照：只有真恢复才做
if (-not $DryRun) {
    Write-Host "[restore] 先给当前状态打一份 before-restore 快照……"
    & (Join-Path $repo "backup.ps1") -Label "before-restore" -Keep 0
}

$exclude = @((Join-Path $src ".git"), (Join-Path $src ".godot"), (Join-Path $Target ".git"), (Join-Path $Target ".godot"))
$roboArgs = @($src, $Target, "/MIR", "/NFL", "/NDL", "/NJH", "/NJS", "/R:1", "/W:1", "/XD") + $exclude
if ($DryRun) { $roboArgs += "/L" }

Write-Host ("[restore] {0}  {1}  ->  {2}{3}" -f ($(if ($DryRun) { "预览" } else { "执行" })), $src, $Target, $(if ($DryRun) { "（不会改任何文件）" } else { "" }))
$out = & robocopy @roboArgs
$code = $LASTEXITCODE
$out | Select-Object -Last 12 | ForEach-Object { Write-Host "  $_" }
if ($code -ge 8) { throw "robocopy 失败，退出码 $code" }

if ($DryRun) {
    Write-Host "[restore] 预览结束。确认无误后加 -Force 执行。"
} else {
    Write-Host "[restore] 完成。建议随后跑一次 Godot 让它重建 .godot 导入缓存，再执行 git status 看差异。"
}
