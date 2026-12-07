; ---- tree-sitter/tree-sitter-html@v0.23.2/queries/highlights.scm
; FlaxEditor: include the quotes of attribute values
(quoted_attribute_value) @string
(tag_name) @tag
(erroneous_end_tag_name) @tag.error
(doctype) @constant
(attribute_name) @attribute
(attribute_value) @string
(comment) @comment

[
  "<"
  ">"
  "</"
  "/>"
] @punctuation.bracket

