use super::write_range::*;
use std::assert_eq;

#[test]
fn test_plan_write_range() {
    let existing_extents = [
        Extent { start: 0x1000, end: 0x2000, block: 0x10 },
        Extent { start: 0x3000, end: 0x4000, block: 0x20 },
    ];

    let result = plan_write_range(&existing_extents, (0x1500, 0x3500), 0x1000);
    
    assert!(result.is_ok());
    let plan = result.unwrap();
    
    assert_eq!(plan.operation, WriteOperation::CopyOnWrite);
    assert_eq!(plan.new_blocks.len(), 2);
    assert_eq!(plan.new_eof, 0x3500);
    assert_eq!(plan.vdl_delta, 2);
}

#[test]
fn test_aligned_overwrite() {
    let existing_extents = [Extent { start: 0x1000, end: 0x2000, block: 0x10 }];
    
    let result = plan_write_range(&existing_extents, (0x1000, 0x2000), 0x1000);
    
    assert!(result.is_ok());
    let plan = result.unwrap();
    
    assert_eq!(plan.operation, WriteOperation::OverwriteAligned);
    assert_eq!(plan.new_blocks.len(), 1);
    assert_eq!(plan.new_eof, 0x2000);
    assert_eq!(plan.vdl_delta, 0);
}