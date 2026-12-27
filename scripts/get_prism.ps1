# Gets the Prism speech library (https://github.com/ethindp/prism) that the DLL is linked with.
# Downloads the official Windows package (84 MB) once, checks it, and keeps only the static
# library, its two headers and the license. Called by build.ps1 and build-debug.ps1.
# To move to another version: change the version and the SHA-256, and delete vendor\prism.
param([string]$Package)  # use a package that is already downloaded

$ErrorActionPreference = "Stop"
$version = "v0.18.4"
$sha256 = "623ab4d0efb00d0cd278ed9e6c79c96b60951d285bf2ba8524ce4b718d003520"
$target = Join-Path $PSScriptRoot "..\vendor\prism"

if (Test-Path (Join-Path $target "prism.lib")) { return }

$downloaded = -not $Package
if ($downloaded) {
    $Package = Join-Path ([IO.Path]::GetTempPath()) "prism-windows-x64-$version.zip"
    Write-Host "Downloading Prism $version..."
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $ProgressPreference = "SilentlyContinue"
    Invoke-WebRequest -UseBasicParsing -OutFile $Package -Uri "https://github.com/ethindp/prism/releases/download/$version/prism-windows-x64.zip"
}
if ((Get-FileHash $Package -Algorithm SHA256).Hash -ne $sha256) { throw "The Prism package has the wrong SHA-256: $Package" }

New-Item -ItemType Directory -Force $target | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $Package).Path)
try {
    # The library goes last: it marks a complete folder
    foreach ($name in "LICENSES/prism/mpl-2.0.txt", "static/release/include/prism.h", "static/release/include/prism_version.h", "static/release/lib/prism.lib") {
        $entry = $zip.Entries | Where-Object { $_.FullName.Replace("\", "/") -like "*$name" } | Select-Object -First 1
        if (-not $entry) { throw "Not in the Prism package: $name" }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $target (Split-Path $name -Leaf)), $true)
    }
} finally { $zip.Dispose() }
if ($downloaded) { Remove-Item $Package }
Write-Host "Prism $version is ready."
