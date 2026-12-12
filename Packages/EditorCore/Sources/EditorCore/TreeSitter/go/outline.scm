; 大纲与折叠（约定见 TreeSitterOutline.swift）

(type_spec name: (type_identifier) @name) @item.type
(function_declaration name: (identifier) @name) @item.function
(method_declaration
  receiver: (parameter_list) @context
  name: (field_identifier) @name) @item.function

[
  (block)
  (struct_type)
  (interface_type)
  (field_declaration_list)
  (literal_value)
  (argument_list)
  (parameter_list)
  (import_spec_list)
  (const_declaration)
  (var_declaration)
  (expression_switch_statement)
  (type_switch_statement)
  (select_statement)
  (raw_string_literal)
  (comment)
] @fold
