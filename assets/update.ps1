# The running app supplies an already verified release and waits for "ready".
$ErrorActionPreference = 'Stop'
$env:PSModulePath = [IO.Path]::Combine($PSHOME,'Modules')
$root = $env:ONS_ROOT
$work = $env:ONS_WORK
$exe = Join-Path $root 'OnSchedule.exe'
$zip = Join-Path $work 'release.zip'
$stage = Join-Path $work 'staged'
$backup = Join-Path $work 'previous'
$started = $false
$changed = @()
try {
    $parent = Get-Process -Id ([int]$env:ONS_PID)
    if ($parent.Path -ne $exe) { throw 'Unexpected process' }
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $env:ONS_HASH) { throw 'Invalid package' }
    Expand-Archive -LiteralPath $zip -DestinationPath $stage
    $version = (Get-Item -LiteralPath (Join-Path $stage 'OnSchedule.exe')).VersionInfo.ProductVersion
    if ($version.Split('+')[0] -ne $env:ONS_VERSION) { throw 'Wrong version' }
    foreach ($name in @('data\app.so','flutter_windows.dll','data\flutter_assets\assets\update.ps1')) {
        if (!(Test-Path -LiteralPath (Join-Path $stage $name) -PathType Leaf)) { throw 'Incomplete package' }
    }
    $items = Get-ChildItem -LiteralPath $stage -File -Recurse
    foreach ($item in $items) {
        $rel = $item.FullName.Substring($stage.Length + 1)
        if ($rel -notmatch '^(OnSchedule\.exe|native_assets\.yaml|[^\\]+\.dll|data\\.+)$') { throw 'Unexpected file' }
    }
    $probe = Join-Path $root ([Guid]::NewGuid().ToString())
    [IO.File]::WriteAllText($probe,'')
    [IO.File]::Delete($probe)
    [IO.File]::WriteAllText((Join-Path $work 'ready'),'ok')
    if (!$parent.WaitForExit(30000)) { throw 'App still open' }
    if (!(Test-Path -LiteralPath (Join-Path $work 'apply'))) { throw 'Cancelled' }
    $started = $true
    foreach ($item in $items) {
        $rel = $item.FullName.Substring($stage.Length + 1)
        $target = Join-Path $root $rel
        $old = Join-Path $backup $rel
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target))
        if ([IO.File]::Exists($target)) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($old))
            [IO.File]::Copy($target,$old)
        }
        $changed += $rel
        [IO.File]::Copy($item.FullName,$target,$true)
    }
    $app = Start-Process -FilePath $exe -WorkingDirectory $root -PassThru
    if ($app.WaitForExit(4000)) { throw 'New version closed unexpectedly' }
    [IO.File]::WriteAllText((Join-Path $work 'done'),'ok')
} catch {
    [IO.File]::WriteAllText((Join-Path $work 'error.txt'),$_.Exception.Message)
    if ($started) {
        foreach ($rel in $changed) {
            $old = Join-Path $backup $rel
            $target = Join-Path $root $rel
            if ([IO.File]::Exists($old)) { [IO.File]::Copy($old,$target,$true) }
            elseif ([IO.File]::Exists($target)) { [IO.File]::Delete($target) }
        }
        Start-Process -FilePath $exe -WorkingDirectory $root
    }
}
