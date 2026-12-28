# 往第一章插表情差分切换：锚点校验 + 只增不改自证
$ErrorActionPreference = "Stop"
$path = "E:\乌羽世界\乌羽世界-godot\story\inari_01_arrival.txt"
$raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
$lines = New-Object System.Collections.Generic.List[string]
foreach ($l in ($raw -split "`n")) { $lines.Add($l) }

$anchors = @(
  @{ a = "<鸟居鸦羽><编外神使><嘿，你这杂鱼"; ins = "<立绘><鸦羽><笑>" },
  @{ a = "<鸟居鸦羽><编外神使><……算了。宫司大人说了"; ins = "<立绘><鸦羽><沉>" },
  @{ a = "<稻荷崎铃><第三十七代宫司><第七……>"; ins = "<立绘><铃><沉>" },
  @{ a = "<稻荷崎铃><第三十七代宫司><淡就对了"; ins = "<立绘><铃><笑>" },
  @{ a = "<稻荷崎铃><第三十七代宫司><您写"; ins = "<立绘><铃><沉>" },
  @{ a = "<稻荷崎铃><第三十七代宫司><倒像是"; ins = "<立绘><铃><笑>" },
  @{ a = "<白穗><主祭神><写没写都一样"; ins = "<立绘><白穗><沉>" }
)

# 1. 整体校验：每个锚点必须唯一命中，且该行不是已有的立绘行
$hits = @()
foreach ($an in $anchors) {
  $found = @()
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i].StartsWith($an.a)) { $found += $i }
  }
  if ($found.Count -ne 1) {
    throw "锚点不唯一或没命中（命中 $($found.Count) 次）：$($an.a)"
  }
  $hits += @{ idx = $found[0]; ins = $an.ins; anchor = $an.a }
}
Write-Host "锚点校验通过：$($hits.Count) 条"

# 2. 从后往前插，行号不漂移
$inserted = New-Object System.Collections.Generic.List[string]
foreach ($h in ($hits | Sort-Object { $_.idx } -Descending)) {
  $lines.Insert($h.idx, $h.ins)
  $inserted.Add($h.ins)
}

$out = ($lines -join "`n")
[System.IO.File]::WriteAllText($path, $out, (New-Object System.Text.UTF8Encoding($false)))

# 3. 只增不改自证：滤掉新增行后与原文逐行比对
$now = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8) -split "`n"
$kept = @($now | Where-Object { $_.StartsWith("<立绘>") -eq $false -or $_ -notin @("<立绘><鸦羽><笑>","<立绘><鸦羽><沉>","<立绘><铃><沉>","<立绘><铃><笑>","<立绘><白穗><沉>") })
$before = $raw -split "`n"
$same = ($kept.Count -eq $before.Count)
if ($same) {
  for ($i = 0; $i -lt $before.Count; $i++) {
    if ($kept[$i] -ne $before[$i]) { $same = $false; break }
  }
}
Write-Host "行数 $($before.Count) → $($now.Count)；滤掉新增行后与原文一致：$same"
if (-not $same) { throw "只增不改校验失败，请回滚" }
