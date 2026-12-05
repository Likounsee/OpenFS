$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

# Qwen 3 14B local, fenetre 32K configuree dans opencode.json.
$Model = "ollama/qwen3-32k"
$TimeoutSeconds = 1200
$MaxAttemptsPerStep = 3
$StateDirectory = Join-Path $env:LOCALAPPDATA "OpenFS\Autopilot"
New-Item -ItemType Directory -Path $StateDirectory -Force | Out-Null
$LogFile = Join-Path $StateDirectory "autopilot.log"
$PromptFile = Join-Path $StateDirectory "task.txt"
$ValidationLog = Join-Path $StateDirectory "validation.log"

function Write-Log([string]$Message) {
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message"
    Add-Content -LiteralPath $LogFile -Value $line
    Write-Host $line
}

function Get-GitOutput([string[]]$Arguments) {
    $output = & git @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Commande git echouee : git $($Arguments -join ' ')" }
    return @($output)
}

function Restore-CleanCheckpoint([string]$Commit) {
    Write-Log "Restauration du checkpoint $Commit."
    & git restore --source=$Commit --staged --worktree -- .
    if ($LASTEXITCODE -ne 0) { throw "Echec de restauration Git." }
    & git clean -fd -- .
    if ($LASTEXITCODE -ne 0) { throw "Echec du nettoyage des fichiers non suivis." }
}

$lastTask = ""
$attempts = 0
$lastDiagnostic = ""

while ($true) {
    $branch = (Get-GitOutput @("branch", "--show-current") | Select-Object -First 1).Trim()
    if ($branch -ne "OpenFS") {
        throw "Branche active '$branch'. Cet autopilot est verrouille sur la branche OpenFS."
    }

    $dirty = @(Get-GitOutput @("status", "--porcelain"))
    if ($dirty.Count -gt 0) {
        Write-Host "Arret : le depot doit etre propre avant le demarrage. Aucun fichier ne sera ecrase." -ForegroundColor Red
        $dirty | ForEach-Object { Write-Host "  $_" }
        exit 2
    }

    $baseCommit = (Get-GitOutput @("rev-parse", "HEAD") | Select-Object -First 1).Trim()
    $roadmapPath = Join-Path $PSScriptRoot "ROADMAP_AUTOPILOT.md"
    $roadmap = [System.IO.File]::ReadAllText($roadmapPath)
    $nextTask = ($roadmap -split '\r?\n' | Where-Object { $_ -match '^- \[ \]' } | Select-Object -First 1)

    if (-not $nextTask) {
        Write-Log "Toutes les etapes de la roadmap sont cochees."
        break
    }

    if ($nextTask -ne $lastTask) {
        $lastTask = $nextTask
        $attempts = 0
        $lastDiagnostic = ""
    }
    $attempts++
    if ($attempts -gt $MaxAttemptsPerStep) {
        Write-Log "Arret apres $MaxAttemptsPerStep echecs sur la meme etape : $nextTask"
        break
    }

    $rustProtected = $nextTask -match '\[NE PAS TOUCHER AU CODE RUST'
    $scope = if ($rustProtected) { "windows-driver/*.c, windows-driver/*.h, tests host C et scripts/run_c_host_tests.ps1 si une nouvelle suite est ajoutee." } else { "crates/ et windows-driver/ selon la mission; scripts/run_c_host_tests.ps1 uniquement si une nouvelle suite C est ajoutee." }
    $diagnosticBlock = ""
    if ($lastDiagnostic) {
        $diagnosticBlock = [Environment]::NewLine + "Diagnostic precedent (corrige-le, ne le repete pas) :" + [Environment]::NewLine + $lastDiagnostic
    }

    # Prompt court : Qwen 3 14B utilise une fenetre de 32K, sans historique inutile.
    $prompt = @"
Francais. Une seule etape, sans question ni sous-agent. Lis PROJECT_MAP.md et les fichiers sources utiles avant toute edition.
TACHE : $nextTask
PERIMETRE : $scope
REGLES : aucun changement de roadmap, aucun commit/push Git, aucun fichier invente hors arborescence. Pas de TODO/unimplemented. Modifications minimales mais completes; tests associes obligatoires. Ne reecris pas un fichier sans necessite.
Lance les tests pertinents si possible. Le superviseur executera fmt, tests Rust, Clippy et toutes les suites host C. Ne declare jamais une validation non executee.
Resume bref : fichiers modifies, comportement, tests executes et resultats.
$diagnosticBlock
"@
    [System.IO.File]::WriteAllText($PromptFile, $prompt, (New-Object System.Text.UTF8Encoding($false)))
    Remove-Item -LiteralPath $ValidationLog -Force -ErrorAction SilentlyContinue
    Write-Log "Debut tentative $attempts/$MaxAttemptsPerStep : $nextTask"

    $arguments = 'run --model "' + $Model + '" --auto --file "' + $PromptFile + '" --file "PROJECT_MAP.md"'
    $process = Start-Process -FilePath "opencode" -ArgumentList $arguments -NoNewWindow -PassThru
    $agentTimedOut = -not $process.WaitForExit($TimeoutSeconds * 1000)
    if ($agentTimedOut) {
        Write-Log "Timeout apres $TimeoutSeconds secondes; arret du seul arbre OpenCode."
        & taskkill.exe /PID $process.Id /T /F | Out-Null
        $agentExitCode = 124
    } else {
        $process.Refresh()
        $agentExitCode = $process.ExitCode
    }

    $headAfterAgent = (Get-GitOutput @("rev-parse", "HEAD") | Select-Object -First 1).Trim()
    if ($headAfterAgent -ne $baseCommit) {
        Write-Log "ERREUR : l'agent a modifie HEAD malgre l'interdiction. Arret sans rollback de commit."
        exit 3
    }

    $trackedChanges = @(Get-GitOutput @("diff", "--name-only"))
    $stagedChanges = @(Get-GitOutput @("diff", "--cached", "--name-only"))
    $newFiles = @(Get-GitOutput @("ls-files", "--others", "--exclude-standard"))
    $changedPaths = @($trackedChanges + $stagedChanges + $newFiles | Where-Object { $_ } | Sort-Object -Unique)
    $allowed = @($changedPaths | Where-Object {
        if ($rustProtected) { $_.StartsWith("windows-driver/") -or $_ -eq "scripts/run_c_host_tests.ps1" }
        else { $_.StartsWith("windows-driver/") -or $_.StartsWith("crates/") -or $_ -eq "scripts/run_c_host_tests.ps1" }
    })
    $outsideScope = @($changedPaths | Where-Object { $allowed -notcontains $_ })
    $hasCodeChanges = @($allowed | Where-Object { $_ -match '^(crates|windows-driver)/' }).Count -gt 0

    $validationOk = $false
    if ($agentExitCode -eq 0 -and $hasCodeChanges -and $outsideScope.Count -eq 0) {
        Write-Log "Validation : cargo fmt."
        & cargo fmt --all -- --check *> $ValidationLog
        $fmtOk = ($LASTEXITCODE -eq 0)

        Write-Log "Validation : cargo test."
        & cargo test --workspace --all-features *>> $ValidationLog
        $testOk = ($LASTEXITCODE -eq 0)

        Write-Log "Validation : cargo clippy."
        & cargo clippy --workspace --all-targets --all-features -- -D warnings *>> $ValidationLog
        $clippyOk = ($LASTEXITCODE -eq 0)

        Write-Log "Validation : suites C host MSVC."
        & (Join-Path $PSScriptRoot "scripts\run_c_host_tests.ps1") *>> $ValidationLog
        $cOk = ($LASTEXITCODE -eq 0)

        $validationOk = $fmtOk -and $testOk -and $clippyOk -and $cOk
        Write-Log "Resultats : fmt=$fmtOk tests=$testOk clippy=$clippyOk hostC=$cOk."
    } else {
        Write-Log "Validation refusee : exit=$agentExitCode code=$hasCodeChanges hors-perimetre=$($outsideScope.Count)."
    }

    if ($validationOk) {
        $checkedTask = $nextTask -replace '^- \[ \]', '- [x]'
        $updatedRoadmap = $roadmap.Replace($nextTask, $checkedTask)
        [System.IO.File]::WriteAllText($roadmapPath, $updatedRoadmap, (New-Object System.Text.UTF8Encoding($false)))

        & (Join-Path $PSScriptRoot "update_project_map.ps1")

        $progressPath = Join-Path $PSScriptRoot "PROGRESS.md"
        $progressLine = "Etape validee le $(Get-Date -Format 'yyyy-MM-dd HH:mm') : $($nextTask -replace '^- \[ \] ', '')."
        Add-Content -LiteralPath $progressPath -Value ([Environment]::NewLine + $progressLine + [Environment]::NewLine + "Validation : fmt, tests Rust, Clippy et host C.")
        & git add -- crates/ windows-driver/ scripts/run_c_host_tests.ps1 ROADMAP_AUTOPILOT.md PROJECT_MAP.md PROGRESS.md
        if ($LASTEXITCODE -ne 0) {
            Restore-CleanCheckpoint $baseCommit
            throw "git add a echoue."
        }

        $stepLabel = if ($nextTask -match 'Etape \d+') { $matches[0] } else { "step" }
        & git commit -m "autopilot: $stepLabel validated"
        if ($LASTEXITCODE -ne 0) {
            Restore-CleanCheckpoint $baseCommit
            throw "Commit de l'etape validee impossible."
        }

        Write-Log "ETAPE VALIDEE ET COMMITTEE : $stepLabel."
        $lastTask = ""
        $attempts = 0
        $lastDiagnostic = ""
    } else {
        Restore-CleanCheckpoint $baseCommit
        if (Test-Path $ValidationLog) {
            $lastDiagnostic = (Get-Content -LiteralPath $ValidationLog -Tail 35) -join [Environment]::NewLine
        } else {
            $lastDiagnostic = "OpenCode exit=$agentExitCode; changements=$($changedPaths -join ', '); hors-perimetre=$($outsideScope -join ', ')."
        }
        if ($lastDiagnostic.Length -gt 1800) {
            $lastDiagnostic = $lastDiagnostic.Substring($lastDiagnostic.Length - 1800)
        }
        Write-Log "Etape non validee; modifications restaurees. Nouvelle tentative avec diagnostic compact."
        Start-Sleep -Seconds 10
    }
}
