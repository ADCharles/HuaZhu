param(
    [string]$Version,
    [ValidateRange(0,65535)][int]$BuildNumber = 0
)
$ErrorActionPreference = 'Stop'
$pubspec = Join-Path $PSScriptRoot '../../pubspec.yaml'
$lines = @(Select-String -LiteralPath $pubspec -Pattern '^version:\s*(\d+\.\d+\.\d+)\+([1-9]\d*)\s*$')
if ($lines.Count -ne 1) { throw 'Expected a single x.y.z+build version in pubspec.yaml.' }
$parts = $lines[0].Matches[0].Groups
if (!$Version) { $Version = $parts[1].Value }
if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'Expected an x.y.z product version.' }
if (!$BuildNumber) {
    if ($Version -ne $parts[1].Value) { throw 'Specify BuildNumber for a different product version.' }
    $BuildNumber = [int]$parts[2].Value
}
$Version, $BuildNumber
