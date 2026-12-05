$ErrorActionPreference = "Stop"

# Charger vcvars64.bat si cl.exe n'est pas encore dans le PATH
if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) {
    $vcvars = "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
    if (Test-Path $vcvars) {
        cmd.exe /c "`"$vcvars`" >nul 2>&1 && set" | ForEach-Object {
            if ($_ -match "^([^=]+)=(.*)$") {
                [System.Environment]::SetEnvironmentVariable($matches[1], $matches[2], "Process")
            }
        }
    }
}

if (-not (Get-Command cl.exe -ErrorAction SilentlyContinue)) {
    Write-Host "[C-TEST] cl.exe introuvable." -ForegroundColor Red
    exit 1
}

Push-Location "$PSScriptRoot\..\windows-driver"
try {
    $suites = @(
        @{ Name = "superblock";   Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSSuperblockTests.c") },
        @{ Name = "bitmap";       Files = @("OpenFSBitmap.c", "OpenFSBitmapTests.c") },
        @{ Name = "layout";       Files = @("OpenFSLayout.c", "OpenFSLayoutTests.c") },
        @{ Name = "volumestate";  Files = @("OpenFSVolumeState.c", "OpenFSVolumeStateTests.c") },
        @{ Name = "namespace";    Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSNamespace.c", "OpenFSNamespaceTests.c") },
        @{ Name = "extentmap";    Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSExtentMap.c", "OpenFSExtentMapTests.c") },
        @{ Name = "inventory";    Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSInventory.c", "OpenFSInventoryTests.c") },
        @{ Name = "writeplan";    Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSExtentMap.c", "OpenFSWritePlan.c", "OpenFSWritePlanTests.c") },
        @{ Name = "journal";      Files = @("OpenFSSuperblock.c", "OpenFSLayout.c", "OpenFSJournal.c", "OpenFSJournalTests.c") }
    )

    # Detecter automatiquement tout nouveau fichier *Tests.c ajoute par l'autopilot (ex: Etape 05)
    $knownTests = $suites | ForEach-Object { $_.Files[-1] }
    Get-ChildItem -Filter "*Tests.c" | Where-Object { $knownTests -notcontains $_.Name } | ForEach-Object {
        $suites += @{ Name = $_.BaseName; Files = @($_.Name) }
    }

    foreach ($s in $suites) {
        $exe = ".\_host_test_$($s.Name).exe"
        Remove-Item -Force -ErrorAction SilentlyContinue $exe, "*.obj"
        & cl.exe /nologo /std:c11 /W4 /WX /wd4100 /wd4204 /wd4214 /wd4005 /wd4310 /DOPENFS_HOST_TEST /FI..\scripts\msvc_host_shim.h @($s.Files) "/Fe:$exe"
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[C-TEST FAIL] Compilation echouee : $($s.Name)" -ForegroundColor Red
            exit 1
        }
        & $exe
        if ($LASTEXITCODE -ne 0) {
            Write-Host "[C-TEST FAIL] Execution echouee : $($s.Name)" -ForegroundColor Red
            exit 1
        }
        Remove-Item -Force -ErrorAction SilentlyContinue $exe, "*.obj"
    }
    Write-Host "[C-TEST OK] $($suites.Count) suites host C compilees et validees." -ForegroundColor Green
    exit 0
}
finally {
    Remove-Item -Force -ErrorAction SilentlyContinue ".\_host_test_*.exe", "*.obj"
    Pop-Location
}



