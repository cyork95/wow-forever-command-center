# Byte-identity of untouched export sections (Dossier 4.1 test plan).
# Dumps a fixed fixture-only export from the v4.0.0 tree and from the
# working tree, then proves the only differences are the version line
# (WP1) and the added identity header line (WP1). Every other line --
# all sections untouched by WP1/WP2, switch on (FULL) and off (SUBSET)
# -- must be byte-for-byte identical.
# Run: powershell -File scripts/tests/test-byte-identity.ps1

$ErrorActionPreference = "Stop"
$scriptDir = $PSScriptRoot
if (-not $scriptDir) { $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
$repo = Split-Path -Parent (Split-Path -Parent ($scriptDir -replace '^\\\\\?\\',''))
Set-Location $repo

$worktree = Join-Path $env:TEMP ("dossier40-" + [guid]::NewGuid().ToString("N"))
$newDump = Join-Path $env:TEMP ("dump-new-" + [guid]::NewGuid().ToString("N") + ".txt")
$oldDump = Join-Path $env:TEMP ("dump-old-" + [guid]::NewGuid().ToString("N") + ".txt")

function Fail($message) {
  Write-Output "FAIL - $message"
  throw "ASSERT FAILED: $message"
}

function Invoke-GitQuiet {
  param([string[]]$GitArgs)
  $prevEAP = $ErrorActionPreference
  $ErrorActionPreference = "Continue"
  try {
    & git @GitArgs 2>$null | Out-Null
  } finally {
    $ErrorActionPreference = $prevEAP
  }
}

try {
  Invoke-GitQuiet @("worktree", "add", "--detach", $worktree, "v4.0.0")
  if (-not (Test-Path (Join-Path $worktree "addon/Dossier/Formatters/TextFormatter.lua"))) {
    Fail "v4.0.0 worktree missing addon files"
  }

  & node scripts/tests/dump-export-text.js --addon=addon/Dossier --out=$newDump | Out-Host
  & node scripts/tests/dump-export-text.js --addon=$worktree/addon/Dossier --out=$oldDump | Out-Host

  $newLines = @(Get-Content -Path $newDump)
  $oldLines = @(Get-Content -Path $oldDump)

  # Split the two dumped exports (FULL, SUBSET) and check each pair.
  function SectionRange($lines, $marker) {
    $start = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
      if ($lines[$i] -eq $marker) { $start = $i + 1; break }
    }
    if ($start -lt 0) { Fail "missing marker $marker" }
    $end = $lines.Count - 1
    for ($i = $start; $i -lt $lines.Count; $i++) {
      if ($lines[$i] -like "=== * ===") { $end = $i - 1; break }
    }
    return @($start, $end)
  }

  foreach ($marker in @("=== FULL ===", "=== SUBSET ===")) {
    $nr = SectionRange $newLines $marker
    $or = SectionRange $oldLines $marker
    $new = @($newLines[$nr[0]..$nr[1]])
    $old = @($oldLines[$or[0]..$or[1]])

    if ($new.Count -ne ($old.Count + 1)) {
      Fail "$marker line count: new $($new.Count), old $($old.Count) (expected exactly one added line)"
    }
    if ($old[0] -ne "Exported By: Dossier 4.0.0") {
      Fail "$marker old version line reads: $($old[0])"
    }
    if ($new[0] -ne "Exported By: Dossier 4.1.0") {
      Fail "$marker new version line reads: $($new[0])"
    }
    if ($new[1] -notmatch '^Character: .+ \(Level \d+ .+\)$') {
      Fail "$marker identity line reads: $($new[1])"
    }
    for ($i = 1; $i -lt $old.Count; $i++) {
      if ($new[$i + 1] -ne $old[$i]) {
        Fail ("$marker line $($i + 1) differs:`nNEW: $($new[$i + 1])`nOLD: $($old[$i])")
      }
    }
    Write-Output "ok - $marker byte-identical except version + identity lines"
  }

  Write-Output "PASS test-byte-identity"
} finally {
  if (Test-Path $newDump) { Remove-Item -Force $newDump }
  if (Test-Path $oldDump) { Remove-Item -Force $oldDump }
  Invoke-GitQuiet @("worktree", "remove", "--force", $worktree)
  Invoke-GitQuiet @("worktree", "prune")
}
