#include "OpenFSVolume.h"
#include "OpenFSBitmap.h"
#include "OpenFSJournal.h"

// Helper function to check if two extents overlap
static BOOL ExtentOverlap(OPENFS_EXTENT* a, OPENFS_EXTENT* b) {
    return (a->Start <= b->End) && (b->Start <= a->End);
}

// Helper function to split an extent at a given position
static VOID SplitExtent(OPENFS_EXTENT* original, ULONGLONG splitPosition, OPENFS_EXTENT* firstPart, OPENFS_EXTENT* secondPart) {
    firstPart->Start = original->Start;
    firstPart->End = splitPosition - 1;
    secondPart->Start = splitPosition;
    secondPart->End = original->End;
}

// Helper function to allocate new blocks in the bitmap
static ULONG AllocateNewBlocks(OPENFS_BITMAP* bitmap, ULONG count) {
    ULONG startBlock = 0;
    
    // Find a contiguous block of free space
    for (ULONG i = 0; i < bitmap->Size; i++) {
        if (IsBlockFree(bitmap, i)) {
            startBlock = i;
            for (ULONG j = 0; j < count; j++) {
                MarkBlockAllocated(bitmap, i + j);
            }
            break;
        }
    }
    
    return startBlock;
}

// Calculate the new EOF/VDL size based on the write operation
static ULONG CalculateNewSize(OPENFS_VOLUME* volume, OPENFS_EXTENT* newExtent) {
    return (ULONG)(newExtent->End - volume->Start + 1);
}

// Main write planning function
NTSTATUS OpenFsPlanWriteRange(OPENFS_VOLUME* volume, OPENFS_EXTENT* newExtent, BOOLEAN isCopyOnWrite, OPENFS_WRITE_PLAN* plan) {
    ULONG i;
    OPENFS_EXTENT* existingExtent;
    OPENFS_EXTENT splitParts[2];
    
    // Initialize the plan
    plan->OperationCount = 0;
    
    // Check for overlaps with existing extents
    for (i = 0; i < volume->ExtentCount; i++) {
        existingExtent = &volume->Extents[i];
        
        if (ExtentOverlap(existingExtent, newExtent)) {
            // Handle overlap
            if (isCopyOnWrite) {
                // Split existing extent and create a new copy-on-write extent
                SplitExtent(existingExtent, newExtent->Start, &splitParts[0], &splitParts[1]);
                
                // Add the new copy-on-write extent to the plan
                plan->Operations[plan->OperationCount++].Type = WRITE_OPERATION_COPY_ON_WRITE;
                plan->Operations[plan->OperationCount++].Extent = splitParts[0];
                
                // Update the new extent to the remaining part
                newExtent->Start = splitParts[1].Start;
                newExtent->End = splitParts[1].End;
            } else {
                // Overwrite existing extent
                plan->Operations[plan->OperationCount++].Type = WRITE_OPERATION_OVERWRITE;
                plan->Operations[plan->OperationCount++].Extent = *existingExtent;
                
                // Update the new extent to the remaining part
                newExtent->Start = existingExtent->End + 1;
                newExtent->End = newExtent->End;
            }
        }
    }
    
    // Allocate new blocks if needed
    if (newExtent->Start > volume->LastAllocatedBlock) {
        ULONG newBlockStart = AllocateNewBlocks(volume->Bitmap, (ULONG)(newExtent->End - newExtent->Start + 1));
        
        // Update the new extent with the allocated blocks
        newExtent->Start = newBlockStart;
        newExtent->End = newBlockStart + (newExtent->End - newExtent->Start);
    }
    
    // Add the final extent to the plan
    plan->Operations[plan->OperationCount++].Type = isCopyOnWrite ? WRITE_OPERATION_COPY_ON_WRITE : WRITE_OPERATION_OVERWRITE;
    plan->Operations[plan->OperationCount++].Extent = *newExtent;
    
    // Update the volume's EOF/VDL size
    volume->EndOfData = CalculateNewSize(volume, newExtent);
    
    return STATUS_SUCCESS;
}