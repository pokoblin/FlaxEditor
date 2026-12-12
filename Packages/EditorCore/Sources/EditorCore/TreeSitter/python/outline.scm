; 大纲与折叠（约定见 TreeSitterOutline.swift）

(class_definition name: (identifier) @name) @item.type
(function_definition name: (identifier) @name) @item.function

[
  (class_definition)
  (function_definition)
  (decorated_definition)
  (elif_clause)
  (else_clause)
  (for_statement)
  (while_statement)
  (except_clause)
  (finally_clause)
  (with_statement)
  (match_statement)
  (case_clause)
  (argument_list)
  (parameters)
  (list)
  (dictionary)
  (set)
  (tuple)
  (string)
] @fold
