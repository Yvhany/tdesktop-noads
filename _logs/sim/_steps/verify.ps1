$libs = Join-Path $env:TBUILD 'Libraries\win64'
$qtDir = Get-ChildItem $libs -Directory -Filter 'Qt-*' -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $qtDir) { Write-Host 'No Qt install present yet: nothing to verify'; exit 0 }
$problems = @()
foreach ($scope in 'lib', 'plugins') {
  $base = Join-Path $qtDir.FullName $scope
  if (-not (Test-Path $base)) { $problems += "$scope directory missing"; continue }
  $scopeDirs = 0
  foreach ($cfg in 'objects-Debug', 'objects-RelWithDebInfo') {
    $dirs = @(Get-ChildItem $base -Recurse -Directory -Filter $cfg -ErrorAction SilentlyContinue)
    $count = 0
    foreach ($d in $dirs) { $count += @(Get-ChildItem $d.FullName -Recurse -File -Filter '*.obj' -ErrorAction SilentlyContinue).Count }
    Write-Host ("Qt {0}\{1}: {2} obj file(s) in {3} director(ies)" -f $scope, $cfg, $count, $dirs.Count)
    $scopeDirs += $dirs.Count
    if ($dirs.Count -gt 0 -and $count -eq 0) { $problems += "$scope\$cfg has no *.obj" }
  }
  if ($scopeDirs -eq 0) { $problems += "$scope has no objects-Debug/objects-RelWithDebInfo directory" }
}
if ($problems.Count -gt 0) {
  Write-Host ('##[error]Qt object files are missing from the library tree: ' + ($problems -join '; ') + '; refusing to cache it')
  exit 1
}
Write-Host 'Qt object files verified: lib resource objects and plugin init objects are present'

