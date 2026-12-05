use std::cmp::Ordering;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Extent {
    pub start: u64,
    pub end: u64,
    pub block: u64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum WriteOperation {
    CopyOnWrite,
    OverwriteAligned,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct WritePlan {
    pub operation: WriteOperation,
    pub new_blocks: Vec<u64>,
    pub new_eof: u64,
    pub vdl_delta: i64,
}

pub fn plan_write_range(
    existing_extents: &[Extent],
    range: (u64, u64),
    block_size: u64,
) -> Result<WritePlan> {
    let (start, end) = range;
    let mut new_blocks = Vec::new();
    let mut vdl_delta = 0;
    let mut operation = WriteOperation::CopyOnWrite;
    let mut new_eof = end;
    let mut existing_blocks = existing_extents.iter().map(|e| (e.start, e.end)).collect::<Vec<_>>();

    // Check for overlaps
    let mut overlaps = false;
    for (e_start, e_end) in &existing_blocks {
        if start < *e_end && end > *e_start {
            overlaps = true;
            break;
        }
    }

    if overlaps {
        // Copy-on-write case: allocate new blocks for the entire range
        let block_count = (end - start + block_size - 1) / block_size;
        new_blocks = (0..block_count).map(|i| start + i * block_size).collect();
        vdl_delta = block_count as i64;
    } else {
        // Aligned overwrite case: check if the range exactly matches an existing extent
        let mut exact_match = false;
        for (e_start, e_end) in &existing_blocks {
            if *e_start == start && *e_end == end {
                exact_match = true;
                break;
            }
        }
        
        if exact_match {
            operation = WriteOperation::OverwriteAligned;
            vdl_delta = 0;
        } else {
            return Err(Error::InvalidInput("range does not match existing extent"));
        }
    }

    Ok(WritePlan {
        operation,
        new_blocks,
        new_eof,
        vdl_delta,
    })
}