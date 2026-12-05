#ifndef OPENFS_EXTENT_H
#define OPENFS_EXTENT_H

#include <stdint.h>

typedef struct {
    uint64_t logical_block;
    uint32_t count;
    uint64_t physical_lba;
} OpenFS_Extent;

typedef struct {
    int is_leaf;
    uint64_t* keys;
    struct OpenFS_BPlusTreeNode** children;
    OpenFS_Extent* extents;
    int size;
} OpenFS_BPlusTreeNode;

void OpenFS_BPlusTree_Insert(OpenFS_BPlusTreeNode** root, uint64_t logical_block, uint64_t physical_lba, uint32_t count);
OpenFS_Extent* OpenFS_BPlusTree_FindRange(OpenFS_BPlusTreeNode* root, uint64_t start, uint64_t end, int* count);

#endif // OPENFS_EXTENT_H