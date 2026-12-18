#!/usr/bin/env bash
# Hermetic logic suite of the pi live matrix (UNIT-CLASS; never evidence about pi). See the .py docstring.
# The harness refuses a temp root inside the home directory (its sandbox overlays home), and a host whose TMPDIR is
# there (for example ~/.cache/<tool>) made 54 of 67 cases fail with "no sandbox: the temp root ... is inside the home
# directory" (measured 2026-12-18). So when TMPDIR resolves under $HOME this wrapper runs the suite in a private
# directory under /var/tmp instead (not /tmp: the sandbox puts a tmpfs over /tmp, which hides the fixtures); a TMPDIR outside home is used unchanged.
here="$(dirname "${BASH_SOURCE[0]}")"
t="$(realpath -m -- "${TMPDIR:-/tmp}")"
h="$(realpath -m -- "${HOME:-/nonexistent}")"
case "$t/" in
  "$h"/*)
    own="$(mktemp -d /var/tmp/pi_logic_tmp.XXXXXX)" || exit 2
    # remove only the directory just made above (a non-empty, mktemp-made path directly under /var/tmp)
    cleanup() { [ -n "${own:-}" ] && [ "$(dirname -- "$own")" = /var/tmp ] && rm -rf -- "${own:?}"; }
    trap cleanup EXIT
    TMPDIR="$own" python3 -I "$here/test_pi_live_matrix_logic.py" "$@"
    exit $?
    ;;
esac
exec python3 -I "$here/test_pi_live_matrix_logic.py" "$@"
