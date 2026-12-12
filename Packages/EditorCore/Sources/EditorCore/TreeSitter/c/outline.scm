; 大纲与折叠（约定见 TreeSitterOutline.swift）

(struct_specifier name: (_) @name body: (_)) @item.type
(union_specifier name: (_) @name body: (_)) @item.type
(enum_specifier name: (_) @name body: (_)) @item.type
(function_definition
  declarator: [
    (function_declarator declarator: (_) @name)
    (pointer_declarator declarator: (function_declarator declarator: (_) @name))
    (pointer_declarator declarator: (pointer_declarator declarator: (function_declarator declarator: (_) @name)))
  ]) @item.function

[
  (compound_statement)
  (field_declaration_list)
  (enumerator_list)
  (initializer_list)
  (argument_list)
  (parameter_list)
  (preproc_if)
  (preproc_ifdef)
  (comment)
] @fold
