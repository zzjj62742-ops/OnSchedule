param(
    [string]$TargetDir = "$env:USERPROFILE\.gemini\config\plugins\onschedule",
    [string]$SidecarDir = "$env:USERPROFILE\.gemini\config\sidecars\onschedule-daily-checkin",
    [switch]$SkipDailyCheckin
)

$ErrorActionPreference = "Stop"
$SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path

Write-Host "=== 安装如期清单 · OnSchedule Antigravity 插件 ===" -ForegroundColor Cyan

# 1. Check Node.js
$nodeCmd = Get-Command node -ErrorAction SilentlyContinue
if (-not $nodeCmd) {
    Write-Host "[错误] 未检测到 Node.js。请先安装 Node.js LTS（推荐 22.13 及以上）：https://nodejs.org/" -ForegroundColor Red
    exit 1
}
$nodeVerRaw = (& node -v).Trim().TrimStart('v')
Write-Host "检测到 Node.js: v$nodeVerRaw ($($nodeCmd.Source))" -ForegroundColor Green
$parts = $nodeVerRaw.Split('.')
$major = [int]$parts[0]
$minor = if ($parts.Length -gt 1) { [int]$parts[1] } else { 0 }
if ($major -lt 22 -or ($major -eq 22 -and $minor -lt 13)) {
    Write-Host "[提示] 当前 Node.js 版本低于 22.13，不支持离线直连 SQLite；但只要打开如期清单 v4.1.0+ 仍可正常使用实时联动接口。" -ForegroundColor Yellow
}

# 2. Clean up legacy Windows Task Scheduler alarms from pre-v4.2.0 installs
$legacyTasks = Get-ScheduledTask -TaskName 'OnScheduleAlarm_*' -ErrorAction SilentlyContinue
if ($legacyTasks) {
    $legacyTasks | Unregister-ScheduledTask -Confirm:$false
    Write-Host "已清理旧版插件残留的 $($legacyTasks.Count) 个 Windows 系统计划任务闹钟。" -ForegroundColor Yellow
}

# 3. Copy clean plugin files
New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
foreach ($oldRel in 'state','sidecars') {
    $oldPath = Join-Path $TargetDir $oldRel
    if (Test-Path -LiteralPath $oldPath) {
        Remove-Item -LiteralPath $oldPath -Recurse -Force
    }
}
foreach ($sub in 'assets','rules','server','skills') {
    $srcSub = Join-Path $SourceDir $sub
    $dstSub = Join-Path $TargetDir $sub
    if (Test-Path -LiteralPath $srcSub) {
        if (Test-Path -LiteralPath $dstSub) {
            Remove-Item -LiteralPath $dstSub -Recurse -Force
        }
        Copy-Item -LiteralPath $srcSub -Destination $dstSub -Recurse -Force
    }
}
foreach ($file in 'plugin.json','README.md') {
    $srcFile = Join-Path $SourceDir $file
    if (Test-Path -LiteralPath $srcFile) {
        Copy-Item -LiteralPath $srcFile -Destination (Join-Path $TargetDir $file) -Force
    }
}

# 4. Generate local mcp_config.json pointing to this user's own install path
$entryPath = Join-Path $TargetDir "server\index.mjs"
$mcpConfig = [ordered]@{
    mcpServers = [ordered]@{
        "onschedule-planner" = [ordered]@{
            command = "node"
            args    = @($entryPath)
        }
    }
}
$json = $mcpConfig | ConvertTo-Json -Depth 4
[System.IO.File]::WriteAllText((Join-Path $TargetDir "mcp_config.json"), $json, [System.Text.UTF8Encoding]::new($false))

# 5. Install optional standalone daily check-in automation (disabled by default; user toggles in Automations)
$autoSrc = Join-Path $SourceDir "automations\onschedule-daily-checkin\sidecar.json"
if (-not $SkipDailyCheckin -and (Test-Path -LiteralPath $autoSrc)) {
    New-Item -ItemType Directory -Path $SidecarDir -Force | Out-Null
    $sidecarText = [System.IO.File]::ReadAllText($autoSrc, [System.Text.UTF8Encoding]::new($false))
    $ianaTz = (& node -e "try{console.log(Intl.DateTimeFormat().resolvedOptions().timeZone||'Asia/Shanghai')}catch{console.log('Asia/Shanghai')}" 2>$null).Trim()
    if ($ianaTz -and $ianaTz -ne "Asia/Shanghai") {
        $sidecarText = $sidecarText.Replace("CRON_TZ=Asia/Shanghai", "CRON_TZ=$ianaTz").Replace("（Asia/Shanghai）", "（$ianaTz）")
    }
    [System.IO.File]::WriteAllText((Join-Path $SidecarDir "sidecar.json"), $sidecarText, [System.Text.UTF8Encoding]::new($false))
    Write-Host "已安装可选自动化「每日收尾打卡（如期清单）」：$SidecarDir（默认关闭，可在 Antigravity Automations 面板一键开关）" -ForegroundColor Green
}

Write-Host ""
Write-Host "安装完成：$TargetDir" -ForegroundColor Green
Write-Host "1. 请打开 Antigravity -> 插件（Plugins）确认「如期清单 · OnSchedule」已启用；新对话里即可直接生效。" -ForegroundColor Cyan
Write-Host "2. 如需每晚 22:00 盘点当日未完成任务，可在 Antigravity -> Automations 面板开启「每日收尾打卡（如期清单）」。" -ForegroundColor Cyan
Write-Host "提示：任务提醒交由如期清单桌面端与手机端自行处理；双端配置同一份 WebDAV 同步即可互通。" -ForegroundColor Gray
