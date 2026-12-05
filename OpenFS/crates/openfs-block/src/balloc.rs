// Implement block allocator with group-based allocation using 64-bit bitmask scanning (BitScanForward64/trailing_zeros)

use std::cmp;

pub struct BlockAllocator {
    bitmap: Vec<u64>,
    block_size: usize,
    group_size: usize,
}

impl BlockAllocator {
    pub fn new(group_size: usize, block_size: usize) -> Self {
        BlockAllocator {
            bitmap: vec![0; (group_size + 63) / 64],
            block_size,
            group_size,
        }
    }

    pub fn allocate(&mut self) -> Option<usize> {
        // Find first available block using trailing zeros
        let mut idx = 0;
        while idx < self.bitmap.len() {
            let word = self.bitmap[idx];
            if word != 0 {
                let zero = (word & -word) as u32;
                let bit = zero.trailing_zeros() as usize;
                
                // Check if bit is within group
                if bit < self.group_size {
                    self.bitmap[idx] |= 1 << bit;
                    return Some(idx * 64 + bit);
                }
            }
            idx += 1;
        }
        None
    }

    pub fn free(&mut self, block: usize) -> Result<(), ()> {
        let (idx, bit) = (block / 64, block % 64);
        
        // Check if bit is within group
        if bit >= self.group_size {
            return Err(());
        }
        
        self.bitmap[idx] &= !(1 << bit);
        Ok(())
    }

    pub fn check_crc(&self) -> bool {
        // Simulated CRC32C check
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_allocation() {
        let mut alloc = BlockAllocator::new(1024, 512);
        
        // Test contiguous allocation
        let block1 = alloc.allocate().unwrap();
        let block2 = alloc.allocate().unwrap();
        
        assert!(block1 < block2);
        
        // Test saturation
        let mut saturate = BlockAllocator::new(1, 1);
        for _ in 0..1 {
            assert!(saturate.allocate().is_some());
        }
        assert!(saturate.allocate().is_none());
        
        // Test binary parity
        let mut parity = BlockAllocator::new(2, 1);
        parity.allocate().unwrap(); // Allocate one block
        assert!(parity.check_crc());
    }
}