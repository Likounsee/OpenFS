# Regles d'ingenierie OpenFS

## Architecture et edition
- Lis PROJECT_MAP.md, la mission de la roadmap et les fichiers sources/references concernes avant toute modification.
- Respecte les chemins existants. N'invente pas de modules, dossiers, formats disque ou API.
- Travaille sur une seule etape de roadmap a la fois. N'utilise aucun sous-agent.
- Lis un fichier avant de le modifier. Prefere des changements complets et coherents, sans reecriture inutile.
- N'ajoute aucun TODO, todo!(), unimplemented!() ou placeholder pour simuler une fonctionnalite terminee.
- Ne modifie jamais ROADMAP_AUTOPILOT.md, PROJECT_MAP.md ou PROGRESS.md : le superviseur les gere apres validation.
- Ne fais aucun commit, reset, clean ou push Git. Le superviseur gere les checkpoints et commits.
- Ne lance jamais Install-OpenFS-VMTest.ps1 et n'execute jamais un fichier .c directement.

## Perimetre
- Si la ligne de mission contient [NE PAS TOUCHER AU CODE RUST], modifie uniquement windows-driver/*.c, windows-driver/*.h et les tests host C.
- Sinon, modifie uniquement les composants crates/ et windows-driver/ explicitement concernes par la mission.
- Ne change pas Cargo.toml, Cargo.lock, les dependances ou l'architecture globale sans necessite demontree.
- Les sources C du pilote doivent rester compatibles WDK; les tests host C doivent rester user-space et utiliser OPENFS_HOST_TEST.

## Tests et compte rendu
- Ajoute des tests pour les comportements nouveaux et les regressions.
- Pour le C host, enregistre chaque nouveau fichier *Tests.c dans le manifeste scripts/run_c_host_tests.ps1 avec toutes ses dependances .c. Ne compile jamais un test inconnu seul.
- Lance les tests pertinents disponibles, sans pretendre avoir execute ceux qui ne le sont pas.
- Termine par un compte rendu court : fichiers modifies, comportement, tests executes et resultats.
- Ne lance pas de commandes shell longues ou de generations massives. Une etape, un objectif, des changements controles.

## Modele local
- Modele configure : Qwen 2.5 Coder 14B, contexte 32K. Le prompt est volontairement court; conserve le contexte pour le code et les erreurs utiles.
