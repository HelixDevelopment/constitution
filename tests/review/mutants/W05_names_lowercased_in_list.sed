s#for x in "$(id -un 2>/dev/null)" "${USER:-}" "${LOGNAME:-}"; do#for x in "$(id -un 2>/dev/null)" "$(printf %s "${USER:-}" | tr A-Z a-z)" "$(printf %s "${LOGNAME:-}" | tr A-Z a-z)"; do#
