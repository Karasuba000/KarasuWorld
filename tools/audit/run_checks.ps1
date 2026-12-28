param(
    [int]$TimeoutMs = 30000,
    [string]$Mode = "checks"
)

$ErrorActionPreference = "Continue"
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..\..")).Path
$godot = Join-Path (Split-Path $root -Parent) "godot\Godot_v4.7.2-stable_win64_console.exe"
$audit = Join-Path $root "tools\audit"
$logRoot = Join-Path $audit ("logs_" + $Mode)
New-Item -ItemType Directory -Force -Path $logRoot | Out-Null

if ($Mode -eq "tests") {
    $scripts = Get-ChildItem -LiteralPath (Join-Path $root "tests") -File -Filter "*.gd" | Sort-Object Name
} elseif ($Mode -eq "audit") {
    $scripts = Get-ChildItem -LiteralPath $audit -File -Filter "audit_*.gd" | Sort-Object Name
} elseif ($Mode -eq "tools_tests") {
    $scripts = Get-ChildItem -LiteralPath (Join-Path $root "tools") -File -Filter "test_*.gd" | Sort-Object Name
} else {
    $scripts = Get-ChildItem -LiteralPath (Join-Path $root "tools") -File -Filter "check_*.gd" | Sort-Object Name
}
Write-Output ("DISCOVER Mode=" + $Mode + " count=" + @($scripts).Count + " root=" + $root)

$rows = @()
foreach ($script in $scripts) {
    $name = $script.BaseName
    $safeName = $name -replace '[^a-zA-Z0-9_.-]', '_'
    $out = Join-Path $logRoot ($safeName + ".out.txt")
    $err = Join-Path $logRoot ($safeName + ".err.txt")
    $rel = if ($Mode -eq "tests") { "res://tests/" + $script.Name } elseif ($Mode -eq "audit") { "res://tools/audit/" + $script.Name } else { "res://tools/" + $script.Name }
    $env:APPDATA = Join-Path $audit ("isolated_appdata\" + $Mode + "\" + $safeName)
    New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
    $args = @("--headless", "--path", $root, "--script", $rel)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = Start-Process -FilePath $godot -ArgumentList $args -WorkingDirectory $root -NoNewWindow -PassThru -RedirectStandardOutput $out -RedirectStandardError $err
    $finished = $p.WaitForExit($TimeoutMs)
    $status = "ok"
    if (-not $finished) {
        $p.Kill()
        $p.WaitForExit()
        $status = "timeout"
    }
    $p.Refresh()
    $exit = if ($finished) { $p.ExitCode } else { -999 }
    $sw.Stop()
    $stdout = if (Test-Path -LiteralPath $out) { Get-Content -Raw -LiteralPath $out } else { "" }
    $stderr = if (Test-Path -LiteralPath $err) { Get-Content -Raw -LiteralPath $err } else { "" }
    $combined = $stdout + "`n" + $stderr
    $scriptErrors = ([regex]::Matches($combined, "SCRIPT ERROR|Parse Error")).Count
    $engineErrors = ([regex]::Matches($combined, "(?m)^ERROR:")).Count
    $failedAsserts = ([regex]::Matches($combined, "(?i)(FAIL|FAILED|CHECK=FAIL|SMOKE_RESULT=FAIL|RESULT bad=[1-9])")).Count
    if ($status -eq "ok" -and ($scriptErrors -gt 0 -or $failedAsserts -gt 0)) {
        $status = "fail"
    } elseif ($status -eq "ok" -and $exit -ne $null -and $exit -ne 0) {
        $status = "fail"
    } elseif ($status -eq "ok" -and $exit -eq $null) {
        # 这台机器上 Godot 经 Start-Process + 输出重定向时 ExitCode 返回 null；
        # 已完成不等于通过，需结合日志中的断言与错误判定。
        $status = "completed"
    }
    $summaryLines = @($stdout -split "`r?`n" | Where-Object { $_ -match "(?i)(OK|PASS|FAIL|RESULT|CHECK|NOTES|ERROR)" } | Select-Object -Last 5)
    $rows += [PSCustomObject]@{
        Script = $rel
        Status = $status
        ExitCode = $exit
        Milliseconds = $sw.ElapsedMilliseconds
        ScriptErrors = $scriptErrors
        EngineErrors = $engineErrors
        Summary = ($summaryLines -join " | ")
        Stdout = $out
        Stderr = $err
    }
    Write-Output ("[{0}] {1} exit={2} ms={3} script_err={4} engine_err={5} {6}" -f $status.ToUpper(), $rel, $exit, $sw.ElapsedMilliseconds, $scriptErrors, $engineErrors, ($summaryLines -join " | "))
    $rows | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $audit ("results_" + $Mode + ".csv"))
}

$rows | Export-Csv -NoTypeInformation -Encoding UTF8 (Join-Path $audit ("results_" + $Mode + ".csv"))
$grouped = $rows | Group-Object Status | ForEach-Object { $_.Name + "=" + $_.Count }
Write-Output ("RUN_COMPLETE " + ($grouped -join " ") + " total=" + $rows.Count)
