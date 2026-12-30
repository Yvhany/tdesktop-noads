$libs = Join-Path $env:TBUILD 'Libraries\win64'
$qtDir = Get-ChildItem $libs -Directory -Filter 'Qt-*' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $qtDir) { Write-Host 'No Qt install present yet, nothing to repair'; exit 0 }
$healthy = $true
foreach ($scope in 'lib', 'plugins') {
  $base = Join-Path $qtDir.FullName $scope
  if (-not (Test-Path $base)) { Write-Host "Qt $scope directory is missing"; $healthy = $false; continue }
  foreach ($cfg in 'objects-Debug', 'objects-RelWithDebInfo') {
    $dirs = @(Get-ChildItem $base -Recurse -Directory -Filter $cfg -ErrorAction SilentlyContinue)
    $count = 0
    foreach ($d in $dirs) { $count += @(Get-ChildItem $d.FullName -Recurse -File -Filter '*.obj' -ErrorAction SilentlyContinue).Count }
    Write-Host ("Qt {0}\{1}: {2} obj file(s) in {3} director(ies)" -f $scope, $cfg, $count, $dirs.Count)
    if ($dirs.Count -gt 0 -and $count -eq 0) { $healthy = $false }
  }
}
if ($healthy) { Write-Host 'Qt object files present, keeping cached Qt stage'; exit 0 }
$keyDir = Join-Path $libs 'cache_keys'
$keys = @(Get-ChildItem $keyDir -File -Filter 'qt_*' -ErrorAction SilentlyContinue)
if ($keys.Count -eq 0) { Write-Host 'qt_* cache key not present: the Qt stage will be built anyway'; exit 0 }
foreach ($k in $keys) {
  Remove-Item $k.FullName -Force
  Write-Host "Removed $($k.Name) cache key: the Qt stage will be rebuilt"
}

