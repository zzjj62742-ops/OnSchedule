param(
    [Parameter(Mandatory = $true)][string]$Title,
    [string]$Body = "",
    [string]$SoundPath = "",
    [string]$TaskId = "",
    [string]$DiscoveryPath = "",
    [long]$ExpectedMs = 0,
    [int]$Repeat = 2,
    [int]$AutoCloseSeconds = 60,
    [switch]$TestMode
)

$ErrorActionPreference = "SilentlyContinue"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Avoid duplicate or stale ringing when linked to an OnSchedule task.
if (-not $TestMode -and $TaskId -and $DiscoveryPath) {
    if (Test-Path -LiteralPath $DiscoveryPath) {
        try {
            $meta = Get-Content -LiteralPath $DiscoveryPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($meta.port) {
                $resp = Invoke-RestMethod -Uri "http://127.0.0.1:$($meta.port)/health" -TimeoutSec 2
                if ($resp.ok -eq $true -and $resp.version -ge 1) {
                    exit 0
                }
            }
        } catch {}
    }

    $supportDir = Split-Path -Parent $DiscoveryPath
    $snapshotPath = Join-Path $supportDir "active_reminders.json"
    if (Test-Path -LiteralPath $snapshotPath) {
        try {
            $snap = Get-Content -LiteralPath $snapshotPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $prop = $snap.tasks.PSObject.Properties[$TaskId]
            if ($null -eq $prop) {
                # Task was completed, trashed, or deleted before alarm fired.
                exit 0
            }
            if ($ExpectedMs -gt 0) {
                $activeMs = [long]$prop.Value
                if ([Math]::Abs($activeMs - $ExpectedMs) -gt 60000) {
                    # One-shot task reminder was rescheduled.
                    exit 0
                }
            }
        } catch {}
    }
}

$displayTitle = if ($Title.Trim()) { $Title.Trim() } else { "如期清单 · 闹钟提醒" }
$displayBody = if ($Body.Trim()) { $Body.Trim() } else { "设定的日程时间到了" }
$scriptSelf = $MyInvocation.MyCommand.Path

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

try {
    Add-Type -MemberDefinition '[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();' -Name 'WinDpi' -Namespace 'OnSchedule' | Out-Null
    [OnSchedule.WinDpi]::SetProcessDPIAware() | Out-Null
} catch {}

$player = $null
$playCount = 0
$maxPlays = [Math]::Max(1, [Math]::Min(5, $Repeat))

function Start-Chime {
    if ($SoundPath -and (Test-Path -LiteralPath $SoundPath)) {
        try {
            $script:player = New-Object System.Media.SoundPlayer($SoundPath)
            $script:player.Load()
            $script:player.Play()
            $script:playCount = 1
            return
        } catch {}
    }
    try {
        [console]::Beep(880, 180)
        [console]::Beep(1319, 220)
        [console]::Beep(1760, 320)
    } catch {}
}

function Stop-Chime {
    try {
        if ($script:player -ne $null) {
            $script:player.Stop()
            $script:player.Dispose()
            $script:player = $null
        }
    } catch {}
}

function Complete-LinkedTask {
    if (-not $TaskId -or $TestMode) { return }
    $helper = Join-Path $scriptDir "complete_task.mjs"
    if (Test-Path -LiteralPath $helper) {
        try {
            Start-Process -FilePath "node" -ArgumentList @("`"$helper`"", "`"$TaskId`"") -WindowStyle Hidden
        } catch {}
    }
}

function Schedule-Snooze {
    $at = (Get-Date).AddMinutes(5)
    $snoozeName = "OnScheduleAlarm_snooze_" + ([guid]::NewGuid().ToString("N").Substring(0, 10))
    $safeTitle = $displayTitle.Replace('"', "'")
    $safeBody = $displayBody.Replace('"', "'")
    $argParts = @(
        "-NoProfile",
        "-NonInteractive",
        "-WindowStyle", "Hidden",
        "-ExecutionPolicy", "Bypass",
        "-File", "`"$scriptSelf`"",
        "-Title", "`"$safeTitle`"",
        "-Body", "`"$safeBody`"",
        "-Repeat", "$maxPlays"
    )
    if ($SoundPath) { $argParts += @("-SoundPath", "`"$SoundPath`"") }
    if ($TaskId) { $argParts += @("-TaskId", "`"$TaskId`"") }
    if ($DiscoveryPath) { $argParts += @("-DiscoveryPath", "`"$DiscoveryPath`"") }
    $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument ($argParts -join " ")
    $trigger = New-ScheduledTaskTrigger -Once -At $at
    $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
    Register-ScheduledTask -TaskName $snoozeName -Action $action -Trigger $trigger -Settings $settings -Description "OnSchedule snooze: $safeTitle" -Force | Out-Null
}

$form = New-Object System.Windows.Forms.Form
$form.Text = "如期清单 · 闹钟提醒"
$form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
$form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedToolWindow
$form.TopMost = $true
$form.ShowInTaskbar = $true
$form.MaximizeBox = $false
$form.MinimizeBox = $false
$form.BackColor = [System.Drawing.Color]::White
$form.Size = New-Object System.Drawing.Size(420, 210)

$workArea = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$form.Location = New-Object System.Drawing.Point(
    ($workArea.Right - $form.Width - 20),
    ($workArea.Bottom - $form.Height - 20)
)

$accent = New-Object System.Windows.Forms.Panel
$accent.BackColor = [System.Drawing.Color]::FromArgb(71, 114, 250)
$accent.Dock = [System.Windows.Forms.DockStyle]::Left
$accent.Width = 6
$form.Controls.Add($accent)

$lblHeader = New-Object System.Windows.Forms.Label
$lblHeader.Text = "⏰  如期清单 · " + (Get-Date -Format "HH:mm")
$lblHeader.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9, [System.Drawing.FontStyle]::Regular)
$lblHeader.ForeColor = [System.Drawing.Color]::FromArgb(71, 114, 250)
$lblHeader.Location = New-Object System.Drawing.Point(22, 16)
$lblHeader.Size = New-Object System.Drawing.Size(370, 22)
$form.Controls.Add($lblHeader)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = $displayTitle
$lblTitle.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 12, [System.Drawing.FontStyle]::Bold)
$lblTitle.ForeColor = [System.Drawing.Color]::FromArgb(24, 28, 36)
$lblTitle.Location = New-Object System.Drawing.Point(22, 42)
$lblTitle.Size = New-Object System.Drawing.Size(370, 44)
$lblTitle.AutoEllipsis = $true
$form.Controls.Add($lblTitle)

$lblBody = New-Object System.Windows.Forms.Label
$lblBody.Text = $displayBody
$lblBody.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9.5, [System.Drawing.FontStyle]::Regular)
$lblBody.ForeColor = [System.Drawing.Color]::FromArgb(90, 98, 112)
$lblBody.Location = New-Object System.Drawing.Point(22, 88)
$lblBody.Size = New-Object System.Drawing.Size(370, 40)
$lblBody.AutoEllipsis = $true
$form.Controls.Add($lblBody)

if ($TaskId) {
    $btnDone = New-Object System.Windows.Forms.Button
    $btnDone.Text = "已完成"
    $btnDone.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9, [System.Drawing.FontStyle]::Bold)
    $btnDone.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnDone.FlatAppearance.BorderSize = 0
    $btnDone.BackColor = [System.Drawing.Color]::FromArgb(38, 166, 154)
    $btnDone.ForeColor = [System.Drawing.Color]::White
    $btnDone.Location = New-Object System.Drawing.Point(78, 138)
    $btnDone.Size = New-Object System.Drawing.Size(96, 32)
    $btnDone.Add_Click({
        Stop-Chime
        Complete-LinkedTask
        $form.Close()
    })
    $form.Controls.Add($btnDone)
}

$btnSnooze = New-Object System.Windows.Forms.Button
$btnSnooze.Text = "稍后 5 分钟"
$btnSnooze.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9)
$btnSnooze.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnSnooze.FlatAppearance.BorderColor = [System.Drawing.Color]::FromArgb(215, 220, 232)
$btnSnooze.BackColor = [System.Drawing.Color]::FromArgb(245, 247, 252)
$btnSnooze.ForeColor = [System.Drawing.Color]::FromArgb(40, 46, 60)
$btnSnooze.Location = New-Object System.Drawing.Point(184, 138)
$btnSnooze.Size = New-Object System.Drawing.Size(110, 32)
$btnSnooze.Add_Click({
    Stop-Chime
    if (-not $TestMode) {
        try { Schedule-Snooze } catch {}
    }
    $form.Close()
})
$form.Controls.Add($btnSnooze)

$btnOk = New-Object System.Windows.Forms.Button
$btnOk.Text = "知道了"
$btnOk.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9, [System.Drawing.FontStyle]::Bold)
$btnOk.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
$btnOk.FlatAppearance.BorderSize = 0
$btnOk.BackColor = [System.Drawing.Color]::FromArgb(71, 114, 250)
$btnOk.ForeColor = [System.Drawing.Color]::White
$btnOk.Location = New-Object System.Drawing.Point(304, 138)
$btnOk.Size = New-Object System.Drawing.Size(88, 32)
$btnOk.Add_Click({
    Stop-Chime
    $form.Close()
})
$form.Controls.Add($btnOk)
$form.AcceptButton = $btnOk

$soundTimer = New-Object System.Windows.Forms.Timer
$soundTimer.Interval = 3200
$soundTimer.Add_Tick({
    if ($script:playCount -ge $maxPlays) {
        $soundTimer.Stop()
        return
    }
    try {
        if ($script:player -ne $null) {
            $script:player.Play()
            $script:playCount++
        } else {
            $soundTimer.Stop()
        }
    } catch {
        $soundTimer.Stop()
    }
})

$closeTimer = New-Object System.Windows.Forms.Timer
$closeTimer.Interval = [Math]::Max(3, $AutoCloseSeconds) * 1000
$closeTimer.Add_Tick({
    $closeTimer.Stop()
    $soundTimer.Stop()
    Stop-Chime
    $form.Close()
})

$form.Add_Shown({
    $form.Activate()
    Start-Chime
    if ($maxPlays -gt 1) { $soundTimer.Start() }
    $closeTimer.Start()
})

$form.Add_FormClosed({
    $closeTimer.Stop()
    $soundTimer.Stop()
    $closeTimer.Dispose()
    $soundTimer.Dispose()
    Stop-Chime
})

[void]$form.ShowDialog()
exit 0
