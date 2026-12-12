; 大纲与折叠（约定见 TreeSitterOutline.swift）

(function_definition name: (word) @name) @item.function

[
  (compound_statement)
  (for_statement)
  (while_statement)
  (case_statement)
  (heredoc_body)
] @fold
