Set-Location "C:\Dev\OpenFS"
$Model = "ollama/qwen2.5-coder:14b"
$LogFile = "C:\Dev\OpenFS\autopilot.log"

while ($true) {
    $roadmap = Get-Content "ROADMAP_AUTOPILOT.md" -Raw
    if ($roadmap -notmatch "- \[ \]") {
        Write-Host "`n[SUCCES] TOUTES LES 28 ETAPES D'OPENFS SECURE SONT TERMINEES !" -ForegroundColor Green
        break
    }

    $nextTask = ($roadmap -split "`n" | Where-Object { $_ -match "^- \[ \]" } | Select-Object -First 1).Trim()
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    Write-Host "`n========================================================" -ForegroundColor Cyan
    Write-Host "[$timestamp] DEMARRAGE : $nextTask" -ForegroundColor Cyan
    Write-Host "========================================================`n" -ForegroundColor Cyan
    Add-Content -Path $LogFile -Value "[$timestamp] START: $nextTask"

    $prompt = @"
Lis attentivement AGENTS.md, ARCHITECTURE_SPEC.md et ROADMAP_AUTOPILOT.md.
Ta mission unique pour cette session est d'implementer completement la premiere case non cochee '- [ ]' suivante :
$nextTask

Exigences techniques obligatoires :
1. Respecte strictement les structures binaires, l'endianness little-endian, les checksums CRC32C/BLAKE3 et la hierarchie de verrous decrits dans ARCHITECTURE_SPEC.md et AGENTS.md.
2. Zero prototype simplifie, zero stub vide, zero todo!(), gestion stricte des erreurs et liberation memoire noyau (NonPagedPoolNx / OPENFS_DEVICE_IO_TAG) sur chaque chemin d'erreur.
3. Ecris des tests unitaires et d'integration complets (Rust ET host C selon les fichiers touches) verifiant la parite bit-a-bit et les cas limites.
4. Execute 'cargo test --workspace --all-features', 'cargo clippy --workspace --all-targets --all-features -- -D warnings' et les tests host C. Corrige toute erreur ou warning jusqu'a ce que tout passe a 100 %.
5. Uniquement quand tout compile et passe tous les tests :
   - Remplace '- [ ]' par '- [x]' pour cette etape dans ROADMAP_AUTOPILOT.md.
   - Mets a jour PROGRESS.md (5 lignes max) avec un resume technique factuel.
   - Termine immediatement sans poser de question.
"@

    opencode run --model $Model $prompt

    git add -A
    git commit -m "autopilot: $nextTask" 2>$null

    Start-Sleep -Seconds 3
}
