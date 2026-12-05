$files = Get-ChildItem -Recurse -File | Where-Object {
    $_.FullName -notmatch '\\(\.git|target|\.opencode|node_modules)\\' -and
    $_.Name -notmatch '^\.autopilot_'
} | ForEach-Object {
    $_.FullName.Substring((Get-Location).Path.Length + 1).Replace('\', '/')
} | Sort-Object

$existingNotes = @{}
if (Test-Path .\PROJECT_MAP.md) {
    Get-Content .\PROJECT_MAP.md | ForEach-Object {
        if ($_ -match '^- `([^`]+)`\s*(—\s*.+)$') {
            $existingNotes[$matches[1]] = " " + $matches[2]
        }
    }
}

$mapContent = @(
    "# PROJECT_MAP.md — Carte officielle des fichiers OpenFS",
    "",
    "> **REGLE OBLIGATOIRE POUR L'AGENT :**",
    "> 1. Lis ce fichier EN PREMIER avant de lire, modifier ou creer un fichier.",
    "> 2. Ne cree JAMAIS de sous-dossier invente (``ntfs/``, `opensfs/`, etc.).",
    "> 3. Des que tu crees un fichier, ajoute sa description ici (`- \`chemin/fichier\` — role`).",
    "",
    "## Fichiers du depot",
    ""
) + ($files | ForEach-Object {
    $note = if ($existingNotes.ContainsKey($_)) { $existingNotes[$_] } else { "" }
    "- ``$_``$note"
})

Set-Content -Path .\PROJECT_MAP.md -Value $mapContent -Encoding UTF8


