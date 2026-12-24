param(
    [string]$TargetDir = "$env:USERPROFILE\.gemini\config\plugins\onschedule"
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

# 2. Copy clean plugin files (preserve existing state/ if upgrading)
New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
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

# 3. Generate local mcp_config.json pointing to this user's own install path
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

Write-Host ""
Write-Host "安装完成：$TargetDir" -ForegroundColor Green
Write-Host "请打开 Antigravity -> 插件（Plugins）确认「如期清单 · OnSchedule」已启用；新对话里即可直接生效。" -ForegroundColor Cyan
Write-Host "提示：若要在电脑和手机间自动同步任务与闹钟，请确保双端已安装 OnSchedule v4.1.0+ 并配置同一份 WebDAV 同步。" -ForegroundColor Gray
