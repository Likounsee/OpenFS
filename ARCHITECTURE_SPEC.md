# Spécification Technique Complète — OpenFS Secure v1.0

## 1. Invariants globaux & Règles d'ingénierie
- **Endianness & Alignement :** Toutes les structures sur disque sont en **Little-Endian** explicite (`to_le_bytes` / `from_le_bytes` en Rust, types à largeur fixe `UINT8`, `UINT16`, `UINT32`, `UINT64` en C). Taille de bloc logique/physique par défaut : **4096 octets** (supporte 512, 4096, 8192, 16384).
- **Intégrité bout-en-bout :** Chaque bloc de métadonnées (Superblock, nœuds B+Tree, en-têtes d'inodes, descripteurs de journal, tables de sécurité) embarque un checksum **CRC32C** (accélération matérielle SSE4.2 / ARM CRC) et optionnellement **BLAKE3** (256 bits) sur les données et snapshots.
- **Zéro stub / Zéro prototype :** Interdiction absolue des `todo!()`, `unimplemented!()`, `STATUS_NOT_IMPLEMENTED` sur les chemins fonctionnels, ou des allocations dynamiques non bornées dans le noyau.
- **Mémoire Noyau Windows (WDM C) :**
  - Toutes les allocations utilisent `ExAllocatePool2(POOL_FLAG_NON_PAGED, Size, OPENFS_DEVICE_IO_TAG)` (ou `POOL_FLAG_PAGED` uniquement à `IRQL < DISPATCH_LEVEL` pour les structures temporaires d'énumération).
  - Chaque chemin de retour (`__leave` ou `goto Cleanup`) libère 100 % des buffers, MDLs (`IoFreeMdl`), IRPs subordonnés et verrous (`ExReleaseResourceLite`).
  - Aucun accès disque physique (`\\.\PhysicalDrive*`) : tous les tests opèrent sur des images disque mémoire ou fichiers `.img` isolés.

## 2. Layout Disque & Structures Binaires (Parité Rust `openfs-format` <-> C `OpenFSFormat.h`)
1. **Superblock Primaires & Miroirs (Blocs 0, 1, et Backup à `TotalBlocks - 1`) :**
   - `Magic[8]` = `"OPENFS01"`, `FormatVersion` = `1`, `BlockSize`, `TotalBlocks`, `FreeBlocks`, `Generation` (monotone croissant), `Uuid[16]`.
   - Pointeurs LBA : `AllocationBitmapStartBlock`, `AllocationBitmapBlocks`, `JournalStartBlock`, `JournalBlocks`, `RootInodeNumber`, `SecurityTableRootBlock`, `SnapshotTreeRootBlock`.
   - `FeatureFlags` (`OPENFS_FEAT_JOURNAL`, `OPENFS_FEAT_EXTENTS`, `OPENFS_FEAT_ACL`, `OPENFS_FEAT_XATTR`, `OPENFS_FEAT_COMPRESS_LZ4`, `OPENFS_FEAT_ENCRYPT_XTS`, `OPENFS_FEAT_SNAPSHOTS`).
   - `SuperblockChecksum` (CRC32C couvrant les octets `0..OffsetOf(SuperblockChecksum)`).
2. **Journal Circulaire Write-Ahead Log (WAL) :**
   - Superbloc de journal (Sequence ID, Head LBA, Tail LBA, Flags `CLEAN` / `DIRTY`).
   - Enregistrements atomiques :
     - `JNL_REC_BEGIN` (`TxId`, `TimestampNs`, `OpType`)
     - `JNL_REC_BLOCK_UPDATE` (`TxId`, `TargetLba`, `ByteOffset`, `ByteLength`, `PayloadCrc32c`, `RawBytes[]`)
     - `JNL_REC_EXTENT_DELTA` (`TxId`, `InodeId`, `LogicalBlock`, `PhysicalLba`, `BlockCount`, `IsAlloc`)
     - `JNL_REC_COMMIT` (`TxId`, `TotalRecords`, `TxAggregateCrc32c`)
   - **Règle d'ordonnancement strict (Barrier / Flush) :** `BEGIN` + `UPDATE/DELTA` -> `Flush` périphérique -> écriture `COMMIT` -> `Flush` périphérique -> écriture des blocs de données/métadonnées définitifs -> avancement de `Tail LBA`.
3. **Inodes & Extents (Arbre B+Tree à profondeur variable) :**
   - En-tête Inode (256 octets fixes + zone inline/extents) : `InodeId` (`u64`), `Mode` (POSIX + attributs Windows `FILE_ATTRIBUTE_*`), `Flags` (inline data, encrypted, compressed, immutable), `Uid`, `Gid`, `SecurityId` (`u64` pointant vers la table DACL/SACL), `LinkCount`, `FileSize` (EOF), `ValidDataLength` (VDL), `AllocatedBytes`, `CreationTimeNs`, `LastAccessTimeNs`, `LastWriteTimeNs`, `ChangeTimeNs`, `Generation`, `Checksum`.
   - Extents (`OpenFsExtent`) : `LogicalBlock` (`u64`), `PhysicalLba` (`u64`, `0` = trou épars/sparse), `BlockCount` (`u32`), `Flags` (unwritten/preallocated, compressed, encrypted), `CompressedSize` (`u32`).
   - Si `FileSize <= 128` octets et non fragmenté : stockage **Inline Data** directement dans l'inode (zéro bloc externe alloué).
4. **Répertoires (B+Tree indexé par hash insensible à la casse + clé exacte) :**
   - Clé : `(ParentInodeId, CaseFoldedNameHash64, ExactUtf8Name)`.
   - Valeur : `(TargetInodeId, FileType, AttributesSnapshot)`.
   - Permet la recherche en $O(\log N)$ même avec 100 000+ fichiers par dossier et le parcours ordonné déterministe pour `IRP_MN_QUERY_DIRECTORY`.
5. **Sécurité NTFS-like (Table dédupliquée `SecurityTable`) :**
   - Stockage canonique des `SECURITY_DESCRIPTOR` auto-relatifs (Owner SID, Group SID, SACL, DACL) indexés par hash BLAKE3-256 et `SecurityId` (`u64`).
   - Permissions granulaires : `FILE_READ_DATA`, `FILE_WRITE_DATA`, `FILE_APPEND_DATA`, `FILE_READ_EA`, `FILE_WRITE_EA`, `FILE_EXECUTE`, `FILE_DELETE_CHILD`, `FILE_READ_ATTRIBUTES`, `FILE_WRITE_ATTRIBUTES`, `DELETE`, `READ_CONTROL`, `WRITE_DAC`, `WRITE_OWNER`, `SYNCHRONIZE`.

## 3. Hiérarchie des Verrous Noyau Windows (Prévention stricte des Deadlocks)
Ordre d'acquisition obligatoire à respecter partout dans `windows-driver/` :
1. `Vcb->VolumeResource` (`ERESOURCE` global du volume : montage, démontage, `FSCTL_LOCK_VOLUME`).
2. `Fcb->Header.PagingIoResource` / `Fcb->Header.Resource` (`ERESOURCE` du fichier : d'abord `Resource` pour Cached I/O, jamais `Resource` sous `PagingIoResource`).
3. `Vcb->JournalMutex` (`FAST_MUTEX` protégeant le ring buffer du journal WAL).
4. `Vcb->BitmapLock` (`EX_PUSH_LOCK` / `KSPIN_LOCK` protégeant l'allocateur de blocs).
