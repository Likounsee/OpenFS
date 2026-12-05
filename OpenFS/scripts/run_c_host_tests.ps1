$ErrorActionPreference = "Stop"

function Import-VsEnvironment {
    if (Get-Command cl.exe -ErrorAction SilentlyContinue) { return $true }

    $vswhere = Join-Path ${env:ProgramFiles(x86)} "Microsoft Visual Studio\Installer\vswhere.exe"
    if (-not (Test-Path $vswhere)) { return $false }

    $installation = & $vswhere -latest -products "*" -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $installation) { return $false }

    $vcvars = Join-Path $installation "VC\Auxiliary\Build\vcvarsall.bat"
    if (-not (Test-Path $vcvars)) { return $false }

    $envLines = & $env:ComSpec /d /s /c "`"$vcvars`" x64 >nul && set"
    foreach ($line in $envLines) {
        if ($line -match "^([^=]+)=(.*)$") {
            [Environment]::SetEnvironmentVariable($matches[1], $matches[2], "Process")
        }
    }
    return [bool](Get-Command cl.exe -ErrorAction SilentlyContinue)
}

if (-not (Import-VsEnvironment)) {
    Write-Host "[C-TEST] cl.exe introuvable. Installer les outils C++ de Visual Studio." -ForegroundColor Red
    exit 1
}

$driverDirectory = Join-Path $PSScriptRoot "..\windows-driver"
$shimPath = Join-Path $PSScriptRoot "msvc_host_shim.h"
if (-not (Test-Path $shimPath)) {
    Write-Host "[C-TEST] Shim MSVC absent : $shimPath" -ForegroundColor Red
    exit 1
}

$suites = @(
    @{ Name = "superblock";  Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSSuperblockTests.c") },
    @{ Name = "bitmap";      Files = @("OpenFSBitmap.c", "OpenFSBitmapTests.c") },
    @{ Name = "layout";      Files = @("OpenFSLayout.c", "OpenFSLayoutTests.c") },
    @{ Name = "volumestate"; Files = @("OpenFSVolumeState.c", "OpenFSVolumeStateTests.c") },
    @{ Name = "namespace";   Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSNamespace.c", "OpenFSNamespaceTests.c") },
    @{ Name = "extentmap";   Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSExtentMap.c", "OpenFSExtentMapTests.c") },
    @{ Name = "inventory";   Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSInventory.c", "OpenFSInventoryTests.c") },
    @{ Name = "writeplan";   Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSExtentMap.c", "OpenFSWritePlan.c", "OpenFSWritePlanTests.c") },
    @{ Name = "journal";     Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSJournal.c", "OpenFSJournalTests.c") }
)

$registeredTests = @($suites | ForEach-Object { $_.Files | Where-Object { $_ -like "*Tests.c" } })
$discoveredTests = @(Get-ChildItem -LiteralPath $driverDirectory -Filter "*Tests.c" -File | ForEach-Object { $_.Name })
$unregistered = @($discoveredTests | Where-Object { $registeredTests -notcontains $_ })
$missing = @($registeredTests | Where-Object { -not (Test-Path (Join-Path $driverDirectory $_)) })

if ($unregistered.Count -gt 0) {
    Write-Host "[C-TEST] Suites non enregistrees (ajouter leurs dependances dans le manifeste) :" -ForegroundColor Red
    $unregistered | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
if ($missing.Count -gt 0) {
    Write-Host "[C-TEST] Fichiers de test references mais absents :" -ForegroundColor Red
    $missing | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}

$stateRoot = Join-Path ([IO.Path]::GetTempPath()) ("OpenFS-C-Tests-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $stateRoot -Force | Out-Null
$passed = 0

try {
    Push-Location $driverDirectory
    foreach ($suite in $suites) {
        $suiteDirectory = Join-Path $stateRoot $suite.Name
        New-Item -ItemType Directory -Path $suiteDirectory -Force | Out-Null
        $exePath = Join-Path $suiteDirectory ($suite.Name + ".exe")
        $objectPrefix = $suiteDirectory + "\"

        foreach ($source in $suite.Files) {
            if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
                throw "Source manquante pour la suite '$($suite.Name)' : $source"
            }
        }

        Write-Host "[C-TEST] Compilation : $($suite.Name)" -ForegroundColor Cyan
        $compilerArgs = @(
            "/nologo", "/std:c11", "/W4", "/WX",
            "/wd4100", "/wd4204", "/wd4214", "/wd4005", "/wd4310",
            "/DOPENFS_HOST_TEST", "/FI$shimPath", "/Fo$objectPrefix"
        ) + $suite.Files + @("/Fe:$exePath")

        & cl.exe @compilerArgs
        if ($LASTEXITCODE -ne 0) {
            throw "Compilation echouee : $($suite.Name) (code $LASTEXITCODE)"
        }

        Write-Host "[C-TEST] Execution : $($suite.Name)" -ForegroundColor Cyan
        & $exePath
        if ($LASTEXITCODE -ne 0) {
            throw "Execution echouee : $($suite.Name) (code $LASTEXITCODE)"
        }
        $passed++
    }

    Write-Host "[C-TEST OK] $passed/$($suites.Count) suites host C validees." -ForegroundColor Green
    exit 0
}
catch {
    Write-Host "[C-TEST FAIL] $_" -ForegroundColor Red
    exit 1
}
finally {
    if ((Get-Location).Path -eq (Resolve-Path $driverDirectory).Path) { Pop-Location }
    Remove-Item -LiteralPath $stateRoot -Recurse -Force -ErrorAction SilentlyContinue
}
