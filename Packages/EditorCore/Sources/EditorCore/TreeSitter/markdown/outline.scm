; 大纲与折叠（约定见 TreeSitterOutline.swift）；标题分节的折叠另外按标题级别算

(atx_heading heading_content: (_) @name) @item.heading
(setext_heading heading_content: (_) @name) @item.heading

[
  (fenced_code_block)
  (html_block)
  (pipe_table)
] @fold
