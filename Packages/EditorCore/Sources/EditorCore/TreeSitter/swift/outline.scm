; 大纲与折叠（约定见 TreeSitterOutline.swift）

(class_declaration name: (_) @name) @item.type
(protocol_declaration name: (_) @name) @item.type
; 返回类型在这个语法里也标成 name 字段，所以只认标识符和运算符
(function_declaration name: [(simple_identifier) ["==" "!=" "===" "!==" "<" ">" "<=" ">=" "+" "-" "*" "/" "%" "+=" "-=" "*=" "/=" "%=" "&" "|" "^" "~" "<<" ">>" "++" "--" "=" (bang) (custom_operator)]] @name) @item.function
(init_declaration name: "init" @name) @item.function
(deinit_declaration "deinit" @name) @item.function
(subscript_declaration "subscript" @name) @item.function
(protocol_function_declaration name: [(simple_identifier) ["==" "!=" "===" "!==" "<" ">" "<=" ">=" "+" "-" "*" "/" "%" "+=" "-=" "*=" "/=" "%=" "&" "|" "^" "~" "<<" ">>" "++" "--" "=" (bang) (custom_operator)]] @name) @item.function

[
  (class_body)
  (enum_class_body)
  (protocol_body)
  (function_body)
  (computed_property)
  (computed_getter)
  (computed_setter)
  (switch_statement)
  (switch_entry)
  (call_expression)
  (tuple_expression)
  (array_literal)
  (dictionary_literal)
  (lambda_literal)
  (willset_didset_block)
  (multiline_comment)
  (multi_line_string_literal)
] @fold
