# Compares the --dump files of run.bat with plugin_baseline.sha256 (SHA-256 of the raw bytes).
# The three addon_001* entries are skipped (no capture in the reference set). Every other entry must be present and match.
# Exit 0 only if exactly 16 entries were compared and all 16 match.
param(
    [Parameter(Mandatory = $true)][string]$Baseline,
    [Parameter(Mandatory = $true)][string]$DumpDir
)
$ErrorActionPreference = 'Stop'
$skipped = @('addon_001', 'addon_001_corrupt', 'addon_001_fl1')
$total = 0
$match = 0
$bad = 0
foreach ($line in Get-Content -LiteralPath $Baseline) {
    if ($line.Trim() -eq '') { continue }
    $parts = $line -split '\s+', 2
    $expected = $parts[0].ToLower()
    $name = $parts[1].Trim()
    $base = [IO.Path]::GetFileNameWithoutExtension($name)
    if ($skipped -contains $base) {
        Write-Output "SKIP $base (no capture in the reference set)"
        continue
    }
    $total++
    $path = Join-Path $DumpDir $name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        Write-Output "FAIL ${name}: dump missing"
        $bad++
        continue
    }
    # .NET directly: Get-FileHash is not always loadable in a Windows PowerShell started from another shell.
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $actual = ([BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($path))) -replace '-', '').ToLower()
    } finally {
        $sha.Dispose()
    }
    if ($actual -eq $expected) {
        $match++
        Write-Output "OK   $name"
    } else {
        $bad++
        Write-Output "FAIL ${name}: hash $actual, expected $expected"
    }
}
Write-Output "MATCH $match/$total (16 required)"
if ($total -eq 16 -and $match -eq 16 -and $bad -eq 0) { exit 0 }
exit 1
