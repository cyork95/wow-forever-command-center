# Regression gate for Dossier 2.3.1 (integer-overflow export fix).
# Run: powershell -File scripts/tests/test-dossier-overflow.ps1
# Runs the Lua harness (Node + fengari, WoW 5.1 semantics with the client's
# 32-bit %d limit emulated) in --expect=fixed mode: every section formats,
# and 2147483647, 2147483648, 716641504673, and a value above 2^53 render
# as exact decimal strings. The Orinis fixtures live in
# scripts/tests/harness/fixtures-orinis.lua (fake data only).

$ErrorActionPreference = "Stop"
$scriptDir = $PSScriptRoot
if (-not $scriptDir) { $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
$harnessDir = Join-Path $scriptDir "harness"

function Assert($condition, $message) {
  if (-not $condition) { throw "ASSERT FAILED: $message" }
  Write-Output "ok - $message"
}

$node = Get-Command node -ErrorAction SilentlyContinue
Assert ($null -ne $node) "node is available"

$fengariDir = Join-Path (Join-Path $harnessDir "node_modules") "fengari"
if (-not (Test-Path $fengariDir)) {
  Write-Output "installing harness runtime (fengari)..."
  & npm install --prefix $harnessDir --no-audit --no-fund
  if ($LASTEXITCODE -ne 0) { throw "npm install for the harness failed" }
}
Assert (Test-Path $fengariDir) "harness runtime present"

& node (Join-Path $harnessDir "run.js") --expect=fixed
if ($LASTEXITCODE -ne 0) { throw "dossier overflow harness failed" }
Write-Output "PASS test-dossier-overflow"
