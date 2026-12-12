; 大纲与折叠（约定见 TreeSitterOutline.swift）

(rule_set (selectors) @name) @item.type
(keyframes_statement (keyframes_name) @name) @item.type

[
  (block)
  (keyframe_block_list)
  (comment)
] @fold
