Set-Location "C:\Dev\OpenFS\OpenFS"
$Model = "ollama/qwen3-32k"
$LogFile = "C:\Dev\OpenFS\OpenFS\autopilot.log"
$PromptFile = "C:\Dev\OpenFS\OpenFS\.autopilot_prompt.txt"
$TimeoutSeconds = 420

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
    Write-Host "========================================================`n" -ForegroundColor Cyan
    Add-Content -Path $LogFile -Value "[$timestamp] START: $nextTask"

    $prompt = @"
Parle-moi uniquement en francais.
Regles strictes :
- Ne modifie JAMAIS ROADMAP_AUTOPILOT.md.
- N'utilise JAMAIS de boucle ('while', 'for') dans une commande shell. Lance chaque commande UNE SEULE FOIS.
- Lis d'abord les fichiers cibles dans crates/ et windows-driver/ avec 'Read', puis modifie-les avec 'Edit'.
- Utilise ';' (jamais '&&') dans PowerShell. Ne lance jamais Install-OpenFS-VMTest.ps1 ni un fichier .c directement.

Ta mission :
$nextTask

Ordre d'execution obligatoire :
1. Lis avec 'Read' les fichiers Rust et C concernes par cette etape.
2. Modifie le code Rust dans crates/ avec 'Edit' et ajoute les tests unitaires.
3. Lance UNE FOIS : 'cargo test --workspace --all-features; cargo clippy --workspace --all-targets --all-features -- -D warnings' et corrige les eventuelles erreurs.
4. Modifie le code C correspondant dans windows-driver/ (et le fichier *Tests.c associe) avec 'Edit'.
5. Ecris 2 lignes simples en francais dans PROGRESS.md avec 'Write', puis fais un court resume en francais (2-3 phrases).
"@

    Set-Content -Path $PromptFile -Value $prompt -Encoding UTF8

    $proc = Start-Process -FilePath "opencode" -ArgumentList @("run", "--model", $Model, "--auto", "--file", $PromptFile, "Lis les fichiers cibles, code la solution en Rust et C, teste avec cargo test une fois, et resume en francais.") -NoNewWindow -PassThru
    if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
        Write-Host "[TIMEOUT] Tour depasse 7 min, reprise au tour suivant..." -ForegroundColor Yellow
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        Get-Process -Name "opencode*", "cargo*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }

    if (Test-Path "PROGRESS.md") {
        Write-Host "`n[RESUME] $((Get-Content 'PROGRESS.md' -Raw).Trim())`n" -ForegroundColor Magenta
    }

    $codeChanged = git status --porcelain -- crates/ windows-driver/
    if ($codeChanged) {
        Write-Host "[VERIF] Execution reelle de cargo test & clippy..." -ForegroundColor Cyan
        cargo test --workspace --all-features
        $testOk = ($LASTEXITCODE -eq 0)
        cargo clippy --workspace --all-targets --all-features -- -D warnings
        $clippyOk = ($LASTEXITCODE -eq 0)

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

    Start-Sleep -Seconds 3
}
