; extends

((fenced_code_block
  (info_string) @_info
  (code_fence_content) @injection.content)
  (#lua-match? @_info "^%{.-%.bqn[%s}]")
  (#set! injection.language "bqn"))
