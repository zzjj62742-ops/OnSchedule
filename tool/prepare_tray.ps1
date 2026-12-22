# Run after flutter pub get. Patch a build-local copy only, never the Pub cache.
$ErrorActionPreference = 'Stop'
$packages = (Get-Content .dart_tool/package_config.json -Raw | ConvertFrom-Json).packages
$uri = [Uri]($packages | Where-Object name -eq 'tray_manager').rootUri
if (!$uri.IsFile -or (Split-Path $uri.LocalPath.TrimEnd('\') -Leaf) -ne 'tray_manager-0.3.2') {
  throw 'Review tray_manager implementation before changing plugin version'
}
$dir = '.dart_tool/onschedule_tray'
if (Test-Path $dir) { throw 'Expected a clean build directory' }
Copy-Item -LiteralPath $uri.LocalPath -Destination $dir -Recurse
$cpp = "$dir/windows/tray_manager_plugin.cpp"
$src = Get-Content $cpp -Raw
foreach ($line in @('NOTIFYICONDATA nid;', 'Shell_NotifyIcon(NIM_ADD, &nid);','if (message == WM_DESTROY) {')) {
  if (!$src.Contains($line)) { throw "Missing tray plugin source pattern $line" }
}
$src = $src.Replace('NOTIFYICONDATA nid;', 'NOTIFYICONDATA nid{};')
$src = $src.Replace('NOTIFYICONIDENTIFIER niif;', 'NOTIFYICONIDENTIFIER niif{};')
$src = $src.Replace('Shell_NotifyIcon(NIM_ADD, &nid);', '
    if (!hIcon || !Shell_NotifyIcon(NIM_ADD, &nid)) {
      if (hIcon) DestroyIcon(hIcon);
      nid.hIcon = nullptr;
      result->Error("tray_unavailable", "Windows notification area is not ready");
      return;
    }')
$src = $src.Replace('if (message == WM_DESTROY) {', '
  static const UINT taskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
  if (taskbarCreated && message == taskbarCreated && tray_icon_setted) {
    Shell_NotifyIcon(NIM_ADD, &nid);
  } else if (message == WM_DESTROY) {')
Set-Content $cpp $src -Encoding utf8
if (Test-Path pubspec_overrides.yaml) { throw 'Existing overrides found' }
Set-Content pubspec_overrides.yaml "dependency_overrides:\n  tray_manager:\n    path: $dir".Replace('\n',[Environment]::NewLine)

# Include the shell drag source in the generated runner.
$runner = 'windows/runner/flutter_window.cpp'
if ((Test-Path $runner) -and !(Select-String -Path $runner -SimpleMatch 'tool/file_drag.cpp' -Quiet)) {
  Add-Content -Path $runner -Value '
#include "../../tool/file_drag.cpp"'
}
