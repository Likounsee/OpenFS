# Regles d'ingenierie OpenFS Secure (OBLIGATOIRE)
- **INTERDICTION DES SOUS-AGENTS :** N'utilise JAMAIS l'outil Task et ne delegue JAMAIS a un sous-agent (General Agent). Ecris toi-meme le code directement dans les fichiers avec Write et Edit.
- **MODE AUTONOME NON-INTERACTIF :** Ne pose JAMAIS de question et ne propose JAMAIS de choix. Agis directement.
- **FICHIERS MANQUANTS :** Si un fichier mentionne dans la tache n'existe pas (File not found), cree-le directement avec Write (et declare pub mod ...; dans lib.rs) ou modifie le fichier existant correspondant dans windows-driver/ (ex: OpenFSExtentMap.c/.h).
- **INTERDICTION ABSOLUE :** Ne touche JAMAIS a ROADMAP_AUTOPILOT.md. Ne lance JAMAIS Install-OpenFS-VMTest.ps1, n'execute JAMAIS un fichier .c directement, et n'utilise JAMAIS de boucle (while, or) dans le shell.
- **Edition :** Lis chaque fichier existant avec Read avant Edit. Utilise Write pour creer un fichier ou mettre a jour PROGRESS.md.
- **PowerShell :** Utilise ; (jamais &&). Zero 	odo!(), zero unimplemented!().

## Carte du projet (PROJECT_MAP.md) — OBLIGATOIRE
- **Avant toute action sur les fichiers :** Lis PROJECT_MAP.md pour connaitre l'arborescence exacte du depot. N'invente jamais de sous-dossiers (windows-driver/ntfs/, windows-driver/opensfs/, etc.).
- **Apres chaque creation de fichier :** Mets a jour PROJECT_MAP.md en ajoutant une description a cote du nouveau fichier (- \chemin/fichier\ — role).
- **Shell Windows :** Utilise toujours ; comme separateur de commandes PowerShell (jamais &&).

## Regle d'execution des outils (ANTI-TIMEOUT / ANTI-BOUCLE)
- **Un seul fichier a la fois :** N'emets JAMAIS plus de 2 appels Write ou Edit dans le meme tour de reponse (sinon la limite de tokens de sortie coupe la reponse).
- **Prefere Write complet** sur les petits fichiers plutot que de multiples Edit en chaine.

## Compilation et tests host C (windows-driver/)
- Chaque suite de test host C (*Tests.c) est compilee en mode user-space avec la macro -DOPENFS_HOST_TEST (ex: cl /nologo /std:c11 /W4 /WX /DOPENFS_HOST_TEST OpenFSSuperblock.c OpenFSLayout.c OpenFSJournal.c OpenFSJournalTests.c /Fe:test.exe).
- Si tu ajoutes une nouvelle suite *Tests.c (par ex. OpenFSWritePipelineTests.c), elle doit etre autonome en mode -DOPENFS_HOST_TEST et inclure directement ses .c dependants ou etre ajoutee au script de verification.

## Interdiction d'ecrasement (Write) sur fichiers C/Rust existants
- **N'utilise JAMAIS Write sur un fichier .c, .h ou .rs qui existe deja** : utilise uniquement Edit pour ajouter des fonctions ou des blocs sans supprimer le code existant.
