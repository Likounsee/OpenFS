#include "OpenFSVolume.h"
#include "OpenFSBitmap.h"
#include "OpenFSJournal.h"
#include "OpenFSWritePlan.h"

// Test case 1: Write to empty volume
void TestWriteToEmptyVolume() {
    OPENFS_VOLUME volume = {0};
    OPENFS_EXTENT newExtent = {100, 200}; // Start=100, End=200
    OPENFS_WRITE_PLAN plan = {0};
    
    // Expected: Allocate new blocks from 100-200
    // Perform the write plan operation
    OpenFsPlanWriteRange(&volume, &newExtent, FALSE, &plan);
    
    // Verify results
    ASSERT(plan.OperationCount == 1);
    ASSERT(plan.Operations[0].Type == WRITE_OPERATION_OVERWRITE);
    ASSERT(plan.Operations[0].Extent.Start == 100);
    ASSERT(plan.Operations[0].Extent.End == 200);
    ASSERT(volume.EndOfData == 200 - 100 + 1);
}

// Test case 2: Copy-on-write with overlapping extent
void TestCopyOnWriteWithOverlap() {
    OPENFS_VOLUME volume = {0};
    OPENFS_EXTENT existingExtent = {150, 250}; // Start=150, End=250
    OPENFS_EXTENT newExtent = {180, 220}; // Start=180, End=220
    OPENFS_WRITE_PLAN plan = {0};
    
    // Add existing extent to volume
    volume.Extents[0] = existingExtent;
    volume.ExtentCount = 1;
    
    // Perform copy-on-write operation
    OpenFsPlanWriteRange(&volume, &newExtent, TRUE, &plan);
    
    // Verify results
    ASSERT(plan.OperationCount == 2);
    ASSERT(plan.Operations[0].Type == WRITE_OPERATION_COPY_ON_WRITE);
    ASSERT(plan.Operations[0].Extent.Start == 150);
    ASSERT(plan.Operations[0].Extent.End == 179);
    ASSERT(plan.Operations[1].Type == WRITE_OPERATION_COPY_ON_WRITE);
    ASSERT(plan.Operations[1].Extent.Start == 220);
    ASSERT(plan.Operations[1].Extent.End == 250);
    ASSERT(volume.EndOfData == 250 - 150 + 1);
}

// Test case 3: Overwrite with overlapping extent
void TestOverwriteWithOverlap() {
    OPENFS_VOLUME volume = {0};
    OPENFS_EXTENT existingExtent = {150, 250}; // Start=150, End=250
    OPENFS_EXTENT newExtent = {180, 220}; // Start=180, End=220
    OPENFS_WRITE_PLAN plan = {0};
    
    // Add existing extent to volume
    volume.Extents[0] = existingExtent;
    volume.ExtentCount = 1;
    
    // Perform overwrite operation
    OpenFsPlanWriteRange(&volume, &newExtent, FALSE, &plan);
    
    // Verify results
    ASSERT(plan.OperationCount == 1);
    ASSERT(plan.Operations[0].Type == WRITE_OPERATION_OVERWRITE);
    ASSERT(plan.Operations[0].Extent.Start == 150);
    ASSERT(plan.Operations[0].Extent.End == 250);
    ASSERT(volume.EndOfData == 250 - 150 + 1);
}

// Test case 4: Allocate new blocks beyond current volume
void TestAllocateNewBlocks() {
    OPENFS_VOLUME volume = {0};
    OPENFS_EXTENT newExtent = {300, 400}; // Start=300, End=400
    OPENFS_WRITE_PLAN plan = {0};
    
    // Perform write operation
    OpenFsPlanWriteRange(&volume, &newExtent, FALSE, &plan);
    
    // Verify results
    ASSERT(plan.OperationCount == 1);
    ASSERT(plan.Operations[0].Type == WRITE_OPERATION_OVERWRITE);
    ASSERT(plan.Operations[0].Extent.Start == 300);
    ASSERT(plan.Operations[0].Extent.End == 400);
    ASSERT(volume.EndOfData == 400 - 300 + 1);
}

// Test case 5: Invalid block count
void TestInvalidBlockCount() {
    OPENFS_VOLUME volume = {0};
    OPENFS_EXTENT newExtent = {100, 0}; // Block count=0
    OPENFS_WRITE_PLAN plan = {0};
    
    // Perform write operation
    OpenFsPlanWriteRange(&volume, &newExtent, FALSE, &plan);
    
    // Verify results
    ASSERT(plan.OperationCount == 0);
    // Additional validation would check for error handling
}

// Run all test cases
void RunAllTests() {
    TestWriteToEmptyVolume();
    TestCopyOnWriteWithOverlap();
    TestOverwriteWithOverlap();
    TestAllocateNewBlocks();
    TestInvalidBlockCount();
    
    // If all tests passed
    DbgPrint("All tests passed successfully.");
}