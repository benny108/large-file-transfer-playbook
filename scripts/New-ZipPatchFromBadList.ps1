param(
    [Parameter(Mandatory=$true)] [string] $SourceZip,
    [Parameter(Mandatory=$true)] [string] $BadList,
    [Parameter(Mandatory=$true)] [string] $OutputZip,
    [string] $StripPrefix = ""
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $SourceZip)) { throw "SourceZip not found: $SourceZip" }
if (-not (Test-Path $BadList)) { throw "BadList not found: $BadList" }

$sevenZip = Get-Command 7z -ErrorAction SilentlyContinue
if (-not $sevenZip) {
    $candidate = "C:\Program Files\7-Zip\7z.exe"
    if (Test-Path $candidate) { $sevenZip = @{ Source = $candidate } }
}
if (-not $sevenZip) { throw "7z.exe not found. Install 7-Zip or add it to PATH." }

$tempRoot = Join-Path $env:TEMP ("zip_patch_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null

try {
    $files = Get-Content $BadList | Where-Object { $_.Trim() -ne "" }
    foreach ($entry in $files) {
        $entry = $entry.Trim().Replace("\", "/")
        $extractEntry = $entry
        if ($StripPrefix -and $extractEntry.StartsWith($StripPrefix)) {
            $extractEntry = $extractEntry.Substring($StripPrefix.Length)
        }
        & $sevenZip.Source x $SourceZip $extractEntry "-o$tempRoot" -y | Out-Host
    }

    if (Test-Path $OutputZip) { Remove-Item $OutputZip -Force }
    Push-Location $tempRoot
    try {
        & $sevenZip.Source a -tzip $OutputZip * -r | Out-Host
    } finally {
        Pop-Location
    }

    $hash = Get-FileHash $OutputZip -Algorithm SHA256
    $size = (Get-Item $OutputZip).Length
    Write-Host "OutputZip: $OutputZip"
    Write-Host "Size: $size bytes"
    Write-Host "SHA256: $($hash.Hash)"
} finally {
    Remove-Item $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
}
