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
    $doneBefore = ([regex]::Matches($roadmapBefore, "- \[x\]")).Count
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host "[$timestamp] DEMARRAGE : $nextTask" -ForegroundColor Cyan
    Write-Host "========================================================`n" -ForegroundColor Cyan
    Add-Content -Path $LogFile -Value "[$timestamp] START: $nextTask"

    $prompt = @"
Parle-moi uniquement en francais.
Regles obligatoires :
- Lis AGENTS.md, ARCHITECTURE_SPEC.md et chaque fichier cible UNE SEULE FOIS en entier avec 'Read', puis code directement avec 'Edit'.
- Utilise 'Write' (jamais 'Edit') pour ecrire 2 lignes simples en francais dans PROGRESS.md.
- Ne lance JAMAIS Install-OpenFS-VMTest.ps1 et n'execute JAMAIS un fichier .c directement. Suis la commande de compilation C indiquee dans AGENTS.md.
- Utilise ';' (jamais '&&') dans PowerShell.

Ta mission :
$nextTask

Etapes :
1. Code la partie Rust et verifie avec 'cargo test --workspace --all-features' et 'cargo clippy --workspace --all-targets --all-features -- -D warnings'.
2. Code la partie C dans windows-driver/ et lance les tests host C comme indique dans AGENTS.md.
3. Ecris 2 lignes simples en francais dans PROGRESS.md avec 'Write'.
4. Si tout passe, coche '- [x]' dans ROADMAP_AUTOPILOT.md et fais-moi un petit resume en francais (2-3 phrases).
"@

    Set-Content -Path $PromptFile -Value $prompt -Encoding UTF8

    $proc = Start-Process -FilePath "opencode" -ArgumentList @("run", "--model", $Model, "--auto", "--file", $PromptFile, "Fais la mission en francais et explique-moi simplement ce que tu as fait a la fin.") -NoNewWindow -PassThru
    if (-not $proc.WaitForExit($TimeoutSeconds * 1000)) {
        Write-Host "[TIMEOUT] Tour depasse 7 min, reprise au tour suivant..." -ForegroundColor Yellow
        Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue
        Get-Process -Name "opencode*" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }

    if (Test-Path "PROGRESS.md") {
        Write-Host "`n[RESUME] $((Get-Content 'PROGRESS.md' -Raw).Trim())`n" -ForegroundColor Magenta
    }

    $roadmapAfter = Get-Content "ROADMAP_AUTOPILOT.md" -Raw
    $doneAfter = ([regex]::Matches($roadmapAfter, "- \[x\]")).Count

    if ($doneAfter -gt $doneBefore) {
        try {
            $safeMsg = ($nextTask -replace '"', "'")
            git add -A
            git commit -m "autopilot: $safeMsg" 2>$null
            Write-Host "[GIT] Sauvegarde locale OK : $safeMsg" -ForegroundColor Green
            Add-Content -Path $LogFile -Value "[$timestamp] COMMIT: $safeMsg"
        } catch {}
    }

    Start-Sleep -Seconds 3
}
