; 大纲与折叠（约定见 TreeSitterOutline.swift）

(class_declaration name: (_) @name) @item.type
(class name: (_) @name) @item.type
(function_declaration name: (identifier) @name) @item.function
(generator_function_declaration name: (identifier) @name) @item.function
(method_definition name: (_) @name) @item.function
(field_definition
  property: (_) @name
  value: [(arrow_function) (function_expression)]) @item.function
(variable_declarator
  name: (identifier) @name
  value: [(arrow_function) (function_expression) (generator_function)]) @item.function

[
  (class_body)
  (statement_block)
  (object)
  (array)
  (arguments)
  (formal_parameters)
  (template_string)
  (switch_body)
  (jsx_element)
  (comment)
] @fold
