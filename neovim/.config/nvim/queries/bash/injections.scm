;; extends

; python3 - <<'EOF' ... EOF
(redirected_statement
  body: (command
    name: (command_name) @_cmd)
  (#match? @_cmd "^(.*/)?python[0-9.]*$")
  redirect: (heredoc_redirect
    (heredoc_body) @injection.content
    (heredoc_end) @_end
    ; <<PY / <<PYTHON are already injected by the delimiter rule
    (#not-any-of? @_end "py" "PY" "Py" "python" "PYTHON" "Python")
    (#set! injection.language "python")))
