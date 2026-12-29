# 乌羽世界 / KarasuWorld —— 一键快照
#
# 用法（在本文件所在目录或任意位置）：
#   powershell -ExecutionPolicy Bypass -File .\backup.ps1
#   powershell -ExecutionPolicy Bypass -File .\backup.ps1 -Label before-chart-swap
#   powershell -ExecutionPolicy Bypass -File .\backup.ps1 -IncludeGit      # 连 .git 一起存（体积大）
#
# 做什么：把工程目录整份复制到 E:\乌羽世界\backups\<时间戳>[-标签]\，
#         附一个 manifest.json 记下时间、文件数、体积、git HEAD、版本号。
# 不做什么：不动原目录，不删旧快照以外的任何东西；超过 -Keep 份的旧快照会被删掉（默认保留 6 份）。

[CmdletBinding()]
param(
    [string]$Label = "",
    [switch]$IncludeGit,
    [int]$Keep = 6
)

$ErrorActionPreference = "Stop"

$repo = $PSScriptRoot
$root = Split-Path $repo -Parent
$destRoot = Join-Path $root "backups"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$name = if ($Label) { "$stamp-$($Label -replace '[^\w\-\.]', '_')" } else { $stamp }
$dir = Join-Path $destRoot $name

if (-not (Test-Path -LiteralPath $destRoot)) {
    New-Item -ItemType Directory -Path $destRoot -Force | Out-Null
}

# 排除导入缓存 .godot（引擎能重建）；.git 默认不存，历史在 GitHub 上
$xd = @((Join-Path $repo ".godot"))
if (-not $IncludeGit) { $xd += (Join-Path $repo ".git") }

Write-Host "[backup] $repo  ->  $dir"
New-Item -ItemType Directory -Path $dir -Force | Out-Null

$roboArgs = @($repo, $dir, "/E", "/NFL", "/NDL", "/NJH", "/NJS", "/R:1", "/W:1", "/XD") + $xd
& robocopy @roboArgs | Out-Null
if ($LASTEXITCODE -ge 8) { throw "robocopy 失败，退出码 $LASTEXITCODE" }

$files = Get-ChildItem -LiteralPath $dir -Recurse -File -Force -ErrorAction SilentlyContinue
$bytes = ($files | Measure-Object Length -Sum).Sum

$head = ""
try { $head = (& git -C $repo rev-parse HEAD 2>$null | Select-Object -First 1) } catch { $head = "" }
$branch = ""
try { $branch = (& git -C $repo rev-parse --abbrev-ref HEAD 2>$null | Select-Object -First 1) } catch { $branch = "" }
$version = ""
$proj = Join-Path $repo "project.godot"
if (Test-Path -LiteralPath $proj) {
    $m = Select-String -LiteralPath $proj -Pattern 'config/version="([^"]+)"' | Select-Object -First 1
    if ($m) { $version = $m.Matches[0].Groups[1].Value }
}

$manifest = [ordered]@{
    snapshot   = $name
    created    = (Get-Date -Format "yyyy-MM-dd HH:mm:ss")
    source     = $repo
    with_git   = [bool]$IncludeGit
    files      = $files.Count
    bytes      = [int64]$bytes
    git_branch = $branch
    git_head   = $head
    version    = $version
}
$manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $dir "manifest.json") -Encoding UTF8

Write-Host ("[backup] 完成：{0} 个文件，{1:N1} MB，版本 {2}，HEAD {3}" -f $files.Count, ($bytes / 1MB), $version, $head.Substring(0, [Math]::Min(8, $head.Length)))

# 只保留最近 $Keep 份，旧的删掉（按名字里的时间戳排序，标签不影响）
if ($Keep -gt 0) {
    $all = Get-ChildItem -LiteralPath $destRoot -Directory | Sort-Object Name -Descending
    $old = $all | Select-Object -Skip $Keep
    foreach ($o in $old) {
        Write-Host "[backup] 清理旧快照 $($o.Name)"
        Remove-Item -LiteralPath $o.FullName -Recurse -Force
    }
}
