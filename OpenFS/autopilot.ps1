# === GUARDRAILS_OPENFS_START ===
$MaxAttemptsPerStep = 3
$GuardrailLogPath = Join-Path $PSScriptRoot "autopilot_guardrails.log"

function Write-GuardrailEvent {
    param([string]$Text)
    $entry = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Text
    Write-Output $entry
    Add-Content -LiteralPath $GuardrailLogPath -Value $entry -Encoding UTF8
}

function Get-OutsideScopeFiles {
    param(
        [string[]]$ChangedPaths,
        [bool]$StrictCOnly
    )
    if (-not $StrictCOnly) { return @() }
    return @($ChangedPaths | Where-Object {
        $_ -match "^crates/" -or ($_ -notmatch "^windows-driver/" -and $_ -ne "scripts/run_c_host_tests.ps1")
    })
}
# === GUARDRAILS_OPENFS_END ===
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

# Qwen 2.5 Coder 14B local : contexte 32K, generation maximale configuree a 8K.
$Model = "ollama/qwen2.5-coder:14b"
$TimeoutSeconds = 1200
$MaxAttemptsPerStep = 3
$RemoteBranch = "origin/OpenFS"
$StateDirectory = Join-Path $env:LOCALAPPDATA "OpenFS\Autopilot"
New-Item -ItemType Directory -Path $StateDirectory -Force | Out-Null
$LogFile = Join-Path $StateDirectory "autopilot.log"
$PromptFile = Join-Path $StateDirectory "task.txt"
$ValidationLog = Join-Path $StateDirectory "validation.log"

# Empeche Git de demander interactivement un mot de passe/token en absence de reseau.
$env:GIT_TERMINAL_PROMPT = "0"

function Write-Log([string]$Message) {
    $line = "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message"
    Add-Content -LiteralPath $LogFile -Value $line
    Write-Host $line
}

function Invoke-GitCapture([string[]]$Arguments) {
    # Windows PowerShell 5.1 transforme parfois stderr des executables natifs
    # en ErrorRecord bloquants lorsque ErrorActionPreference vaut Stop.
    # On neutralise ce comportement uniquement pendant l'appel Git, puis on
    # controle explicitement son code de sortie.
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = "Continue"
        $output = @(& git @Arguments 2>&1)
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }

    return [pscustomobject]@{
        Output = @($output | ForEach-Object { [string]$_ })
        ExitCode = $exitCode
    }
}

function Get-GitOutput([string[]]$Arguments) {
    $result = Invoke-GitCapture $Arguments
    if ($result.ExitCode -ne 0) { throw "Commande git echouee : git $($Arguments -join ' ')" }
    return @($result.Output)
}

function Restore-CleanCheckpoint([string]$Commit) {
    Write-Log "Restauration du checkpoint $Commit."
    $restore = Invoke-GitCapture @("restore", "--source=$Commit", "--staged", "--worktree", "--", ".")
    if ($restore.ExitCode -ne 0) {
        $details = ($restore.Output -join [Environment]::NewLine)
        throw "Echec de restauration Git (exit=$($restore.ExitCode)) : $details"
    }
    $clean = Invoke-GitCapture @("clean", "-fd", "--", ".")
    if ($clean.ExitCode -ne 0) {
        $details = ($clean.Output -join [Environment]::NewLine)
        throw "Echec du nettoyage des fichiers non suivis (exit=$($clean.ExitCode)) : $details"
    }
}

function Sync-RemoteIfAvailable {
    # Toute la production et les validations restent locales. Le reseau ne sert
    # qu'a recuperer/publier les commits deja sauvegardes localement.
    $fetch = Invoke-GitCapture @("-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=15", "fetch", "origin", "OpenFS")
    if ($fetch.ExitCode -ne 0) {
        Write-Log "Reseau distant indisponible ou fetch refuse; poursuite hors ligne. Les commits restent locaux."
        return $false
    }

    $remoteRef = Invoke-GitCapture @("show-ref", "--verify", "--quiet", "refs/remotes/$RemoteBranch")
    if ($remoteRef.ExitCode -ne 0) {
        Write-Log "Reference distante $RemoteBranch introuvable; poursuite locale sans synchronisation."
        return $false
    }

    $comparison = Invoke-GitCapture @("rev-list", "--left-right", "--count", "HEAD...$RemoteBranch")
    $counts = $comparison.Output
    if ($comparison.ExitCode -ne 0 -or -not $counts) {
        Write-Log "Impossible de comparer la branche distante; poursuite locale."
        return $false
    }

    $parts = @(([string]$counts).Trim() -split '\s+')
    if ($parts.Count -ne 2) {
        Write-Log "Reponse Git inattendue lors de la comparaison distante; poursuite locale."
        return $false
    }

    $ahead = [int]$parts[0]
    $behind = [int]$parts[1]

    if ($behind -gt 0) {
        Write-Log "$behind commit(s) distant(s) a recuperer; tentative de rebase sans merge."
        $rebase = Invoke-GitCapture @("rebase", $RemoteBranch)
        if ($rebase.ExitCode -ne 0) {
            [void](Invoke-GitCapture @("rebase", "--abort"))
            Write-Log "Rebase impossible (conflit ou erreur). Aucun commit local supprime; developpement local continue."
            return $false
        }
    }

    $comparison = Invoke-GitCapture @("rev-list", "--left-right", "--count", "HEAD...$RemoteBranch")
    $counts = $comparison.Output
    if ($comparison.ExitCode -ne 0 -or -not $counts) {
        Write-Log "Comparaison apres rebase impossible; commits conserves localement."
        return $false
    }
    $parts = @(([string]$counts).Trim() -split '\s+')
    $ahead = [int]$parts[0]

    if ($ahead -gt 0) {
        Write-Log "$ahead commit(s) local(aux) a publier."
        $push = Invoke-GitCapture @("-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=15", "push", "origin", "HEAD:refs/heads/OpenFS")
        if ($push.ExitCode -ne 0) {
            Write-Log "Push impossible; commits conserves localement. Nouvelle tentative au prochain cycle."
            return $false
        }
        Write-Log "Synchronisation distante reussie."
    } else {
        Write-Log "Branche locale synchronisee avec origin/OpenFS."
    }

    return $true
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

    # Le fetch/pull n'est jamais un pre-requis. En cas de coupure, on continue.
    [void](Sync-RemoteIfAvailable)

    $baseCommit = (Get-GitOutput @("rev-parse", "HEAD") | Select-Object -First 1).Trim()
    $roadmapPath = Join-Path $PSScriptRoot "ROADMAP_ATOMIC.md"
    $roadmap = [System.IO.File]::ReadAllText($roadmapPath)
    # Accepte les fins de ligne Windows, Unix et les anciens CR isoles de la feuille de route.
    $nextTask = ($roadmap -split '\r\n|\n|\r' | Where-Object { $_ -match '^- \[ \]' } | Select-Object -First 1)

    if (-not $nextTask) {
        Write-Log "Toutes les etapes de la feuille de route sont terminees."
        break
    }

    $rustProtected = $nextTask -match '\[SCOPE:C_ONLY\]|\[NE PAS TOUCHER AU CODE RUST'
    $taskDisplay = $nextTask -replace '^\- \[ \]\s*', ''
    $taskDisplay = $taskDisplay -replace '\s*\[SCOPE:C_ONLY\]\s*$', ''
    $taskDisplay = $taskDisplay -replace '\s*\[NE PAS TOUCHER AU CODE RUST[^\]]*\]\s*$', ''
    $taskDisplay = $taskDisplay -replace '\*\*', ''
    $taskDisplay = $taskDisplay.Replace([string][char]96, '')
    $taskDisplay = $taskDisplay.Trim()

    if ($nextTask -ne $lastTask) {
        $lastTask = $nextTask
        $attempts = 0
        $lastDiagnostic = ""
    }
    $attempts++
    if ($attempts -gt $MaxAttemptsPerStep) {
        Write-Log "Arret apres $MaxAttemptsPerStep tentatives sur la meme etape : $taskDisplay"
        break
    }

    $scope = if ($rustProtected) { "Uniquement windows-driver/*.c, windows-driver/*.h, tests host C et scripts/run_c_host_tests.ps1 si une nouvelle suite est ajoutee." } else { "crates/ et windows-driver/ selon la mission; scripts/run_c_host_tests.ps1 uniquement si une nouvelle suite C est ajoutee." }
    $diagnosticBlock = ""
    if ($lastDiagnostic) {
        $diagnosticBlock = [Environment]::NewLine + "Diagnostic precedent (corrige-le, ne le repete pas) :" + [Environment]::NewLine + $lastDiagnostic
    }

    $prompt = @"
Francais. Une seule etape, sans question ni sous-agent. Lis PROJECT_MAP.md et les fichiers sources utiles avant toute edition.
MISSION : $taskDisplay
PERIMETRE : $scope
REGLES : aucun changement de roadmap, aucun commit/push Git, aucun fichier invente hors arborescence. Pas de TODO/unimplemented. Modifications minimales mais completes; tests associes obligatoires. Ne reecris pas un fichier sans necessite.
Lance les tests pertinents si possible. Le superviseur executera fmt, tests Rust, Clippy et toutes les suites host C. Ne declare jamais une validation non executee.
Resume bref : fichiers modifies, comportement, tests executes et resultats.
$diagnosticBlock
"@
    [System.IO.File]::WriteAllText($PromptFile, $prompt, (New-Object System.Text.UTF8Encoding($false)))
    Remove-Item -LiteralPath $ValidationLog -Force -ErrorAction SilentlyContinue
    Write-Host ""
    Write-Host "============================================================" -ForegroundColor DarkCyan
    Write-Host "  OPENFS AUTOPILOT  |  DEVELOPPEMENT" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor DarkCyan
    Write-Host "  Mission   : $taskDisplay" -ForegroundColor White
    Write-Host "  Tentative : $attempts / $MaxAttemptsPerStep" -ForegroundColor Gray
    Write-Host "  Perimetre : $scope" -ForegroundColor Gray
    Write-Host "------------------------------------------------------------" -ForegroundColor DarkCyan
    Write-Log "Demarrage de la tentative $attempts/$MaxAttemptsPerStep."

    # Le message positionnel doit preceder --file : cette option accepte un tableau
    # et peut absorber les arguments positionnels places apres le dernier --file.
    $arguments = 'run --model "' + $Model + '" --auto "Lis le prompt de tache joint ainsi que PROJECT_MAP.md, puis execute strictement la mission." --file "' + $PromptFile + '" --file "PROJECT_MAP.md"'
    Write-Host "  Analyse et implementation en cours avec le modele local..." -ForegroundColor Yellow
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

    Write-Log "Agent termine avec le code de sortie $agentExitCode."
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
        $progressLine = "Etape validee le $(Get-Date -Format 'yyyy-MM-dd HH:mm') : $taskDisplay."
        Add-Content -LiteralPath $progressPath -Value ([Environment]::NewLine + $progressLine + [Environment]::NewLine + "Validation : fmt, tests Rust, Clippy et host C.")
        $gitAdd = Invoke-GitCapture @("add", "--", "crates/", "windows-driver/", "scripts/run_c_host_tests.ps1", "ROADMAP_ATOMIC.md", "PROJECT_MAP.md", "PROGRESS.md")
        if ($gitAdd.ExitCode -ne 0) {
            Restore-CleanCheckpoint $baseCommit
            throw "git add a echoue."
        }

        $stepNumber = [regex]::Match($taskDisplay, '\d{2}').Value
        $stepLabel = if ($stepNumber) { "etape $stepNumber" } else { "etape" }
        $gitCommit = Invoke-GitCapture @("commit", "-m", "autopilot : $stepLabel validee")
        if ($gitCommit.ExitCode -ne 0) {
            Restore-CleanCheckpoint $baseCommit
            throw "Commit de l'etape validee impossible."
        }

        Write-Log "ETAPE VALIDEE ET COMMITTEE LOCALEMENT : $stepLabel."
        [void](Sync-RemoteIfAvailable)
        $lastTask = ""
        $attempts = 0
        $lastDiagnostic = ""
    } else {
        Restore-CleanCheckpoint $baseCommit
        if (Test-Path $ValidationLog) {
            $allLines = @(Get-Content -LiteralPath $ValidationLog)
            $keyErrors = @($allLines | Where-Object {
                $_ -match '(\berror\b|error\[E\d+\]|error C\d+:|FAILED\b|panicked at|\[C-TEST FAIL\]|Compilation echouee|Execution echouee)'
            } | Select-Object -Unique | Select-Object -Last 25)
            $tailLines = @($allLines | Select-Object -Last 20)
            $combined = @()
            if ($keyErrors.Count -gt 0) {
                $combined += "Erreurs cles detectees :"
                $combined += $keyErrors
            }
            if ($tailLines.Count -gt 0) {
                $combined += "Fin du journal de validation :"
                $combined += $tailLines
            }
            $lastDiagnostic = ($combined -join [Environment]::NewLine)
        } else {
            $lastDiagnostic = "OpenCode exit=$agentExitCode; changements=$($changedPaths -join ', '); hors-perimetre=$($outsideScope -join ', ')."
        }
        if ($lastDiagnostic.Length -gt 2400) {
            $lastDiagnostic = $lastDiagnostic.Substring($lastDiagnostic.Length - 2400)
        }
        Write-Log "Etape non validee; modifications restaurees. Nouvelle tentative avec diagnostic compact."
        Start-Sleep -Seconds 10
    }
}
