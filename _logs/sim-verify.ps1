param(
  [string]$Workflow = 'D:\Workbuddy\2026-12-29-21-53-10\tdesktop-noads\.github\workflows\build.yml',
  [string]$SimRoot  = 'D:\Workbuddy\2026-12-29-21-53-10\tdesktop-noads\_logs\sim'
)

function Get-StepBody([string]$name) {
  $lines = Get-Content -LiteralPath $Workflow
  $start = -1
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match ("^\s*- name:\s*" + [regex]::Escape($name) + "\s*$")) { $start = $i; break }
  }
  if ($start -lt 0) { throw "step not found: $name" }
  $runIdx = -1
  for ($i = $start + 1; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^\s*run:\s*\|\s*$') { $runIdx = $i; break }
    if ($lines[$i] -match '^\s*- name:') { throw "no run block in step: $name" }
  }
  $baseIndent = ($lines[$runIdx] -replace '\S.*$', '').Length
  $body = New-Object System.Collections.Generic.List[string]
  for ($i = $runIdx + 1; $i -lt $lines.Count; $i++) {
    $l = $lines[$i]
    if ($l.Trim() -eq '') { $body.Add(''); continue }
    $ind = ($l -replace '\S.*$', '').Length
    if ($ind -le $baseIndent) { break }
    $body.Add($l.Substring([Math]::Min($baseIndent + 2, $l.Length)))
  }
  return ($body -join "`n")
}

function New-Tree([string]$root, [string[]]$libObjs, [string[]]$libRels, [string[]]$plugObjs, [string[]]$plugRels) {
  if (Test-Path $root) { Remove-Item $root -Recurse -Force }
  $qt = Join-Path $root 'Libraries\win64\Qt-6.12.1'
  foreach ($pair in @(@('lib\objects-Debug', $libObjs), @('lib\objects-RelWithDebInfo', $libRels), @('plugins\imageformats\objects-Debug', $plugObjs), @('plugins\imageformats\objects-RelWithDebInfo', $plugRels))) {
    $d = Join-Path $qt $pair[0]
    New-Item -ItemType Directory -Force -Path $d | Out-Null
    foreach ($f in $pair[1]) { Set-Content -LiteralPath (Join-Path $d $f) -Value 'x' }
  }
  $keys = Join-Path $root 'Libraries\win64\cache_keys'
  New-Item -ItemType Directory -Force -Path $keys | Out-Null
  Set-Content -LiteralPath (Join-Path $keys 'qt_6.12.1') -Value 'k'
  Set-Content -LiteralPath (Join-Path $keys 'tg_owt_abc') -Value 'k'
}

$verify = 'Verify Qt resource objects survived trimming'
$repair = 'Repair Qt stage when its resource objects are missing'
$dir = Join-Path $SimRoot '_steps'
New-Item -ItemType Directory -Force -Path $dir | Out-Null
Set-Content -LiteralPath (Join-Path $dir 'repair.ps1') -Value (Get-StepBody $repair) -Encoding utf8
Set-Content -LiteralPath (Join-Path $dir 'verify.ps1') -Value (Get-StepBody $verify) -Encoding utf8

$pwshExe = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
if (-not $pwshExe) { $pwshExe = (Get-Command powershell).Source }
"runner: $pwshExe"

$scenarios = @(
  @{ name = 'healthy';         libObjs = @('a.obj'); libRels = @('a.obj'); plugObjs = @('QGifPlugin_init.cpp.obj'); plugRels = @('QGifPlugin_init.cpp.obj'); expectVerify = 0; expectQtKey = $true },
  @{ name = 'v4-broken-plugs'; libObjs = @('a.obj'); libRels = @('a.obj'); plugObjs = @(); plugRels = @(); expectVerify = 1; expectQtKey = $false },
  @{ name = 'v3-broken-lib';   libObjs = @(); libRels = @(); plugObjs = @('QGifPlugin_init.cpp.obj'); plugRels = @('QGifPlugin_init.cpp.obj'); expectVerify = 1; expectQtKey = $false }
)

foreach ($s in $scenarios) {
  $root = Join-Path $SimRoot $s.name
  New-Tree $root $s.libObjs $s.libRels $s.plugObjs $s.plugRels
  $env:TBUILD = $root
  $out1 = & $pwshExe -NoProfile -File (Join-Path $dir 'repair.ps1') 2>&1 | Out-String
  $code1 = $LASTEXITCODE
  $qtKey = Test-Path (Join-Path $root 'Libraries\win64\cache_keys\qt_6.12.1')
  $otherKey = Test-Path (Join-Path $root 'Libraries\win64\cache_keys\tg_owt_abc')
  $out2 = & $pwshExe -NoProfile -File (Join-Path $dir 'verify.ps1') 2>&1 | Out-String
  $code2 = $LASTEXITCODE
  $ok = ($qtKey -eq $s.expectQtKey) -and $otherKey -and ($code2 -eq $s.expectVerify) -and ($code1 -eq 0)
  "=== {0}: repair exit={1} qtKey={2} (expect {3}) otherKey={4} | verify exit={5} (expect {6}) => {7}" -f $s.name, $code1, $qtKey, $s.expectQtKey, $otherKey, $code2, $s.expectVerify, $(if ($ok) { 'PASS' } else { 'FAIL' })
  ($out1.Trim() -split "`r?`n") | ForEach-Object { "    [repair] $_" }
  ($out2.Trim() -split "`r?`n") | ForEach-Object { "    [verify] $_" }
}
