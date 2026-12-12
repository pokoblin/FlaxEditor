; 大纲与折叠（约定见 TreeSitterOutline.swift）

(class_definition name: (_) @name) @item.type
(object_definition name: (_) @name) @item.type
(trait_definition name: (_) @name) @item.type
(enum_definition name: (_) @name) @item.type
(function_definition name: (_) @name) @item.function
(function_declaration name: (_) @name) @item.function

[
  (template_body)
  (enum_body)
  (block)
  (indented_block)
  (case_block)
  (arguments)
  (parameters)
  (class_parameters)
  (block_comment)
] @fold
