#include "OpenFSExtentMap.h"

VOID TestPlanWriteRange() {
    // Test case 1: No overlap
    {
        EXTENT existing[] = {
            {0x1000, 0x2000, FALSE},
            {0x3000, 0x4000, TRUE},
        };
        
        WRITE_PLAN plan;
        NTSTATUS status = PlanWriteRange(
            existing, 
            2,
            0x5000, 0x6000,
            0x1000,
            &plan);
        
        // Expected: COW blocks = 1 (0x5000), overwrite blocks = 0
        // VDL changes = [(0x5000, 0x6000)]
        
        NT_ASSERT(status == STATUS_SUCCESS);
        NT_ASSERT(plan.NewBlockCount == 1);
        NT_ASSERT(plan.VDLDelta == 1);
        NT_ASSERT(plan.NewEOF == 0x6000);
    }

    // Test case 2: Full overlap with compressed extent
    {
        EXTENT existing[] = {
            {0x1000, 0x2000, TRUE},
        };
        
        WRITE_PLAN plan;
        NTSTATUS status = PlanWriteRange(
            existing, 
            1,
            0x1000, 0x2000,
            0x1000,
            &plan);
        
        // Expected: COW blocks = 1 (0x1000), overwrite blocks = 0
        // VDL changes = [(0x1000, 0x2000)]
        
        NT_ASSERT(status == STATUS_SUCCESS);
        NT_ASSERT(plan.NewBlockCount == 1);
        NT_ASSERT(plan.VDLDelta == 1);
        NT_ASSERT(plan.NewEOF == 0x2000);
    }

    // Test case 3: Partial overlap with non-compressed extent
    {
        EXTENT existing[] = {
            {0x1000, 0x2000, FALSE},
        };
        
        WRITE_PLAN plan;
        NTSTATUS status = PlanWriteRange(
            existing, 
            1,
            0x1500, 0x2500,
            0x1000,
            &plan);
        
        // Expected: COW blocks = 1 (0x1500), overwrite blocks = 0
        // VDL changes = [(0x1500, 0x2500)]
        
        NT_ASSERT(status == STATUS_SUCCESS);
        NT_ASSERT(plan.NewBlockCount == 1);
        NT_ASSERT(plan.VDLDelta == 1);
        NT_ASSERT(plan.NewEOF == 0x2500);
    }

    // Test case 4: Aligned overwrite match
    {
        EXTENT existing[] = {
            {0x1000, 0x2000, FALSE},
        };
        
        WRITE_PLAN plan;
        NTSTATUS status = PlanWriteRange(
            existing, 
            1,
            0x1000, 0x2000,
            0x1000,
            &plan);
        
        // Expected: OverwriteAligned, no new blocks
        
        NT_ASSERT(status == STATUS_SUCCESS);
        NT_ASSERT(plan.operation == WriteOperation::OverwriteAligned);
        NT_ASSERT(plan.NewBlockCount == 0);
        NT_ASSERT(plan.VDLDelta == 0);
        NT_ASSERT(plan.NewEOF == 0x2000);
    }

    // Test case 5: Invalid range (no match)
    {
        EXTENT existing[] = {
            {0x1000, 0x2000, FALSE},
        };
        
        WRITE_PLAN plan;
        NTSTATUS status = PlanWriteRange(
            existing, 
            1,
            0x2500, 0x3500,
            0x1000,
            &plan);
        
        // Expected: Error
        
        NT_ASSERT(status != STATUS_SUCCESS);
    }
}