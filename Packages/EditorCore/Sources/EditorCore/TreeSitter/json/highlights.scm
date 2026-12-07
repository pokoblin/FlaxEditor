; ---- tree-sitter/tree-sitter-json@v0.24.8/queries/highlights.scm

(string) @string

(number) @number

[
  (null)
  (true)
  (false)
] @constant.builtin

(escape_sequence) @escape

(comment) @comment


; FlaxEditor: moved after (string) so that keys take precedence
(pair
  key: (_) @string.special.key)
