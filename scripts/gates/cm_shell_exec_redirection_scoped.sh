#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
# cm_shell_exec_redirection_scoped.sh — CM-SHELL-EXEC-REDIRECTION-SCOPED gate
# (§11.4.67(6)).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.67(6) records the forensic FACT and the defect class verbatim: a
# command-less `exec` "applies EVERY redirection on its line to the CURRENT
# shell PERMANENTLY, so in sourced/library functions an fd-manipulation `exec`
# MUST brace-scope its side redirections (`{ exec 9>>"$f"; } 2>/dev/null`); a
# bare `exec N>file ... 2>/dev/null` in sourced code is a review defect +
# greppable gate class". The incident: "a sourced lock helper's bare
# `exec 9>>lock 2>/dev/null` silenced the operator's interactive-shell stderr
# for the shell's LIFETIME — one provider launch left the terminal unable to
# print any error — while the paired unlock had used the correct brace form
# all along".
#
# This gate is that greppable class, mechanically:
#   * a line whose command word is `exec` and whose remaining words are ALL
#     redirection tokens (no command, no argument) — i.e. a command-less exec;
#   * that carries a stderr DISCARD (`2>/dev/null` or `2>>/dev/null`) as one of
#     its redirections;
#   * and is NOT brace-scoped (`{ exec …; } 2>/dev/null`) and NOT
#     subshell-scoped (`( exec … )`).
#
# ── Scope, stated so the narrowing is auditable (§11.4.6) ───────────────────
# The anchor's mechanically-greppable class is the stderr-DISCARD shape, and
# that is exactly what this gate decides. Three neighbouring shapes are
# deliberately OUT of scope and remain §11.4.142 review obligations, not silent
# passes of this gate:
#   1. `2>&1` combined with `> /dev/null` — a reversible save/restore idiom
#      (the corpus's `scripts/forge/lib/credentials.sh` saves fd 4 and restores
#      it). Deciding whether a restore exists needs data-flow analysis across
#      functions, which a line scanner cannot honestly claim.
#   2. `exec` WITH a command word (`exec "$BIN" "$@"`) — the redirections
#      belong to the new process, so they never reach the current shell.
#   3. A command-less exec that redirects stdout only — recoverable by the
#      caller and not the incident class.
#
# ── Checks ──────────────────────────────────────────────────────────────────
#   C0 control needle — a scratch tree with one bare `exec … 2>/dev/null` and
#      three lawful forms (brace-scoped, exec-with-command, stdout-only) is
#      scanned FIRST; the detector must flag exactly the bare one, else the
#      gate is BLIND (exit 2, §11.4.201(6)).
#   C1 a non-empty file set was scanned; zero scanned files is BLIND, never
#      "no violations".
#   C2 no in-scope shell file carries the §11.4.67(6) bare-exec shape.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_shell_exec_redirection_scoped.sh [--root DIR] [--quiet]
#     --root DIR  project root to scan (default: this gate's repository root);
#                 tracked files are enumerated with `git ls-files` when DIR is a
#                 git work tree, otherwise with `find` (the mutation harness
#                 builds scratch trees that are not repositories).
#     --quiet     suppress PASS lines
#     -h|--help   print this header
#
# ── Inputs ──────────────────────────────────────────────────────────────────
#   Tracked `*.sh` / `*.bash` files under the root. No environment variable
#   affects the verdict.
#
# ── Outputs ─────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` lines and a summary line; one `❌ FAIL` line per
#   offending `file:line`.
#
# ── Side-effects / Dependencies ─────────────────────────────────────────────
#   Read-only over the scanned tree; the needle tree lives in a `mktemp -d`
#   removed on exit. Needs bash, python3, git (optional), mktemp. Parses clean
#   under `bash -n`.
#
# ── Cross-references ────────────────────────────────────────────────────────
#   §11.4.67(6) (the anchor and its forensic FACT), §11.4.201(6) (a null is not
#   evidence until a control needle proves the instrument sees), §11.4.142 (the
#   review obligation covering the out-of-scope idioms above),
#   §1.1 (paired mutation:
#   cm_shell_exec_redirection_scoped_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_shell_exec_redirection_scoped.md).
#
# ── Exit codes ──────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 64 usage.
#
# Classification: universal (§11.4.17).

set -uo pipefail

GATE="CM-SHELL-EXEC-REDIRECTION-SCOPED"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '1,100p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
[ -d "$ROOT" ] || { echo "${GATE}: BLIND -- root not found: $ROOT" >&2; exit 2; }
ROOT="$(cd "$ROOT" && pwd)"
command -v python3 >/dev/null 2>&1 || { echo "${GATE}: BLIND -- python3 is required" >&2; exit 2; }

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_exec_redirect.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# detector <root> -> "<relpath>\t<lineno>\t<text>" per offending line.
# Reads the file list from argv[2..] (relpaths, TAB-free).
detector() {
    local root="$1"
    shift
    python3 - "$root" "$@" <<'PY'
import re, sys, os

REDIR = re.compile(r"^(\d*)(>>|>|<>|<&|>&|<)(.+)$")


def is_redirection(tok):
    return bool(REDIR.match(tok))


def stderr_discarded(tok):
    m = REDIR.match(tok)
    if not m:
        return False
    fd, op, target = m.groups()
    if op not in (">", ">>"):
        return False
    if target.strip('\'"') != "/dev/null":
        return False
    # fd 2 explicitly, or `>&2`-less bare `>` after nothing else: only the
    # explicit `2>` form counts — a bare `>` is stdout, out of scope.
    return fd == "2"


def classify_line(line):
    stripped = line.strip()
    if not stripped.startswith("exec"):
        return None
    if re.match(r"^exec\b", stripped) is None:
        return None
    body = stripped[4:].strip()
    if not body:
        return None
    # brace-scoped / subshell-scoped forms are the anchor's sanctioned shape
    if stripped.startswith("{"):
        return None
    if stripped.startswith("("):
        return None
    toks = body.split()
    if not toks:
        return None
    if any(not is_redirection(t) for t in toks):
        # a command word follows `exec` -> the redirections belong to the new
        # process, never to the current shell
        return None
    if any(stderr_discarded(t) for t in toks):
        return "stderr-discard"
    return None


root = sys.argv[1]
hits = 0
for rel in sys.argv[2:]:
    path = os.path.join(root, rel)
    try:
        with open(path, encoding="utf-8", errors="replace") as fh:
            for n, line in enumerate(fh, 1):
                if "{" in line and "exec" in line and re.search(r"\{\s*exec\b", line):
                    continue
                verdict = classify_line(line)
                if verdict:
                    print("\t".join((rel, str(n), line.strip()[:160])))
                    hits += 1
    except OSError:
        continue
sys.exit(0)
PY
}

# list_files <root> : one relpath per line (tracked when the root is a repo,
# otherwise every .sh/.bash on disk).
list_files() {
    local root="$1"
    if git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        git -C "$root" ls-files '*.sh' '*.bash' 2>/dev/null
    else
        ( cd "$root" && find . -type f \( -name '*.sh' -o -name '*.bash' \) -print 2>/dev/null | sed 's|^\./||' )
    fi
}

# ── C0: certify the detector on a synthetic tree ───────────────────────────
NEEDLE="$WORK/needle"
mkdir -p "$NEEDLE"
cat > "$NEEDLE/lib_bad.sh" <<'SH'
#!/usr/bin/env bash
lock() {
    exec 9>>"$1" 2>/dev/null
}
SH
cat > "$NEEDLE/lib_good.sh" <<'SH'
#!/usr/bin/env bash
lock() {
    { exec 9>>"$1"; } 2>/dev/null
}
run() {
    exec "$@" 2>/dev/null
}
stdout_only() {
    exec 3>"$1"
}
SH
needle_files=(lib_bad.sh lib_good.sh)
needle_hits="$(detector "$NEEDLE" "${needle_files[@]}" | cut -f1 | sort -u | tr '\n' ' ')"
case "$(printf '%s' "$needle_hits" | tr -d '[:space:]')" in
    lib_bad.sh) pass "C0 control needle: the detector flags the bare stderr-discard exec (lib_bad.sh) and accepts the brace-scoped, exec-with-command and stdout-only forms (lib_good.sh)" ;;
    '') blind "the detector did not flag a planted bare \`exec 9>>file 2>/dev/null\` — a null on the real tree would be blindness, not compliance" ;;
    *)  blind "the detector flagged '${needle_hits}' for a sample whose only offender is lib_bad.sh — the instrument is not measuring what this gate claims" ;;
esac

# ── C1: enumerate the scanned set ──────────────────────────────────────────
# The gate and its paired mutation test QUOTE the forbidden form as their
# control needle and fixtures: they are carriers that mention the defect, not
# sourced code that runs it (§11.4.201(7)(a)). Exactly those two paths are set
# aside; every other file is still scanned, and C0 still proves the detector
# sees the form.
# A carrier is matched by its path tail scripts/gates/<file>, so the same two files are set aside
# when the constitution is vendored under a consumer root (constitution/scripts/gates/...) or the
# scan lists paths with any other leading directory (review r2 of vehicle/gates-main F7). A file
# that only shares the file name, outside a scripts/gates/ directory, is still scanned (G10).
is_carrier() {
    case "$1" in
        scripts/gates/cm_shell_exec_redirection_scoped.sh|*/scripts/gates/cm_shell_exec_redirection_scoped.sh) return 0 ;;
        scripts/gates/cm_shell_exec_redirection_scoped_mutation_test.sh|*/scripts/gates/cm_shell_exec_redirection_scoped_mutation_test.sh) return 0 ;;
    esac
    return 1
}
FILES=()
CARRIED=0
while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    if is_carrier "$rel"; then CARRIED=$((CARRIED + 1)); continue; fi
    case "$rel" in *.sh|*.bash) FILES+=("$rel") ;; esac
done < <(list_files "$ROOT")
[ "${#FILES[@]}" -gt 0 ] || blind "no shell file was enumerated under ${ROOT} — zero scanned files is BLIND, never a clean tree"
pass "C1 enumerated ${#FILES[@]} shell file(s) under ${ROOT} (${CARRIED} carrier file(s) of this gate set aside)"

# ── C2: scan them ──────────────────────────────────────────────────────────
HITS="$(detector "$ROOT" "${FILES[@]}")"
if [ -z "$HITS" ]; then
    pass "C2 no command-less \`exec\` discards stderr in the scanned shell files (§11.4.67(6) brace-scope rule honoured)"
else
    while IFS=$'\t' read -r rel lineno text; do
        [ -n "$rel" ] || continue
        fail "C2 ${rel}:${lineno} applies a command-less \`exec\` stderr discard to the CURRENT shell permanently — write \`{ exec …; } 2>/dev/null\` instead (§11.4.67(6)): ${text}"
    done <<< "$HITS"
fi

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} check(s) failed"
    exit 1
fi
echo "✅ ${GATE}: PASS — ${#FILES[@]} shell file(s) scanned, 0 permanent stderr discards"
exit 0
