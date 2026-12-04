# Règles strictes pour l'agent IA — Projet OpenFS Secure

## Direction et architecture
- **Zéro OpenFS Basic :** Abandon définitif de toute version Basic ou prototype minimaliste. 100 % du travail porte sur la version finale complète d'OpenFS Secure.
- **Compatibilité multi-OS (Windows, Linux, macOS) :** Cœur Rust (`openfs-core`, `openfs-block`, `openfs-format`, `openfs-partition`, `openfs-tool`) 100 % portable, pilote noyau WDM C (`OpenFS/windows-driver/`) sur Windows (zéro Dokany), VFS/FUSE sur Linux, FSKit/macFUSE sur macOS — tous alignés au bit près sur le format disque de `openfs-format`.
- **Objectif OpenFS Secure :** Système de fichiers complet équivalent NTFS — journalisation atomique, permissions/ACL, métadonnées complètes, codecs Rust `openfs-format` et pilote noyau Windows WDM C `windows-driver/` alignés au bit près, zéro Dokany, zéro prototype Basic.

## Règles d'exécution strictes
1. **Zéro arrêt, boucle continue :** Ne jamais s'arrêter pour demander s'il faut continuer ni proposer des choix. Dès qu'une tâche est finie et validée, enchaîner immédiatement sur la suivante sans pause jusqu'à ce que l'intégralité d'OpenFS Secure soit codée et validée.
2. **Suivi visuel court :** Avant chaque modification de fichier, afficher uniquement une mini liste à cocher (`- [x]` / `- [ ]`) de 4 à 6 lignes maximum, sans aucun texte de réflexion inutile.
3. **Validation automatique :** Après chaque modification, lancer `cargo test -p <crate_modifié>` puis `cargo test --workspace --all-features`. Si un test échoue, le corriger immédiatement avant de passer à la suite.
4. **Sécurité matérielle :** Ne jamais cibler de disque physique (`\\.\PhysicalDrive*`), utiliser uniquement des fichiers images jetables.

## Sécurité matérielle
- **Ne jamais cibler un disque physique** (`\\.\PhysicalDrive*`). Tous les tests s'exécutent uniquement sur des fichiers images jetables ou dans une VM isolée.
- Ne jamais activer `TESTSIGNING` ni désactiver Secure Boot sur la machine hôte.

## Économie de contexte et validation
- Lis uniquement les fichiers nécessaires au jalon en cours.
- Valide chaque modification avec `cargo test -p <crate>` puis `cargo fmt --all -- --check` et `cargo clippy --workspace --all-targets --all-features -- -D warnings`.
## Compression de contexte
- Sois ultra-concis dans tes réponses (pas de longs paragraphes d'explication).
- Après chaque jalon validé, écris un résumé technique de 5 lignes maximum dans `PROGRESS.md` (fichiers modifiés, tests passés, prochaine étape) afin que l'historique puisse être compacté avec `/compact` sans perte d'information.
