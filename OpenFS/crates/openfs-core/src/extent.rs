#[cfg(test)]
mod tests {
    use super::*;
    
    #[test]
    fn test_b_plus_tree_insertion() {
        let mut root = BPlusTreeNode::new(true);
        
        // Test insertion of extents
        root.insert(0x1000, 0x2000, 4096);
        root.insert(0x1000, 0x2000, 4096);
        
        // Test range query
        let results = root.find_range(0x1000, 0x1001);
        assert!(!results.is_empty());
    }
    
    #[test]
    fn test_inline_data_conversion() {
        // Test conversion between inline data (<=128B) and 4KB extents
        // (Implementation-specific test cases required)
    }
    
    #[test]
    fn test_sparse_hole_handling() {
        // Test PhysicalLba == 0 handling for sparse holes
        // (Implementation-specific test cases required)
    }
}
