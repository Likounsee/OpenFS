$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot

$files = Get-ChildItem -Recurse -File | Where-Object {
    $_.FullName -notmatch '\\(\.git|target|\.opencode|node_modules)\\' -and
    $_.Name -notmatch '^\.autopilot_'
} | ForEach-Object {
    $_.FullName.Substring((Get-Location).Path.Length + 1).Replace('\', '/')
} | Sort-Object

$existingNotes = @{}
if (Test-Path .\PROJECT_MAP.md) {
    Get-Content .\PROJECT_MAP.md | ForEach-Object {
        if ($_ -match '^- \x60([^\x60]+)\x60\s*(—\s*.+)$') {
            $existingNotes[$matches[1]] = " " + $matches[2]
        }
    }
}

$mapContent = @(
    "# PROJECT_MAP.md — Carte officielle des fichiers OpenFS",
    "",
    "> **REGLE OBLIGATOIRE POUR L'AGENT :**",
    "> 1. Lis ce fichier avant de modifier le code.",
    "> 2. Ne cree aucun sous-dossier non prevu par l'architecture.",
    "> 3. L'autopilot met a jour cette carte apres validation d'une etape.",
    "",
    "## Fichiers du depot",
    ""
) + ($files | ForEach-Object {
    $note = if ($existingNotes.ContainsKey($_)) { $existingNotes[$_] } else { "" }
    ('- ' + [char]96 + $_ + [char]96 + $note)
})

[System.IO.File]::WriteAllLines(
    (Join-Path $PSScriptRoot "PROJECT_MAP.md"),
    $mapContent,
    (New-Object System.Text.UTF8Encoding($false))
)
