; 大纲与折叠（约定见 TreeSitterOutline.swift）

(struct_item name: (_) @name) @item.type
(enum_item name: (_) @name) @item.type
(union_item name: (_) @name) @item.type
(trait_item name: (_) @name) @item.type
(type_item name: (_) @name) @item.type
(mod_item name: (_) @name body: (_)) @item.type
(impl_item
  "impl" @context
  trait: (_) @context
  "for" @context
  type: (_) @name) @item.type
(impl_item
  "impl" @context
  !trait
  type: (_) @name) @item.type
(function_item name: (_) @name) @item.function
(function_signature_item name: (_) @name) @item.function
(macro_definition name: (_) @name) @item.function

[
  (declaration_list)
  (field_declaration_list)
  (ordered_field_declaration_list)
  (enum_variant_list)
  (block)
  (match_block)
  (arguments)
  (parameters)
  (array_expression)
  (tuple_expression)
  (struct_expression)
  (use_list)
  (macro_definition)
  (token_tree)
  (block_comment)
  (raw_string_literal)
] @fold
