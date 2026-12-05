#include "OpenFSExtentMap.h"

NTSTATUS NTAPI OpenFsPlanWriteRange(
    _In_ PDEVICE_OBJECT DeviceObject,
    _In_ PLARGE_INTEGER Offset,
    _In_ PVOID Buffer,
    _In_ ULONG Length,
    _Out_ PWRITE_PLAN Plan
) {
    PFS_CONTEXT fs = GetFsContext(DeviceObject);
    
    // 1. Find overlapping extents
    PEXTENT* existing_extents = FindOverlappingExtents(fs->ExtentMap, Offset->QuadPart, 
                                                      Offset->QuadPart + Length);
    
    // 2. Calculate new blocks
    ULONG new_block_count = 0;
    ULONG block_size = fs->BlockInfo.BlockSize;
    
    // 3. Determine operation type
    BOOLEAN is_copy_on_write = FALSE;
    for (ULONG i = 0; i < fs->ExtentMap->Count; i++) {
        PEXTENT extent = &fs->ExtentMap->Extents[i];
        
        // Check for overlap
        if (Offset->QuadPart < extent->End && Offset->QuadPart + Length > extent->Start) {
            is_copy_on_write = TRUE;
            break;
        }
    }

    // 4. Allocate new blocks if needed
    NTSTATUS status = STATUS_SUCCESS;
    if (is_copy_on_write) {
        new_block_count = (Length + block_size - 1) / block_size;
        status = AllocateBlocks(fs->Bitmap, new_block_count);
        if (!NT_SUCCESS(status)) {
            return status;
        }
    }

    // 5. Build the plan
    Plan->ExistingExtents = existing_extents;
    Plan->NewBlockCount = new_block_count;
    Plan->NewEOF = Offset->QuadPart + Length;
    Plan->VDLDelta = is_copy_on_write ? new_block_count : 0;
    
    return STATUS_SUCCESS;
}