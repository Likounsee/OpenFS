Set-Location "C:\Dev\OpenFS\OpenFS"
$Model = "ollama/qwen3-32k"
$LogFile = "C:\Dev\OpenFS\OpenFS\autopilot.log"
$PromptFile = "C:\Dev\OpenFS\OpenFS\.autopilot_prompt.txt"
$TimeoutSeconds = 600

while ($true) {
    $roadmapBefore = Get-Content "ROADMAP_AUTOPILOT.md" -Raw
    if ($roadmapBefore -notmatch "- \[ \]") {
        Write-Host "`n[SUCCES] TOUTES LES 28 ETAPES SONT TERMINEES !" -ForegroundColor Green
        break
    }

    $nextTask = ($roadmapBefore -split "`n" | Where-Object { $_ -match "^- \[ \]" } | Select-Object -First 1).Trim()
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host "[$timestamp] DEMARRAGE : $nextTask" -ForegroundColor Cyan
    & .\update_project_map.ps1
    Write-Host "========================================================`n" -ForegroundColor Cyan
    Add-Content -Path $LogFile -Value "[$timestamp] START: $nextTask"

    $prompt = @"
Parle-moi uniquement en francais. Tu es en execution autonome sans utilisateur : NE POSE AUCUNE QUESTION, N'UTILISE JAMAIS l'outil 'Task' ni de sous-agent, ecris le code toi-meme directement.

Regles strictes :
- Interdiction d'utiliser 'Task' ou un sous-agent.
- Ne modifie JAMAIS ROADMAP_AUTOPILOT.md.
- Si un fichier cite n'existe pas ('File not found'), cree-le directement avec 'Write' (et ajoute 'pub mod ...;' dans lib.rs) ou utilise le fichier existant correspondant dans windows-driver/ (ex: OpenFSExtentMap.c/.h).
- N'utilise JAMAIS de boucle ('while', 'for') dans une commande shell.
- Utilise ';' (jamais '&&') dans PowerShell. Ne lance jamais Install-OpenFS-VMTest.ps1 ni un fichier .c directement.

Ta mission :
$nextTask

Ordre d'execution obligatoire :
1. Lis les fichiers concernes dans crates/ et windows-driver/ avec 'Read'.
2. Ecris directement le code Rust complet dans crates/ avec 'Write' ou 'Edit' (sans 'todo!()') et ses tests unitaires.
3. Lance UNE FOIS : 'cargo test --workspace --all-features --quiet; cargo clippy --workspace --all-targets --all-features -- -D warnings' et corrige toutes les erreurs.
4. Ecris directement le code C correspondant dans windows-driver/ (et le fichier de tests C associe).
5. Ecris 2 lignes simples en francais dans PROGRESS.md avec 'Write', puis fais un court resume en francais (2-3 phrases).
"@

    Set-Content -Path $PromptFile -Value $prompt -Encoding UTF8

    $proc = Start-Process -FilePath "opencode" -ArgumentList @("run", "--model", $Model, "--auto", "--file", $PromptFile, "--file", "PROJECT_MAP.md", "N'utilise pas de sous-agent Task. Respecte strictement les chemins exacts de PROJECT_MAP.md (n'invente jamais de sous-dossier like ntfs/ ou opensfs/). Ecris un fichier a la fois (max 2 outils par tour), lance cargo test et clippy avec ; (pas &&), et resume en francais.") -NoNewWindow -PassThru
    if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
        Write-Host "[TIMEOUT] Tour depasse 10 min, reprise au tour suivant..." -ForegroundColor Yellow
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        Get-Process -Name "opencode*", "cargo*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }

    if (Test-Path "PROGRESS.md") {
        Write-Host "`n[RESUME] $((Get-Content 'PROGRESS.md' -Raw).Trim())`n" -ForegroundColor Magenta
    }

    $codeChanged = git status --porcelain -- crates/ windows-driver/
    if ($codeChanged) {
        Write-Host "[VERIF] Verification cargo test & clippy (log -> .autopilot_test.log)..." -ForegroundColor Cyan
        cargo test --workspace --all-features *> .autopilot_test.log
        $testOk = ($LASTEXITCODE -eq 0)
        cargo clippy --workspace --all-targets --all-features -- -D warnings *>> .autopilot_test.log
        $clippyOk = ($LASTEXITCODE -eq 0)
        Select-String -Path .autopilot_test.log -Pattern "^test result:" | ForEach-Object {
            $c = if ($_.Line -match "0 failed") { "Green" } else { "Red" }
            Write-Host ("  " + $_.Line.Trim()) -ForegroundColor $c
        }
        if ($testOk -and $clippyOk) {
            Write-Host "[VERIF OK] Compilation, tests et Clippy 100% verts." -ForegroundColor Green
        } else {
            Select-String -Path .autopilot_test.log -Pattern "^error(\[E\d+\])?:|FAILED|panicked at" | Select-Object -First 15 | ForEach-Object { Write-Host ("  " + $_.Line.Trim()) -ForegroundColor Yellow }
        }

        if ($testOk -and $clippyOk) {
            $escaped = [regex]::Escape($nextTask)
            $checked = $nextTask -replace "^- \[ \]", "- [x]"
            $updatedRoadmap = $roadmapBefore -replace $escaped, $checked
            Set-Content -Path "ROADMAP_AUTOPILOT.md" -Value $updatedRoadmap -Encoding UTF8

            $safeMsg = ($nextTask -replace '"', "'")
            git add -A
            git commit -m "autopilot: $safeMsg" 2>$null
            Write-Host "[VALIDE & COMMIT] Tests 100% verts pour : $safeMsg" -ForegroundColor Green
            Add-Content -Path $LogFile -Value "[$timestamp] COMMIT: $safeMsg"
        } else {
            Write-Host "[ECHEC VERIF] cargo test ou clippy en erreur : etape NON validee, reprise au tour suivant." -ForegroundColor Red
        }
    } else {
        Write-Host "[INFO] Aucun fichier modifie dans crates/ ou windows-driver/, reprise au tour suivant." -ForegroundColor Yellow
    }

    Write-Host "`n[PAUSE 15s] Copie les logs si besoin avant nettoyage de l'ecran..." -ForegroundColor DarkGray
    Start-Sleep -Seconds 15
    Clear-Host
}






