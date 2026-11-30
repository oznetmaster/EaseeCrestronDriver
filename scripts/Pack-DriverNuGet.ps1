# Copyright (c) 2026 Neil Colvin. MIT License with Commons Clause; see LICENSE.
param([Parameter(Mandatory)][string]$DriverPackagePath,[Parameter(Mandatory)][string]$Version,[Parameter(Mandatory)][string]$OutputDirectory,[switch]$ForReleaseFreeze)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
$DriverPackagePath=(Resolve-Path -LiteralPath $DriverPackagePath).Path
$OutputDirectory=[IO.Path]::GetFullPath($OutputDirectory)
$null=[IO.Directory]::CreateDirectory($OutputDirectory)
& (Join-Path $PSScriptRoot 'Assert-DriverPackageVersion.ps1') -PackagePath $DriverPackagePath -ManifestPath (Join-Path $root 'EaseeCrestronDriver/EaseeCrestronDriver.json') -ReleaseVersion $Version
$config = Get-Content -LiteralPath "$root/build/driver-release.json" -Raw | ConvertFrom-Json
$packageConfig = $config.packages[0]
$manifestName = 'crestron-driver-package.json'
$wrapperName = "$($packageConfig.id).$Version.nupkg"
foreach ($name in $manifestName, $wrapperName) {
    if (Test-Path -LiteralPath (Join-Path $OutputDirectory $name)) { throw 'Use a fresh NuGet staging directory.' }
}
$staging = Join-Path $OutputDirectory ('.nuget-' + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($staging)
$packEnvironment = @{
    DRIVER_REPOSITORY = $root
    DRIVER_PROJECT = $packageConfig.project
    DRIVER_PACKAGE = $DriverPackagePath
    DRIVER_VERSION = $Version
    DRIVER_NUGET_ID = $packageConfig.id
    DRIVER_DISPLAY_NAME = $packageConfig.displayName
    DRIVER_VENDOR = $packageConfig.vendor
    DRIVER_CATEGORY = $packageConfig.category
    DRIVER_NOTES = Join-Path $root 'RELEASE-NOTES.md'
    DRIVER_MANIFEST_NAME = $manifestName
    DRIVER_INCLUDE_PAYLOAD_SHA256 = 'true'
    BuildDriverPackage = 'false'
    RUNNER_TEMP = $staging
    GITHUB_OUTPUT = $null
}
$previousEnvironment = @{}
try {
    foreach ($entry in $packEnvironment.GetEnumerator()) {
        $previousEnvironment[$entry.Key] = [Environment]::GetEnvironmentVariable($entry.Key)
        [Environment]::SetEnvironmentVariable($entry.Key, $entry.Value)
    }
    & "$root/build/Invoke.ps1" -Task pack-driver-nuget -SharedDriverPackaging
    $wrapper = Join-Path $staging "nuget-package/$wrapperName"
    & "$PSScriptRoot/Assert-DriverNuGetPackage.ps1" -PackagePath $wrapper -DriverPackagePath $DriverPackagePath -Version $Version
    Move-Item -LiteralPath $wrapper -Destination $OutputDirectory
    if (!$ForReleaseFreeze) { Move-Item -LiteralPath (Join-Path $staging $manifestName) -Destination $OutputDirectory }
} finally {
    foreach ($entry in $previousEnvironment.GetEnumerator()) {
        [Environment]::SetEnvironmentVariable($entry.Key, $entry.Value)
    }
    $resolvedStaging = (Resolve-Path -LiteralPath $staging).Path
    if ([IO.Path]::GetDirectoryName($resolvedStaging) -eq [IO.Path]::TrimEndingDirectorySeparator($OutputDirectory)) {
        Remove-Item -LiteralPath $resolvedStaging -Recurse -Force
    }
}
