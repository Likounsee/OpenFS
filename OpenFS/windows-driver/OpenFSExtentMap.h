#ifndef OPENFS_EXTENT_MAP_H
#define OPENFS_EXTENT_MAP_H

#include <windows.h>

typedef struct {
    ULONGLONG start;
    ULONGLONG end;
    BOOLEAN is_compressed;
} EXTENT, *PEXTENT;

typedef struct {
    ULONGLONG cow_blocks[1]; // Variable-length array
    ULONGLONG overwrite_blocks[1]; // Variable-length array
    ULONGLONG new_eof;
    struct {
        ULONGLONG start;
        ULONGLONG end;
    } vdl_changes[1]; // Variable-length array
} WRITE_PLAN, *PWRITE_PLAN;

NTSTATUS PlanWriteRange(
    _In_ PEXTENT existing_extents,
    _In_ ULONG existing_count,
    _In_ ULONGLONG new_start,
    _In_ ULONGLONG new_end,
    _In_ ULONGLONG block_size,
    _Out_ PWRITE_PLAN *plan
);

#endif // OPENFS_EXTENT_MAP_H