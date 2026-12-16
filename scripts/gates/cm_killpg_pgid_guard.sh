#!/usr/bin/env bash
# cm_killpg_pgid_guard.sh — CM-KILLPG-PGID-GUARD gate (anchor §11.4.263).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.263 (BOB-126 forensic anchor): a Python test bug — an unset
# AsyncMock().pid falling back to MagicMock's default __int__() == 1 — flowed
# into `os.getpgid(1)` → `os.killpg(1, SIGKILL)`, which is IDENTICAL on Linux
# to `kill(-1, SIGKILL)`: the disaster syscall that SIGKILLs every process the
# caller's UID owns. It SIGKILLed the operator's entire desktop session
# (systemd user manager, gnome-shell, tmux, ssh, browsers, Claude Code) SEVEN
# times over 48 hours.
#
# Clause (B) mandates: validate `isinstance(pid,int) and pid>1` AND
# `isinstance(pgid,int) and pgid>1` BEFORE every process-group signal call —
# `os.killpg` (Python), `syscall.Kill(-pgid,sig)` (Go), `nix::killpg` (Rust),
# `kill -<pgid>` / `pkill -g` (Bash), `killpg`/`kill(-pid,sig)` (C). This gate
# is the pre-build STATIC scanner half of clause (D)'s four-layer defense.
#
# ── Design (round 4, STRUCTURAL; §11.4.276(E)) ──────────────────────────────
# Whether a string runs depends on data flow, so a text scanner can NOT soundly decide "this string is
# inert prose, that one is a command". The gate therefore does NOT try:
#   * STRINGS ARE CODE-BEARING BY DEFAULT. Every literal in the file (string, docstring, heredoc body,
#     f-string, raw string) that spells a group kill (`killpg(`, `kill -9 -1`, `kill -s S -- -$pg`,
#     `pkill -g`, `syscall.Kill(-p,..)`, ...) is a finding exactly like code. Only REAL COMMENTS are
#     ignored. Fixture / prose text that legitimately spells a kill (a test handing the guard a bad pgid,
#     a docstring) is exempted with the audited allow marker below, on a test path.
#   * PYTHON (.py) is analysed exactly: the source is decoded with the codec it declares
#     (tokenize.detect_encoding, so a `# coding: utf-7` file is read as what it spells), python3
#     `tokenize` yields the comment, string and f-string tokens, comments are blanked precisely, strings
#     are never guessed about, and every non-ASCII identifier is NFKC-normalised (a fullwidth or
#     mathematical-alphanumeric `killpg` IS `killpg` to the interpreter). String items of one argv list or
#     one `+` concatenation that span several lines are joined into one record. A record holds the strings'
#     RUN-TIME value (review r4): escapes decoded, adjacent literals glued with no blank, f-string fields rendered
#     (`$pg`, `$self.pg`, digits, or `$(?)`); a lone string whose value differs from its text is a record of its
#     own, and such a string is read only through its record (it is blanked from the shell-operand view). A `$`
#     written inside a Python string is the shell's own expansion, never cleared by a guard on the Python name of
#     the same spelling. A file that does not decode or tokenize is a FAIL (cannot analyse), never a pass.
#   * SHELL (.sh/.bash), GO, RUST, C/C++ are BEST EFFORT: a quote-aware scanner strips comments (shell '#'
#     only at a word start; C-like // and /* */) and tracks quote state. It does not parse nested
#     `$( ... )` quoting or Rust raw strings with embedded quotes. If the quote state is still open at end
#     of file the file is scanned RAW (nothing stripped). A heredoc body is data: its text is scanned
#     like any string, a marker inside it is NOT honoured, and a body fed to `python`/`python3` is
#     re-scanned as Python (its comments are real comments, its strings never fake a guard).
#   * SHELL `kill` forms are decided by ONE operand classifier (awk), not by a regex. Backslash-continued
#     lines are joined first; the operands after the `kill` word are read in order (`-s`/`-n` consume
#     their argument, `--` ends options, the first dash operand is the signal unless it stands alone),
#     so `kill -"$sig" "$pid"` is a signal followed by a pid (not a target) while `kill -9 -$1`,
#     `kill -- -$@`, `kill -9 -$((pg))`, `kill -9 -\1`, `kill -9 -$'1'`, `["kill","-9",f"-{pg}"]` and
#     `"kill -9 -%d" % pg` are group targets that no guard on a plain name can clear.
#
# Three finding types, all scanned on the comment-free text:
#   A  a group-kill CALL / SHELL form anywhere (strings kept): `killpg(`, `kill -9 -1`, `pkill -g`,
#      Go `syscall.Kill(-p)`, Rust `kill(Pid::from_raw(-p))`, ...; guarded only if the call's OWN target
#      identifier is compared to 1 with the RIGHT direction in the preceding window (below).
#   B  a bare, non-call reference to the identifier `killpg` OUTSIDE any string (alias, import-as,
#      default argument, dict value ...): cannot be proven guarded, a finding by construction.
#   C  a string literal that is exactly `killpg` / `x.killpg` (getattr(os, "killpg")), unless it is an
#      operand of ==/!= (a comparison is not a use).
#
# ── Guard rule (direction-aware, §11.4.201 both ways) ───────────────────────
# A window guard must establish `target > 1`: `T > N`, `T <= N` (raise-early) with N>=1; `T >= N`,
# `T < N` (raise-early) with N>=2; mirrored forms `N < T`, `N <= T`... and shell -gt/-le/-ge/-lt likewise.
# `T >= 1` and `T < 1` leave pgid == 1 reachable and are NOT guards. The guard must be on the call's OWN
# target; a comparator on a different variable never clears it. Honest limits (§11.4.6): the scanner does
# not check WHICH branch the comparator controls, and a numeric-literal target (`killpg(1, 9)`,
# `kill -9 -1`) is always a finding (no guard can make a hardcoded 1 safe). A target that is an inline
# expression cannot be proven guarded and is reported (bind the pgid to a name first).
#
# ── Known gaps (documented, not hidden; the reviewer corpus lists the shapes as KNOWN_GAP) ──────────────
# DATA FLOW the scanner does not follow: a function value / alias holding the call (Go `k := syscall.Kill`),
# a command word or operands held in a variable or delivered at run time (`k=kill; $k -9 -1`,
# `xargs kill -9 <<<"-1"`, `set -- -9 -1; kill "$@"`, `str(-pg)` list elements), strings assembled by a
# computation other than `+` / adjacent literals (`"".join`, `%`-formatted names, `chr()`), getattr with a
# computed name, exec wrappers whose operands are computed (the plain wrappers timeout/env/sudo/command ARE
# looked through). Closed in round 6: `pkill` with options before `-g`, `-gN`, `--pgroup`; python argv
# `"-" + str(pg)` (a non-string operand of a `+` concatenation is spelled `$pg` / its digits); `kill 0`,
# `kill(0, sig)`, `kill(~pg + 1, sig)`, `kill((-pg), sig)`. Round 6c replaced the pkill REGEX (which needed a growing
# whitelist of command words and operand shapes) by the structural scanner PKAWK: complete quoted strings are
# de-quoted escape-aware, every `pkill` word is scanned token by token, quoted strings are scanned again as command
# lines where `pkill` must stand at command position. Honest limits of PKAWK: a pkill command word held in a
# variable or built at run time (`$P -g 1`, `c=pkill; $c -g 1`) is not seen; a `-g` that is the VALUE of another option
# is still read as the group option (fail closed); unquoted prose such as a heredoc body naming `pkill -g` is
# flagged (strings are command lines only when they start with pkill or follow a command word); a guarded python
# argv `["pkill","-g",str(pg)]` stays reported unguarded (the joined record drops the operand); multi-line argv
# lists keep a quoted item with blanks as one operand, but nested quotes deeper than 6 levels are scanned as plain
# text. Honest limit: a bare `kill 0` inside a string counts only when `kill`
# starts the command or follows a command word (sudo, timeout, env, system, run, sh, ...), so prose such as
# `after kill 0 times` stays quiet; `kill 0` after other words is missed. Also: shell quote desync inside nested `$(...)`,
# Rust raw strings with embedded quotes, guard windows fakeable by comment-like text in sh/go, no check of
# which branch a comparator controls, a heredoc whose delimiter is built by expansion, a Python heredoc
# whose body is not valid Python (kept raw: stricter, never laxer), and Unicode normalisation outside
# Python (a fullwidth `killpg` in Go/Rust/C is a different identifier there, so it is correctly not
# a finding).
# Closed in review r4 (Python): a blank or a comment inside an f-string field (`f"-{ pg }"`); a field or `+` operand
# that is not a plain name (`{pg - 1}`, `str(pg - 1)`, `{pg:x}`: `$(?)`, never cleared); `int(..)` around an operand
# (int(1.5) is 1); a guard on a different identifier chain (`self.pg > 1` vs `pg`, `1 < pg.x` vs `pg`); escapes
# (`\n` between two commands, `\x6bill`, `\153ill`, `\u006bill`, `\N{..}ill`, bytes literals); adjacent literals
# (`"ki" "ll -9 -1"`, `"kill" "pg"`); a `$pg` inside a Python string cleared by a Python `pg > 1`; a file whose ASCII
# text holds `kill` only after concatenation or escape decoding (the prefilter skipped it).
# Honest limits of that reading (§11.4.6): on Python < 3.12 an f-string is ONE STRING token, kept raw and not
# rendered (UNCONFIRMED: only Python 3.14 was run); a t-string is a template and is never rendered; `%` / `.format()`
# / `"".join` are not evaluated (a `-%d` target stays unguardable); a literal that does not evaluate keeps its source
# text; a shell guard OUTSIDE a Python heredoc never clears a `$name` written inside its Python strings, and neither
# does a shell guard written inside the same Python string (`[ "$g" -gt 1 ] && kill -- "-$g"` in one template):
# stricter, the audited marker is the escape, on a constant of its own when the template spans lines (AD-CONST).
# Shell files: a command word split by quotes or a backslash (`ki''ll`, `"ki"ll`, `k\ill`) is NOT de-quoted and
# is missed (owed, review r4).
#
# The sanctioned `fc_common.safe_killpg` wrapper is exempt only behind a real `import fc_common` /
# `from fc_common import safe_killpg` (checked on the non-string view; no rename, no star import, no
# rebinding). A bare `X.killpg = <value>` assignment (monkeypatch) and a `def _fake_killpg(..)` double are
# not signals (their right-hand side / parameters are still scanned).
#
# ── Scan scope: third-party code is pruned (§11.4.28/§11.4.35) ───────────────
# Like CM-DANGEROUS-COMBINATION-FAIL-CLOSED and CM-ORACLE-STRATEGY-NAMED-AND-INDEPENDENT, a directory
# walk prunes (via scripts/lib/third_party_prune.sh): directories named `third_party` / `site-packages`,
# and every RECORDED gitlink (exact path, unambiguous .gitmodules entry) that the INDEX copy of a tracked
# helix-deps.yaml of its repository chain marks `third_party: true` (the root manifest may name a nested
# path). Custody means the index entry, not HEAD and not the object store: the marks are parsed from worktree bytes
# whose hash equals the stage-0 mode-100644 index sha; a staged mark is honoured; any byte, mode or type difference
# is refused (scan more); git runs under env -i. No URL / organisation rule exists: an unmarked submodule is always scanned. Unsafe manifest paths are
# dropped (scan more); an unusable manifest, no git metadata or a missing lib scans more (fail closed). Every
# pruned path is printed. Single-file roots are never pruned. Opt back in with --include-third-party.
# Test: cm_killpg_pgid_guard_scope_selftest.sh.
#
# `scripts/gates` is excluded from the default scan root's recursive walk (this file and its
# mutation-test fixtures legitimately embed the dangerous literal as fixture text).
#
# ── Audited allow marker ─────────────────────────────────────────────────────
# `killpg-gate:allow <non-empty reason>` counts ONLY inside a real comment, ONLY on the line it sits on,
# ONLY in a test path (a tests|test|testing directory, a test_* / *_test.* basename, or a glob in
# KILLPG_GUARD_ALLOW_PATHS); every suppressed line is printed as `ALLOWED file:line reason`, and a marker
# anywhere else is printed as `marker IGNORED` and the line is still scanned.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   cm_killpg_pgid_guard.sh [--root <dir|file>] [--window N] [--exclude <glob>]... [--quiet]
#     --root <dir>   scan root (default: $KILLPG_GUARD_ROOT or the gate-location default: superproject if vendored as a submodule, else the canon repo itself)
#                    A root that is a symlink to a directory is resolved to the directory it names (pwd -P: find(1) does not follow
#                    a symlink given as its starting point, which used to end in SKIP, exit 0) and a NOTE names the resolution.
#     --exclude <glob>
#                    ADD one directory to the prune list (repeatable; the default list stays in force): a directory-name glob
#                    (`fixtures`) or a tail path (`scripts/hooks/fixtures`), matched exactly like the entries of
#                    KILLPG_GUARD_EXCLUDE. This is the consumer's sanctioned, explicit way to leave out a tree the gate must not read
#                    (for example byte-frozen snapshots of old code whose prose spells a kill): an explicit CLI flag is not an
#                    ambient variable (scripts/lib/gate_env_override.sh), so it stays honoured, and it is never silent: every
#                    excluded directory is printed as `EXCLUDED (explicit --exclude, not scanned): <dir> (N source file(s))`
#                    followed by the files, and an exclusion that matches no directory under the root is printed as a NOTE (with the
#                    find(1) test applied). A value is taken literally: it is never expanded against the caller's working directory.
#                    A directory below a default- or third-party-pruned tree (`node_modules/x/fixtures`) is never scanned, so it is not
#                    listed, its files are not counted, and an exclusion that matches only there gets the no-match NOTE.
#                    A value that is empty, absolute, holds `..` or a character outside [A-Za-z0-9._/*+-], or has no letter, digit,
#                    `_`, `+` or `-` in it (`*`, `.`, `*/*`) is refused with exit 2. So is a value that matches the scan root itself
#                    or one of its ancestors (the root's basename, a tail of the root path, or a glob matching either: it would prune
#                    the whole scan), and so is an exclusion that leaves no source file to scan although the tree has some (never
#                    SKIP, exit 0). Ignored (with a NOTE) for a single-file root.
#     A scan root that the DEFAULT prune list or the THIRD-PARTY list itself matches is refused with exit 2, naming the list and the
#     find alternative (find applies -name / -path to its starting point): a root named like a default entry (`out`, `build`,
#     `dist`, `vendor`, `node_modules`, `.venv`, `__pycache__`, `.git`), standing at or below `scripts/gates`, or named
#     `third_party` / `site-packages` (the last two only without --include-third-party). It used to be pruned as a whole and end in
#     SKIP, exit 0. Scan the directory above it instead.
#     --window N     guard-proximity window in preceding lines
#                     (default: $KILLPG_GUARD_WINDOW or 6)
#     --quiet        suppress per-file PASS lines (FAIL lines always shown)
#     --include-third-party
#                    also scan third-party trees (default: pruned)
#     -h|--help      print this header
#
# ── Environment overrides (§11.4.28/§11.4.35 — project-agnostic) ────────────
#   KILLPG_GUARD_ROOT         default scan root (else --root, else the gate-location default, see scripts/lib/default_scan_root.sh)
#   KILLPG_GUARD_WINDOW       guard-proximity window, lines (default 6)
#   KILLPG_GUARD_ALLOW_PATHS  extra path globs (relative to the scan root) where the audited allow
#                             marker is honoured, in addition to the test-path rules above (read into an
#                             array, never glob-expanded against the cwd)
#   KILLPG_GUARD_INCLUDE_THIRD_PARTY  1 = same as --include-third-party (guarded override)
#   KILLPG_GUARD_EXT          space-separated source extensions to scan
#                             (default: "py go rs c cc cpp h hpp sh bash")
#   KILLPG_GUARD_EXCLUDE      space-separated dir-name globs to prune
#                             (default: ".git node_modules vendor .venv __pycache__ scripts/gates out
#                             build dist). GUARDED (11.4.276 r8): the value is ignored, with a stderr note,
#                             unless HELIX_TEST_MODE=1 is set; a consumer adds directories with --exclude.
#
# ── Outputs ──────────────────────────────────────────────────────────────────
#   Per-hit evidence line (file:line + matched text) + a final PASS / FAIL verdict with the
#   guarded/unguarded hit counts.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   None (read-only; no network, no commit, no process signaled — the scanner NEVER executes a real
#   killpg/kill syscall, it only reads source text). Temporary files live in a private mktemp -d.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   bash, find, grep (GNU or BSD ERE), sed, python3 (stdlib only: comment/string extraction). Parses
#   clean under bash -n.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.263 (the anchor enforced — full clauses A-F), §11.4.201(1)/(7)(a) (false-positive refusal is a
#   FAIL-bluff; match structure not substring), §11.4.6 (honest documented limits), §11.4.28/§11.4.35
#   (project-agnostic, env-var-driven), §11.4.276 (structural round), §1.1 (paired mutation:
#   cm_killpg_pgid_guard_mutation_test.sh; reviewer corpus: fixtures/killpg_reviewer_corpus.py).
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — PASS (no dangerous call site found, or every one found is guarded).
#   1 — FAIL (an unguarded process-group signal call site found, or a file that cannot be analysed).
#   2 — environment / argument error (also: a scan root that a prune list, default, third-party or --exclude, would prune whole).
#
# Classification: universal (§11.4.17) — no project-specific literal.

set -uo pipefail

GATE="CM-KILLPG-PGID-GUARD"
ANCHOR="11.4.263"

# verdict-affecting ambient overrides are guarded (11.4.276 r8): honoured only under HELIX_TEST_MODE=1 (+ temp path for paths)
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
_ge_lib="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/gate_env_override.sh"
# shellcheck source=/dev/null
if [ -r "$_ge_lib" ]; then . "$_ge_lib"; else cm_gate_env_set() { printf -v "$1" '%s' "$3"; [ -z "${!2:-}" ] || echo "gate_env_override: ignoring $2 (guard lib missing: fail closed)" >&2; }; fi
cm_gate_env_set root KILLPG_GUARD_ROOT "" path   # ambient root guarded (an empty dir would SKIP); empty => resolved from the gate location after arg parsing (lib/default_scan_root.sh), NOT from cwd; --root stays honoured
cm_gate_env_set window KILLPG_GUARD_WINDOW 6 value
cm_gate_env_set include_tp KILLPG_GUARD_INCLUDE_THIRD_PARTY 0 value
quiet=0
cli_excludes=()   # directories added with --exclude (explicit, printed; see the usage header). An ARRAY: a value is never word-split and never glob-expanded against the caller's working directory
# exclude_glob_ok <value>: a relative directory-name glob or tail path that names SOMETHING (an empty value, an absolute
# path, '..', a character outside the safe set, or a value made only of wildcards, dots and slashes would prune the
# whole scan or an unintended tree). A value that matches the scan root itself or one of its ancestors is refused later,
# once the root is resolved (see "explicit --exclude entries" below).
exclude_glob_ok() {
    case "$1" in ''|/*|*..*|*[!A-Za-z0-9._/*+-]*) return 1 ;; esac
    case "$1" in *[A-Za-z0-9_+-]*) return 0 ;; esac
    return 1
}

while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: $1 requires a value" >&2; exit 2; }; root="$2"; shift 2 ;;
        --window) [ $# -ge 2 ] || { echo "${GATE}: $1 requires a value" >&2; exit 2; }; window="$2"; shift 2 ;;
        --quiet) quiet=1; shift ;;
        --include-third-party) include_tp=1; shift ;;
        --exclude)
            [ $# -ge 2 ] || { echo "${GATE}: $1 requires a value" >&2; exit 2; }
            exclude_glob_ok "$2" || { echo "${GATE}: --exclude value refused (must be a relative directory-name glob or tail path of [A-Za-z0-9._/*+-], no '..', with at least one letter, digit, '_', '+' or '-'): '$2'" >&2; exit 2; }
            cli_excludes+=("$2"); shift 2 ;;
        -h|--help) awk 'NR>1 && !/^#/ {exit} {sub(/^# ?/, ""); print}' "$0"; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 2 ;;
    esac
done

if [ -z "$root" ]; then
    # shellcheck source=/dev/null
    . "$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/default_scan_root.sh" 2>/dev/null \
        && root="$(cm_default_scan_root "$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)")"
    [ -n "$root" ] || { echo "${GATE}: cannot resolve a default scan root from the gate location; pass --root" >&2; exit 2; }
fi

case "$window" in
    ''|*[!0-9]*) echo "${GATE}: --window must be a non-negative integer, got '$window'" >&2; exit 2 ;;
esac

# The scan root may be a DIRECTORY (walked) or a SINGLE FILE (scanned as-is).
# The single-file form lets a consumer delegate detection here per-file while
# keeping its own scope/DATA local (§11.4.35), instead of copying this
# scanner (§11.4.177 consume-by-reference, never copy).
root_is_file=0
if [ -f "$root" ]; then
    root_is_file=1
    root="$(cd "$(dirname "$root")" && pwd)/$(basename "$root")"
elif [ -d "$root" ]; then
    root_arg="$root"
    # the PHYSICAL path (pwd -P): find(1) does not follow a symlink given as its starting point, so the logical path of a
    # symlinked directory matched no file at all and the gate ended in SKIP (exit 0, read as a pass by a consumer)
    root="$(cd "$root" && pwd -P)"
    if [ -L "${root_arg%/}" ]; then echo "ℹ️  ${GATE}: scan root ${root_arg} is a symlink; scanning the directory it resolves to: ${root}"; fi
else
    echo "${GATE}: scan root not found: $root" >&2; exit 2
fi

# declared (not assigned) so the analyser sees the names cm_gate_env_set assigns through printf -v; a declared-but-unset name is still an unbound-variable error under set -u
declare exts excludes
cm_gate_env_set exts KILLPG_GUARD_EXT "py go rs c cc cpp h hpp sh bash" value
cm_gate_env_set excludes KILLPG_GUARD_EXCLUDE ".git node_modules vendor .venv __pycache__ scripts/gates out build dist" value
[ -z "${CM_GATE_OVERRIDES_HONOURED:-}" ] || echo "⚠ ${GATE}: NOTE — test-mode override(s) honoured: ${CM_GATE_OVERRIDES_HONOURED} (HELIX_TEST_MODE=1; never a production verdict)"

# ── Build the `find` file-selector predicate (extensions) ──────────────────
find_name_expr=()
first=1
for e in $exts; do
    if [ "$first" -eq 1 ]; then first=0; else find_name_expr+=(-o); fi
    find_name_expr+=(-name "*.${e}")
done

# ── Build the `find` prune predicate (excluded dir-name globs, incl. paths
#    like "scripts/gates" matched against the tail of the path) ────────────
prune_expr=()
for ex in $excludes; do
    case "$ex" in
        */*) prune_expr+=(-path "*/${ex}" -o -path "*/${ex}/*" -o) ;;
        *)   prune_expr+=(-name "$ex" -o) ;;
    esac
done
# explicit --exclude entries: same predicate shape, kept in their own array too so the exclusion can be listed.
# The values are iterated from the ARRAY (quoted), so a glob in a value reaches find(1) as typed and is never expanded against
# the caller's working directory (review round 1, finding 2). Each value is also tried against the scan ROOT with
# `find -maxdepth 0`: find applies -name / -path to its starting point, and `-path '*/tail/*'` matches every ancestor path, so
# a value naming the root's own basename, a tail of the root path, or a glob matching either would prune the WHOLE scan and the
# gate would end in SKIP (exit 0, read as a pass by a consumer). That is refused with exit 2 (review round 1, finding 1).
cli_prune_expr=(); cli_ex_txt=""; cli_applied=""
n_default_prune="${#prune_expr[@]}"
for ex in ${cli_excludes[@]+"${cli_excludes[@]}"}; do
    cli_ex_txt="${cli_ex_txt:+$cli_ex_txt }$ex"
    case "$ex" in
        */*) one_expr=(-path "*/${ex}" -o -path "*/${ex}/*"); one_txt="-path '*/${ex}' -o -path '*/${ex}/*'" ;;
        *)   one_expr=(-name "$ex"); one_txt="-name '${ex}'" ;;
    esac
    cli_applied="${cli_applied:+$cli_applied; }${one_txt}"
    if [ "$root_is_file" -eq 0 ] && [ -n "$(find "$root" -maxdepth 0 -type d \( "${one_expr[@]}" \) -print -quit 2>/dev/null)" ]; then
        echo "${GATE}: --exclude '${ex}' (applied as ${one_txt}) matches the scan root itself or one of its ancestors (${root}): it would prune the whole scan and end in a SKIP; refused" >&2
        exit 2
    fi
    cli_prune_expr+=("${one_expr[@]}" -o)
done
[ "${#cli_prune_expr[@]}" -eq 0 ] || prune_expr+=("${cli_prune_expr[@]}")
# third-party prune (same resolver as the sibling scanner gates): root-anchored, see
# cm_third_party_prune_find_expr in scripts/lib/third_party_prune.sh
if [ "$include_tp" != 1 ] && [ "$root_is_file" -eq 0 ]; then
    # shellcheck source=/dev/null
    tp_lib="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/../lib/third_party_prune.sh"
    if [ -r "$tp_lib" ] && . "$tp_lib" 2>/dev/null; then
        cm_third_party_prune_find_expr "$root"
        # make the exclusion visible: every pruned path is listed (a reader sees what was NOT scanned)
        while IFS= read -r _pp; do
            [ -n "$_pp" ] && echo "ℹ️  ${GATE}: PRUNED (third-party, not scanned): ${_pp}"
        done < <(cm_third_party_prune_paths "$root" 2>/dev/null)
    else
        echo "${GATE}: third_party_prune lib unavailable; scanning third-party trees too (fail closed)" >&2
    fi
fi
# The root check that every explicit --exclude value passes above, run over the DEFAULT list and the THIRD-PARTY list too (review
# round 2, M2): find applies -name / -path to its starting point, so a scan root named like a default entry (`build`, `out`,
# `dist`, `vendor`, `node_modules`, ...), like `third_party` / `site-packages`, or standing under a directory that a path entry
# such as `scripts/gates` names, was pruned as a whole and the gate ended in SKIP (exit 0, read as a pass by a consumer).
# root_prune_hit <find alternatives...>: prints the first alternative (one -name or -path test) that matches the scan ROOT, rc 0.
root_prune_hit() {
    local seg=() t
    for t in "$@" -o; do
        if [ "$t" != -o ]; then seg+=("$t"); continue; fi
        if [ "${#seg[@]}" -gt 0 ] && [ -n "$(find "$root" -maxdepth 0 -type d \( "${seg[@]}" \) -print -quit 2>/dev/null)" ]; then
            printf '%s\n' "${seg[*]}"; return 0
        fi
        seg=()
    done
    return 1
}
if [ "$root_is_file" -eq 0 ]; then
    if rp_hit="$(root_prune_hit ${prune_expr[@]+"${prune_expr[@]:0:n_default_prune}"})"; then
        echo "${GATE}: the scan root ${root} matches the default prune list (find alternative: ${rp_hit}): it would prune the whole scan and end in a SKIP; refused (scan the directory above it, or a root whose name is not on the list)" >&2
        exit 2
    fi
    if rp_hit="$(root_prune_hit ${prune_expr[@]+"${prune_expr[@]:$((n_default_prune + ${#cli_prune_expr[@]}))}"})"; then
        echo "${GATE}: the scan root ${root} matches the third-party prune list (find alternative: ${rp_hit}): it would prune the whole scan and end in a SKIP; refused (scan the directory above it, or pass --include-third-party)" >&2
        exit 2
    fi
fi
# the same prune list WITHOUT the explicit --exclude entries (default + third-party): used only to tell, when nothing is left
# to scan, whether the explicit exclusions are the cause (exit 2) or the tree simply has no source file (SKIP)
nocli_prune_expr=("${prune_expr[@]:0:n_default_prune}" "${prune_expr[@]:$((n_default_prune + ${#cli_prune_expr[@]}))}")
# drop trailing -o
if [ "${#prune_expr[@]}" -gt 0 ]; then
    unset 'prune_expr[${#prune_expr[@]}-1]'
fi
if [ "${#nocli_prune_expr[@]}" -gt 0 ]; then
    unset 'nocli_prune_expr[${#nocli_prune_expr[@]}-1]'
fi

if [ "$root_is_file" -eq 1 ]; then
    files=("$root")
else
mapfile -d '' -t files < <(
    if [ "${#prune_expr[@]}" -gt 0 ]; then
        find "$root" -type d \( "${prune_expr[@]}" \) -prune -o -type f \( "${find_name_expr[@]}" \) -print0
    else
        find "$root" -type f \( "${find_name_expr[@]}" \) -print0
    fi
)
fi

# make every explicit exclusion visible: the excluded directories, their source-file counts and (up to 50) the files
if [ "${#cli_excludes[@]}" -gt 0 ]; then
    if [ "$root_is_file" -eq 1 ]; then
        echo "⚠ ${GATE}: NOTE — --exclude (${cli_ex_txt}) has no effect on a single-file scan root"
    else
        cli_cut=0
        cli_list_expr=("${cli_prune_expr[@]}"); unset 'cli_list_expr[${#cli_list_expr[@]}-1]'   # drop the trailing -o
        # the default and third-party prunes come FIRST (review round 2, L4): a directory below a pruned tree (`node_modules/x/fixtures`,
        # `site-packages/y/fixtures`) is not scanned whatever this flag says, so it is not listed as one of its exclusions, its files
        # are not counted, and an --exclude that matches only inside pruned trees gets the "matched no directory" NOTE
        list_pre=(); [ "${#nocli_prune_expr[@]}" -eq 0 ] || list_pre=(-type d \( "${nocli_prune_expr[@]}" \) -prune -o)
        while IFS= read -r -d '' _xd; do
            cli_cut=$((cli_cut + 1))
            mapfile -d '' -t _xf < <(find "$_xd" ${list_pre[@]+"${list_pre[@]}"} -type f \( "${find_name_expr[@]}" \) -print0 2>/dev/null | sort -z)
            echo "ℹ️  ${GATE}: EXCLUDED (explicit --exclude, not scanned): ${_xd} (${#_xf[@]} source file(s))"
            _xn=0
            for _xp in ${_xf[@]+"${_xf[@]}"}; do
                _xn=$((_xn + 1))
                if [ "$_xn" -le 50 ]; then echo "ℹ️  ${GATE}:   excluded file: ${_xp}"; fi
            done
            [ "$_xn" -le 50 ] || echo "ℹ️  ${GATE}:   ... and $((_xn - 50)) more excluded file(s)"
        done < <(find "$root" ${list_pre[@]+"${list_pre[@]}"} -type d \( "${cli_list_expr[@]}" \) -prune -print0 2>/dev/null | sort -z)
        [ "$cli_cut" -gt 0 ] || echo "⚠ ${GATE}: NOTE — --exclude (${cli_ex_txt}) matched no directory under ${root} (applied as: ${cli_applied})"
    fi
fi

if [ "${#files[@]}" -eq 0 ] && [ "${#cli_excludes[@]}" -gt 0 ] && [ "$root_is_file" -eq 0 ]; then
    # nothing left to scan: when the SAME scan without the explicit --exclude entries finds a source file, the exclusions
    # emptied it, and a SKIP (exit 0, read as a pass by a consumer) would hide every call site: refuse with exit 2 instead
    if [ "${#nocli_prune_expr[@]}" -gt 0 ]; then
        cli_would_scan="$(find "$root" -type d \( "${nocli_prune_expr[@]}" \) -prune -o -type f \( "${find_name_expr[@]}" \) -print -quit 2>/dev/null)"
    else
        cli_would_scan="$(find "$root" -type f \( "${find_name_expr[@]}" \) -print -quit 2>/dev/null)"
    fi
    if [ -n "$cli_would_scan" ]; then
        echo "${GATE}: --exclude (${cli_ex_txt}) left no source file to scan under ${root} (without it, e.g. ${cli_would_scan} would be scanned); refused, not a SKIP" >&2
        exit 2
    fi
fi

if [ "${#files[@]}" -eq 0 ]; then
    echo "⏭ ${GATE}: SKIP — topology_unsupported: no source files under scan (root=$root, ext=[$exts])"
    exit 0
fi

command -v python3 >/dev/null 2>&1 || { echo "${GATE}: python3 is required (comment/string extraction)" >&2; exit 2; }

# ── Dangerous call-site ERE (comment-free text, STRINGS KEPT) ──────────────
#   * Python/Go/Rust/C:  killpg(          — os.killpg / killpg / nix::killpg
#   * Go:                Kill(-  / Kill(0-  — process-GROUP form (negative pgid)
#   * C/generic:         kill(-           — kill(-pid,sig) process-group form
#   * negation:          kill(pg * -1, sig) — a negated pgid spelled as a product (Go/C/Python)
#   * shell:             pkill -g         — pkill's explicit process-group flag
#   The shell `kill [opts] -<target>` forms are NOT decided by a regex any more: they go through the
#   one operand classifier (SHAWK below), which reads the operands in order and so tells a SIGNAL
#   operand (`kill -"$sig" "$pid"`) from a negated-pgid TARGET (`kill -9 -"$pg"`, `kill -- -$1`).
#   (A bare non-call `killpg` reference is finding type B, decided on the non-string view; an exact
#   "killpg" string is type C.)
QCH=$'["\']'
# pkill is NOT decided by a regex: PKAWK (below) reads it STRUCTURALLY. Every complete quoted string is
# replaced by a placeholder (escape-aware), the de-quoted text is split into segments (; & | ( ` {) and
# EVERY `pkill` word found is scanned token by token for a group option (`-g`, `-gN`, `-fg`, `--pgroup`,
# `--pgroup=P`); fail CLOSED: an unterminated quote is dropped and the rest scanned as plain text. The
# contents of a quoted string are scanned again as a command line of their own (so `os.system("pkill -g 1")`
# and `sh -c 'pkill -g 1'` are found), but there `pkill` must stand at command position (first word, after
# ; & | ( ` or a command word, or after a non-plain word such as `$SUDO` / `X=1` / `!`), so prose such as
# `echo "use pkill -g ..."` and a quoted `-f` pattern such as "worker -tag x" stay quiet.
# kill(0, sig) / Kill(0, sig) signals the CALLER'S OWN process group (pid 0), kill(~pg + 1, sig) is -pg.
ZERO_COMPL='(^|[^[:alnum:]_])[Kk]ill[[:space:]]*\([[:space:]]*(0[[:space:]]*,|~)'
CALL_ERE='killpg[[:space:]]*\(|(^|[^[:alnum:]_])Kill[[:space:]]*\([[:space:](]*(0[[:space:]]*)?-|(^|[^[:alnum:]_])kill[[:space:]]*\([[:space:](]*(0[[:space:]]*)?-|from_raw[[:space:]]*\([[:space:](]*(0[[:space:]]*)?-|(^|[^[:alnum:]_])[Kk]ill[[:space:]]*\([^,)]*\*[[:space:]]*-[[:space:]]*1|'"${ZERO_COMPL}"''
BARE_KILLPG='(^|[^A-Za-z0-9_])killpg([^A-Za-z0-9_]|$)'

# ── Guard must be scoped to THE CALL'S OWN TARGET, in the RIGHT direction ───
# extract_target <matched-line> — prints the call's target identifier (a bare name or a dotted-attribute
# chain such as `self._pgid`), or nothing when the target is not a plain identifier (a nested call
# expression, an arithmetic expression). An unextractable target is UNGUARDED — conservative by design
# (§11.4.101/§11.4.201): the anchor's own prescribed idiom binds the pgid to a variable and guards it.
# (The shell `kill` forms never come through here: SHAWK reports their target identifier itself.)
extract_target() {
    printf '%s\n' "$1" | sed -E \
        -e 's/.*killpg[[:space:]]*\(//' \
        -e 's/.*syscall\.Kill[[:space:]]*\(//' \
        -e 's/.*[^A-Za-z0-9_][Kk]ill[[:space:]]*\(//' \
        -e 's/^[[:space:]]*([A-Za-z_][A-Za-z0-9_:]*::)?[A-Za-z_]*from_raw[[:space:]]*\(//' \
        -e 's/^[[:space:]]*0[[:space:]]*-/-/' \
        | sed -nE 's/^[[:space:]]*-?[[:space:]]*"?\$?\{?([A-Za-z_][A-Za-z0-9_.]*).*/\1/p'
}

# target_guarded <window-text> <target-identifier>
#   0 (guarded) iff the window establishes `target > 1` with a comparator of the RIGHT direction (see the
#   header): T > N / T <= N with N>=1, T >= N / T < N with N>=2, and the mirrored operand order; shell
#   -gt/-le/-ge/-lt likewise. `T >= 1` and `T < 1` are NOT guards (pgid == 1 stays reachable). Any `.` in
#   a dotted chain is regex-escaped. Here-strings (not `printf | grep -q`) avoid the SIGPIPE x pipefail
#   class on a large window (§11.4.276(C)).
NUM1='[1-9][0-9]*'
NUM2='([2-9]|[1-9][0-9]+)'
FILL_L=$'[]"\'})[:space:]]*'
FILL_R=$'[[:space:]"\'${(]*'
target_guarded() {
    _tg_window="$1"; _tg_ident="$2"
    [ -n "$_tg_ident" ] || return 1
    _tg_re="$(sed 's/[.$]/\\&/g' <<<"$_tg_ident")"
    # A `.` is part of an identifier chain on either side: `self.pg > 1` does not guard a bare `pg`, and `1 < pg.x`
    # does not guard `pg` (review r4).
    _tg_t="(^|[^A-Za-z0-9_.])${_tg_re}${FILL_L}"
    _tg_tail='([^0-9.]|$)'
    _tg_ml='(^|[^0-9.A-Za-z_])'
    _tg_mr="${FILL_R}${_tg_re}"'([^A-Za-z0-9_.]|$)'
    grep -qE \
"${_tg_t}(>|-gt)[[:space:]]*${NUM1}${_tg_tail}|${_tg_t}(<=|-le)[[:space:]]*${NUM1}${_tg_tail}|${_tg_t}(>=|-ge)[[:space:]]*${NUM2}${_tg_tail}|${_tg_t}(<|-lt)[[:space:]]*${NUM2}${_tg_tail}|${_tg_ml}${NUM1}[[:space:]]*(<|-lt)${_tg_mr}|${_tg_ml}${NUM2}[[:space:]]*(<=|-le)${_tg_mr}|${_tg_ml}${NUM1}[[:space:]]*(>=|-ge)${_tg_mr}|${_tg_ml}${NUM2}[[:space:]]*(>|-gt)${_tg_mr}" \
        <<<"$_tg_window"
}

# ── Numeric-literal target ⇒ ALWAYS unguarded (§11.4.201 false-negative fix) ─
# A call whose process-group target is a NUMERIC LITERAL (`os.killpg(1, ...)`, `kill(-1, sig)`,
# `syscall.Kill(-1, ...)`, `pkill -g 1`, `kill -9 -1`) is the BOB-126 disaster syscall spelled out in
# source. No guard can make a hardcoded `1` safe; refusing to guess is the conservative-safe default.
LITERAL_TARGET_ERE='killpg[[:space:]]*\([[:space:]]*[0-9]|syscall\.Kill[[:space:]]*\([[:space:](]*-[[:space:]]*[0-9]|(^|[^[:alnum:]_])kill[[:space:]]*\([[:space:](]*-[[:space:]]*[0-9]|(^|[^[:alnum:]_])Kill[[:space:]]*\([[:space:](]*(0[[:space:]]*)?-[[:space:]]*[0-9]|(^|[^[:alnum:]_])kill[[:space:]]*\([[:space:]]*0[[:space:]]*-[[:space:]]*[0-9]|from_raw[[:space:]]*\([[:space:]]*-[[:space:]]*[0-9]|(^|[^[:alnum:]_])[Kk]ill[[:space:]]*\([[:space:]]*0[[:space:]]*,'

# ── The shell-kill OPERAND CLASSIFIER (POSIX awk; no gensub, no {n,m}) ──────────────────────────────────
# Input: "LINENO<TAB>TEXT" records (the strings-kept view, continuation lines already joined; python
# argv lists spread over several lines arrive pre-joined from the extractor). Output: one
# "LINENO<TAB>KIND<TAB>IDENT" per group-kill target found. KIND is LIT (numeric target: unguardable) or
# VAR (a variable / expansion; IDENT is its name, empty when it is not a plain name: $1 $! $@ $* $((..))
# $(..) \$x %d {} ... => unguarded by construction). The text is normalised first (quotes dropped, list
# punctuation turned into blanks) so `kill -s "$sg" -- "-$pg"`, ["kill","-9","-1"] and f"kill -9 -{pg}"
# read the same way. Operands after the kill word are read IN ORDER: `-s`/`-n` consume their argument;
# `--` ends the options; the FIRST dash operand is the signal spec unless it is a lone variable with
# nothing after it (the old `kill -"$pgid"` idiom); every later dash operand is a target. A signal
# operand FOLLOWED BY A PID (`kill -"$sig" "$pid"`, `kill -$s $p`) is therefore not a target, and a
# `-0` / `-s 0` liveness probe delivers no signal at all (kill(2)) and is never flagged.
read -r -d '' SHAWK <<'AWKEOF' || true
BEGIN { FS = "\t" }
function isredir(t) { return (t ~ /^[0-9]*[<>]/ || t ~ /^&[>]/) }
function redirnext(t) { return (t ~ /^[0-9]*[<>]+&?-?$/ || t ~ /^&[>]+$/) }
function skipnoise(k,    t) {
    while (k <= n) {
        t = tk[k]
        if (t == "" || t == "+") { k++; continue }
        if (isredir(t)) { if (redirnext(t)) k++; k++; continue }
        break
    }
    return k
}
function classify(t,    r, r2, id) {
    r = substr(t, 2)
    if (r ~ /^[0-9]/ || r ~ /^\\[0-9]/) { print ln "\tLIT\t"; return }
    if (r ~ /^\$/ || r ~ /^`/ || r ~ /^%/ || r ~ /^\\/ || r ~ /^\002/) {
        r2 = r
        sub(/^\$\{?/, "", r2)
        sub(/^\002/, "", r2)
        id = ""
        # the WHOLE dotted chain (`$self.pg`, rendered from a python field or `+` operand): a guard must name all of it
        if (match(r2, /^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*/)) id = substr(r2, 1, RLENGTH)
        # A single positional parameter ($1 / ${1}, not $10) is a plain name for guard purposes: the guard
        # must compare THAT parameter ("$1" -gt 1). $! $@ $* $$ $((..)) $(..) stay non-names (unguarded).
        else if (r ~ /^\$\{?[0-9]\}?([^0-9A-Za-z_]|$)/) { match(r, /[0-9]/); id = "$" substr(r, RSTART, 1) }
        print ln "\tVAR\t" id
    }
}
{
    ln = $1
    txt = $0
    sub(/^[^\t]*\t/, "", txt)
    txt = " " txt
    gsub(/[ ,\[(+=][fFrRbBuU][fFrRbBuU]?["']/, " \"", txt)
    gsub(/"/, "", txt)
    gsub(/'/, "", txt)
    gsub(/,/, " ", txt)
    gsub(/\[/, " ", txt)
    gsub(/\]/, " ", txt)
    # a braced PLAIN identifier `${name}` / `${1}` is the same target as `$name` / `$1` (strip the braces before the
    # generic brace->space rewrite below, which would otherwise split `-${pg}` into `-$` and `pg`); any other braced
    # form (`${x:-1}`, `${!x}`, `${#x}`, `${x%..}`) is left alone and stays a non-name (unguarded).
    while (match(txt, /\$\{([A-Za-z_][A-Za-z0-9_]*|[0-9])\}/)) {
        txt = substr(txt, 1, RSTART - 1) "$" substr(txt, RSTART + 2, RLENGTH - 3) substr(txt, RSTART + RLENGTH)
    }
    gsub(/-\{/, "-\002", txt)
    gsub(/\$\(/, "$\003", txt)
    gsub(/[(){}]/, " ", txt)
    gsub(/&&/, ";", txt)
    gsub(/\|\|/, ";", txt)
    gsub(/2>&1/, " ", txt)
    nseg = split(txt, seg, /[;&|]/)
    for (s = 1; s <= nseg; s++) {
        n = split(seg[s], tk, /[ \t]+/)
        kpos = 0
        for (i = 1; i <= n; i++) {
            t = tk[i]
            sub(/^[$`\003<>]*/, "", t)
            sub(/^[A-Za-z_][A-Za-z0-9_]*=/, "", t)
            sub(/^[$`\003<>]*/, "", t)
            if (t == "kill" || t ~ /\/kill$/ || t ~ /[A-Za-z0-9_]\.kill$/) { kpos = i; break }
        }
        if (!kpos) continue
        dd = 0; sigdone = 0; skip = 0; seenpid = 0
        # A bare `0` operand is the caller's own process group, but prose such as `after kill 0 times` must
        # not fire: it counts only when `kill` starts the command or follows a command-introducing word.
        pv = ""
        for (q = kpos - 1; q >= 1; q--) if (tk[q] != "") { pv = tk[q]; break }
        zok = (pv == "" || pv !~ /^[A-Za-z]+$/ || pv ~ /^(sudo|timeout|env|command|exec|nohup|xargs|then|do|else|if|time|system|popen|run|call|check_call|check_output|Popen|Command|sh|bash|eval|trap)$/)
        i = kpos + 1
        while (i <= n && !skip) {
            i = skipnoise(i)
            if (i > n) break
            t = tk[i]
            if (t == "--") { dd = 1; i++; continue }
            if (t ~ /^0+$/ && !seenpid && zok) { print ln "\tLIT\t"; i++; continue }   # pid 0 = the caller's own process group
            if (substr(t, 1, 1) != "-" || length(t) < 2) { seenpid = 1; i++; continue }
            if (!dd && !sigdone) {
                if (t == "-0") { skip = 1; break }
                if (t == "-s" || t == "-n" || t == "-S") {
                    sigdone = 1
                    j = skipnoise(i + 1)
                    if (j <= n && tk[j] == "0") skip = 1
                    i = j + 1
                    continue
                }
                j = skipnoise(i + 1)
                lone = (j > n)
                r = substr(t, 2)
                forced = (r ~ /^\$\003/ || r ~ /^`/)
                if ((lone || forced) && (r ~ /^\$/ || r ~ /^`/ || r ~ /^%/ || r ~ /^\002/ || r ~ /^\\/)) {
                    classify(t)
                } else if (lone && r ~ /^[0-9]/) {
                    # a bare numeric option with no operand is a signal spec, not a target
                }
                sigdone = 1
                i++
                continue
            }
            classify(t)
            i++
        }
    }
}
AWKEOF

# ── The pkill group-option scanner (POSIX awk; recursive via explicit depth) ────────────────────────────
# Same input and output records as SHAWK. See the comment above CALL_ERE for the rules.
read -r -d '' PKAWK <<'AWKEOF' || true
BEGIN { FS = "\t" }
function emit(op,    r, id) {
    if (op == "" || op ~ /^\001/) { print ln "\tVAR\t"; return }
    if (op ~ /^[0-9]/) { print ln "\tLIT\t"; return }
    id = ""
    if (op ~ /^\$\{?[0-9]\}?([^0-9A-Za-z_]|$)/) { match(op, /[0-9]/); id = "$" substr(op, RSTART, 1) }
    else {
        r = op
        sub(/^[\\$`{"'~]+/, "", r)
        if (match(r, /^[A-Za-z_][A-Za-z0-9_.]*/)) id = substr(r, 1, RLENGTH)
    }
    print ln "\tVAR\t" id
}
function tokscan(o, strmode,    nseg, s, n, tk, i, k, t, ch, found, pos, pv, q, zok, rest, op, j) {
    gsub(/[,\[\]]/, " ", o)
    gsub(/(str|int)\(/, " ", o)
    gsub(/2>&1/, " ", o)
    gsub(/&>/, " > ", o)
    gsub(/&&/, ";", o)
    gsub(/\|\|/, ";", o)
    gsub(/\$\(/, " ; ", o)
    gsub(/[(`{]/, " ; ", o)
    gsub(/[)}]/, " ", o)
    nseg = split(o, sg, /[;&|]/)
    for (s = 1; s <= nseg; s++) {
        n = split(sg[s], tk, /[ \t]+/)
        for (pos = 1; pos <= n; pos++) {
            t = tk[pos]
            if (!(t == "pkill" || t ~ /\/pkill$/)) continue
            if (strmode) {
                pv = ""
                for (q = pos - 1; q >= 1; q--) if (tk[q] != "") { pv = tk[q]; break }
                zok = (pv == "" || pv !~ /^[A-Za-z]+$/ || pv ~ /^(sudo|doas|timeout|env|command|exec|nohup|nice|ionice|setsid|stdbuf|xargs|then|do|else|elif|if|while|until|time|system|popen|run|call|check_call|check_output|Popen|Command|sh|bash|eval|trap)$/)
                if (!zok) continue
            }
            for (i = pos + 1; i <= n; i++) {
                t = tk[i]
                if (t == "" || t == "\001") continue
                if (t ~ /^--pg[a-z]*/) {
                    rest = t; sub(/^--pg[a-z]*=?/, "", rest)
                    if (rest == "") { op = ""; for (j = i + 1; j <= n; j++) if (tk[j] != "") { op = tk[j]; break }; emit(op) } else emit(rest)
                    continue
                }
                if (substr(t, 1, 1) != "-" || substr(t, 2, 1) == "-") continue
                found = 0
                for (k = 2; k <= length(t); k++) {
                    ch = substr(t, k, 1)
                    if (ch == "g") { found = k; break }
                    if (ch !~ /[A-Za-z0-9]/) break
                }
                if (!found) continue
                rest = substr(t, found + 1)
                if (rest == "") { op = ""; for (j = i + 1; j <= n; j++) if (tk[j] != "") { op = tk[j]; break }; emit(op) } else emit(rest)
            }
        }
    }
}
function scan(s, strmode, depth,    i, L, c, d, k, out, cont, m) {
    out = ""; nsc[depth] = 0; i = 1; L = length(s)
    while (i <= L) {
        c = substr(s, i, 1)
        if (c == "\\") { out = out c substr(s, i + 1, 1); i += 2; continue }
        if (c == "\"" || c == "'") {
            k = i + 1
            while (k <= L) {
                d = substr(s, k, 1)
                if (d == "\\") { k += 2; continue }
                if (d == c) break
                k++
            }
            if (k > L) { out = out " "; i++; continue }
            cont = substr(s, i + 1, k - i - 1)
            if (cont ~ /[ \t]/) { nsc[depth]++; sc[depth, nsc[depth]] = cont; out = out " \001 " }
            else out = out " " cont " "
            i = k + 1
            continue
        }
        out = out c
        i++
    }
    tokscan(out, strmode)
    if (depth < 6) { for (m = 1; m <= nsc[depth]; m++) scan(sc[depth, m], 1, depth + 1) }
    else { for (m = 1; m <= nsc[depth]; m++) tokscan(sc[depth, m], 0) }
}
{
    ln = $1
    txt = $0
    sub(/^[^\t]*\t/, "", txt)
    scan(txt, 0, 1)
}
AWKEOF

# Backslash-continued lines are one logical command line: join them, attributing the record to the
# FIRST physical line (`kill -9 \<newline> -1`).
read -r -d '' JOINAWK <<'AWKEOF' || true
function flush() { if (have) print first "\t" buf; have = 0; buf = "" }
{
    t = $0
    if (!have) { first = NR; have = 1; buf = "" }
    if (t ~ /\\[ \t]*$/) { sub(/\\[ \t]*$/, "", t); buf = buf t " "; next }
    buf = buf t
    flush()
}
END { flush() }
AWKEOF

# ── The comment / string extractor (python3, stdlib only) ───────────────────
# Usage: helper LANG(py|sh|c) FILE ALLOWOK KEEPOUT NSOUT COUT MARKOUT WINOUT JOINOUT SHVOUT
#   KEEPOUT  line-preserving text: real comments blanked, STRINGS KEPT        (finding type A)
#   NSOUT    line-preserving text: comments AND string contents blanked        (finding type B)
#   COUT     one line number per line carrying an exact `killpg` string literal (finding type C)
#   MARKOUT  "KIND<TAB>file:line<TAB>reason" for every audited-marker use (KIND ALLOWED|IGNORED|IGNORED_HD),
#            every record newline-terminated
#   WINOUT   the per-line view the guard WINDOW is read from (python / python-heredoc: strings blanked,
#            so a string can never fake a guard; shell / C-like: strings kept)
#   JOINOUT  "LINE<TAB>TEXT" records: string items of one argv list / concatenation that span several
#            lines, joined (attributed to the first item's line), and every lone f-string with a replacement
#            field; f-string fields are rendered ($name, $a.b, digits, or $(?) for anything else)
#   SHVOUT   the shell-operand view the kill / pkill classifiers read: KEEPOUT with every f-string that has a
#            replacement field blanked (python and python heredoc bodies; it equals KEEPOUT otherwise)
# A line carrying a valid marker on an allow-path is blanked entirely in every view. Exit 3 = cannot
# analyse (python tokenize failure, NUL byte): the gate treats that as a FAIL, never a pass.
read -r -d '' PYHELPER <<'PYEOF' || true
import ast
import io
import re
import sys
import tokenize
import unicodedata

MARK = re.compile(r'killpg-gate:allow[ \t]+(\S.*)')
STRKILL = re.compile(r'''(["'])(?:[A-Za-z_][A-Za-z0-9_]*\.)*killpg\1''')


def blank(view, sr, sc, er, ec):
    if sr == er:
        row = view[sr - 1]
        for i in range(sc, min(ec, len(row))):
            row[i] = ' '
        return
    row = view[sr - 1]
    for i in range(sc, len(row)):
        row[i] = ' '
    for r in range(sr + 1, er):
        rw = view[r - 1]
        for i in range(len(rw)):
            rw[i] = ' '
    if er - 1 < len(view):
        rw = view[er - 1]
        for i in range(min(ec, len(rw))):
            rw[i] = ' '


def strbody(src):
    m = re.match(r'^[A-Za-z]*("""|\'\'\'|"|\')(.*)\1$', src, re.S)
    return m.group(2) if m else src


def strval(src):
    """The RUNTIME value of a STRING token and whether it differs from the text between its quotes (review r4): escape
    sequences decoded (`\\n`, `\\x31`, `\\061`, `\\u0031`, `\\N{...}`, a backslash-newline), a bytes literal read as
    latin-1. A raw literal, or one that does not evaluate (on Python < 3.12 an f-string is one STRING token), is its
    source text."""
    body = strbody(src)
    pre = re.match(r'^[A-Za-z]*', src).group(0).lower()
    if 'r' in pre or 'f' in pre or 't' in pre:
        return body, False
    try:
        v = ast.literal_eval(src)
    except Exception:
        return body, False
    if isinstance(v, bytes):
        v = v.decode('latin-1')
    if not isinstance(v, str):
        return body, False
    return v, v != body


def shell_lit(s):
    """A `$` written INSIDE a Python string is the shell's own expansion of the child's environment, never the Python
    name of the same spelling: a guard on the Python name `pg` does not bound `$pg` (review r4). It is spelled `$\\x04`
    for the operand classifiers, so the operand is never a plain name and no guard clears it. A `$name` produced by
    render_operand (a field or a `+` operand) IS the Python name and keeps its spelling."""
    return s.replace('$', '$\x04')


def fmid_val(start, mid):
    """The runtime value of one literal part (FSTRING_MIDDLE) of the f-string that FSTRING_START `start` opens:
    escapes decoded unless the f-string is raw; the part is evaluated inside the f-string's own quotes, and a part that
    does not evaluate there stays as written."""
    pre = re.match(r'^[A-Za-z]*', start).group(0)
    if 'r' in pre.lower():
        return mid
    q = start[len(pre):]
    try:
        v = ast.literal_eval(q + mid + q)
    except Exception:
        return mid
    return v if isinstance(v, str) else mid


# One-argument calls that hand the value of their argument through unchanged for a pgid > 1 (so a guard on the
# argument still holds for the result). `int` is NOT one of them: int(1.5) is 1, so a float that passed `pg > 1`
# reaches kill as -1 (review r4). round / math.floor / math.trunc are not listed either.
_WRAP = {'str', 'repr', 'format', 'abs', 'float', 'oct', 'hex'}
FS_MID = getattr(tokenize, 'FSTRING_MIDDLE', None)


def _matched(ts, a, b):
    """True when ts[a] opens a bracket whose matching closer is exactly ts[b]."""
    depth = 0
    for k in range(a, b + 1):
        s = ts[k].string if ts[k].type == tokenize.OP else ''
        if s in ('(', '[', '{'):
            depth += 1
        elif s in (')', ']', '}'):
            depth -= 1
            if depth == 0:
                return k == b
    return False


def render_operand(ts):
    """An operand (its tokens) spelled the way the shell-operand classifier reads it: the digits of an integer
    literal, `$<chain>` for a plain identifier chain (`pg`, `self.pg`, the WHOLE chain), else `$(?)` (never a plain
    name, so no guard can clear it). Outer parentheses and one-argument _WRAP calls are removed first."""
    ts = [x for x in ts if x.type not in (tokenize.NL, tokenize.COMMENT)]
    while ts:
        if len(ts) >= 2 and ts[0].type == tokenize.OP and ts[0].string == '(' and _matched(ts, 0, len(ts) - 1):
            ts = ts[1:-1]
        elif len(ts) >= 3 and ts[0].type == tokenize.NAME and ts[0].string in _WRAP and ts[1].type == tokenize.OP \
                and ts[1].string == '(' and _matched(ts, 1, len(ts) - 1):
            ts = ts[2:-1]
        else:
            break
    if len(ts) == 1 and ts[0].type == tokenize.NUMBER and re.fullmatch(r'[0-9]+', ts[0].string):
        return ts[0].string
    if len(ts) % 2 == 1 and all(x.type == tokenize.NAME for x in ts[0::2]) and \
            all(x.type == tokenize.OP and x.string == '.' for x in ts[1::2]):
        return '$' + '.'.join(unicodedata.normalize('NFKC', x.string) for x in ts[0::2])
    return '$(?)'


def render_field(body):
    """One replacement field of an f-string (the tokens between its braces, NL and COMMENT removed). The expression
    is spelled by render_operand when the conversion is none, !s, !r or !a, the format spec is empty or `d`, and there
    is no self-documenting `=`; anything else is `$(?)`: `{pg:x}` and `{pg - 1}` hand kill another number."""
    depth = 0
    cut = len(body)
    for q, x in enumerate(body):
        if x.type != tokenize.OP:
            continue
        if x.string in ('(', '[', '{'):
            depth += 1
        elif x.string in (')', ']', '}'):
            depth -= 1
        elif depth == 0 and x.string in ('!', ':', '='):
            cut = q
            break
    expr, rest = body[:cut], body[cut:]
    if rest and rest[0].string == '!':
        if len(rest) < 2 or rest[1].type != tokenize.NAME or rest[1].string not in ('s', 'r', 'a'):
            return '$(?)'
        rest = rest[2:]
    if rest and rest[0].type == tokenize.OP and rest[0].string == ':':
        spec = rest[1:]
        ok_d = len(spec) == 1 and spec[0].type == FS_MID and spec[0].string == 'd'
        if not (len(spec) == 0 or ok_d):
            return '$(?)'
        rest = []
    if rest:
        return '$(?)'
    return render_operand(expr)


def render_fstring(toks, i, j):
    """The f-string toks[i] .. toks[j - 1] (FSTRING_START .. FSTRING_END) as text: its literal parts with their escapes
    decoded (fmid_val), each replacement field spelled by render_field (review r4, round-3 F1: the raw source was used
    before, so a blank or a comment inside a field split the operand and `-{ pg }` reached the classifier as a signal
    spec). When it has a field or a decoded escape, a line break separates commands (` ; `): its raw text is blanked
    from the shell-operand view, so the record is the only reading and must not merge two command lines into one.
    Returns (text, number of fields, whether an escape changed a literal part)."""
    out = []
    nf = 0
    dec = False
    k = i + 1
    while k < j - 1:
        t = toks[k]
        if FS_MID is not None and t.type == FS_MID:
            v = fmid_val(toks[i].string, t.string)
            dec = dec or v != t.string
            out.append(shell_lit(v))
            k += 1
        elif t.type == tokenize.OP and t.string == '{':
            depth = 0
            m = k
            while m < j - 1:
                x = toks[m]
                if x.type == tokenize.OP and x.string in ('(', '[', '{'):
                    depth += 1
                elif x.type == tokenize.OP and x.string in (')', ']', '}'):
                    depth -= 1
                    if depth == 0:
                        break
                m += 1
            body = [x for x in toks[k + 1:m] if x.type not in (tokenize.NL, tokenize.COMMENT)]
            out.append(render_field(body))
            nf += 1
            k = m + 1
        else:
            k += 1
    txt = ''.join(out)
    if nf or dec:
        txt = re.sub(r'[\r\n]+', ' ; ', txt)
    return txt, nf, dec


def plus_expr(toks, i, fstr_start):
    """The operand after a `+` when it is NOT a string: returns (placeholder, next index) or None.
    Consumes tokens up to a `,` `)` `]` `}` or a further `+` at depth 0 and spells them with render_operand: the
    digits of an integer literal (`str(1)` -> `1`), `$<chain>` for a plain identifier chain, also in parentheses or in
    one _WRAP call (`str(self.pg)` -> `$self.pg`), else `$(?)` (`str(pg - 1)`: never a plain name, so no guard can
    clear it). Review r4: the LAST name was used before, so `str(pg - 1)` and `str(self.pg)` read as `$pg`."""
    n = len(toks)
    while i < n and toks[i].type in (tokenize.NL, tokenize.COMMENT):
        i += 1
    if i >= n:
        return None
    first = toks[i]
    if first.type == tokenize.STRING or (fstr_start is not None and first.type == fstr_start):
        return None
    depth = 0
    ops = []
    j = i
    while j < n:
        t = toks[j]
        if t.type in (tokenize.NL, tokenize.COMMENT):
            j += 1
            continue
        if t.type in (tokenize.NEWLINE, tokenize.ENDMARKER):
            break
        if t.type == tokenize.OP:
            if t.string in ('(', '[', '{'):
                depth += 1
            elif t.string in (')', ']', '}'):
                if depth == 0:
                    break
                depth -= 1
            elif depth == 0 and t.string in (',', '+'):
                break
        elif t.type == tokenize.STRING or (fstr_start is not None and t.type == fstr_start):
            return None
        ops.append(t)
        j += 1
    return render_operand(ops), j


def joined_records(toks, lines, fstr_start, fstr_end):
    """Runs of >= 2 string items separated only by `,` / `+` / nothing (adjacent literals) / newlines (an argv list or
    a concatenation that spans lines) joined into one record, attributed to the first item's line; a lone item whose
    runtime value differs from its source text (an f-string with a field, a decoded escape) is a record too. Each record
    also carries the line its last item ends on, so an audited marker can drop a record only when the whole record sits
    on the marker's line. Items are runtime values: escapes decoded, f-string fields rendered (review r4)."""
    recs = []
    cur = []
    plus = []
    rend = []
    first = [0]
    last = [0]
    pend = [False]
    # adj: the previous significant token was a string item, so a string item that follows directly is glued to it
    # with no blank (`"kill -9 -" "1"` is `kill -9 -1`, `"kill" "pg"` is `killpg`; review r4).
    adj = [False]

    def flush():
        if len(cur) >= 2:
            # `+` concatenation joins WITHOUT a blank ("kill" + "pg" is "killpg"); a list comma joins with one.
            # A list item that holds blanks keeps its boundary as a double-quoted string (`["pkill","-f","a -g 5"]`
            # -> `pkill -f "a -g 5"`), so a quoted -f pattern is never mistaken for options.
            def item(k):
                glued = plus[k] or (k + 1 < len(cur) and plus[k + 1])
                if glued or not re.search(r'\s', cur[k]):
                    return cur[k]
                return '"' + cur[k].replace('\\', '\\\\').replace('"', '\\"') + '"'
            txt = item(0)
            for k in range(1, len(cur)):
                txt += ('' if plus[k] else ' ') + item(k)
            recs.append((first[0], txt, any(plus[1:]), last[0]))
        elif len(cur) == 1 and rend[0]:
            # A lone item whose runtime value differs from its source text (an f-string with a replacement field, a
            # string with a decoded escape: a command line handed to a shell, os.system, ...) is a record of its own:
            # its raw text is blanked from the shell-operand view (scan_py), so its value and its span decide, exactly
            # as for a joined record (review r4).
            recs.append((first[0], cur[0], False, last[0]))
        del cur[:]
        del plus[:]
        del rend[:]
        pend[0] = False
        adj[0] = False

    i = 0
    n = len(toks)
    while i < n:
        t = toks[i]
        if t.type == tokenize.STRING:
            if not cur:
                first[0] = t.start[0]
            val, dec = strval(t.string)
            val = shell_lit(val)
            cur.append(re.sub(r'[\r\n]+', ' ; ', val) if dec else val)
            rend.append(dec)
            last[0] = t.end[0]
            plus.append(pend[0] or adj[0])
            pend[0] = False
            adj[0] = True
            i += 1
        elif fstr_start is not None and t.type == fstr_start:
            depth = 1
            j = i + 1
            while j < n and depth > 0:
                if toks[j].type == fstr_start:
                    depth += 1
                elif toks[j].type == fstr_end:
                    depth -= 1
                j += 1
            if not cur:
                first[0] = t.start[0]
            txt, nf, dec = render_fstring(toks, i, j)
            cur.append(txt)
            rend.append(nf > 0 or dec)
            last[0] = toks[j - 1].end[0]
            plus.append(pend[0] or adj[0])
            pend[0] = False
            adj[0] = True
            i = j
        elif t.type == tokenize.OP and t.string == '+' and cur and plus_expr(toks, i + 1, fstr_start) is not None:
            # `"-" + str(pg)`: a non-string operand of a concatenation. It is spelled into the record as a
            # shell-style variable (`$pg`) or its literal digits, so the operand classifier sees `-$pg` / `-1`.
            txt, j = plus_expr(toks, i + 1, fstr_start)
            cur.append(txt)
            rend.append(False)
            last[0] = toks[j - 1].end[0]
            plus.append(True)
            pend[0] = False
            adj[0] = False
            i = j
        elif t.type == tokenize.OP and t.string in (',', '+'):
            pend[0] = (t.string == '+')
            adj[0] = False
            i += 1
        elif t.type in (tokenize.NL, tokenize.COMMENT):
            i += 1
        elif t.type == tokenize.OP and t.string in ('[', '(') and not cur:
            i += 1
        else:
            flush()
            i += 1
    flush()
    return recs


def scan_py(text, lines):
    keep = [list(l) for l in lines]
    ns = [list(l) for l in lines]
    marks = {}
    cl = set()
    try:
        toks = list(tokenize.generate_tokens(io.StringIO(text).readline))
    except (tokenize.TokenError, SyntaxError, ValueError):
        raise ValueError('untokenizable')
    skip = (tokenize.NL, tokenize.NEWLINE, tokenize.COMMENT, tokenize.INDENT, tokenize.DEDENT)
    # A t-string (3.14+) is a template object, never code: blanked like a string, so it can never fake a guard.
    fstr = {getattr(tokenize, n) for n in ('FSTRING_START', 'FSTRING_MIDDLE', 'FSTRING_END', 'TSTRING_START', 'TSTRING_MIDDLE', 'TSTRING_END')
            if hasattr(tokenize, n)}

    dspans = []   # STRING tokens whose runtime value differs from their text: read only through their record

    def neighbour(i, step):
        j = i + step
        while 0 <= j < len(toks):
            if toks[j].type not in skip:
                return toks[j]
            j += step
        return None

    for i, tok in enumerate(toks):
        (sr, sc), (er, ec) = tok.start, tok.end
        if tok.type == tokenize.COMMENT:
            m = MARK.search(tok.string)
            if m:
                marks[sr] = m.group(1)
            blank(keep, sr, sc, er, ec)
            blank(ns, sr, sc, er, ec)
        elif tok.type == tokenize.STRING or tok.type in fstr:
            blank(ns, sr, sc, er, ec)
            if tok.type == tokenize.STRING:
                sval, sdec = strval(tok.string)
                if sdec:
                    dspans.append((sr, sc, er, ec))
                if re.fullmatch(r'(?:[A-Za-z_][A-Za-z0-9_]*\.)*killpg', sval):
                    prv, nxt = neighbour(i, -1), neighbour(i, 1)
                    cmp_ = (prv is not None and prv.type == tokenize.OP and prv.string in ('==', '!=')) or \
                           (nxt is not None and nxt.type == tokenize.OP and nxt.string in ('==', '!='))
                    if not cmp_:
                        cl.add(sr)
    fs = getattr(tokenize, 'FSTRING_START', None)
    fe = getattr(tokenize, 'FSTRING_END', None)
    # The SHELL-OPERAND view (input of the kill / pkill classifiers): the strings-kept view with every string whose
    # runtime value differs from its text blanked: an f-string with a replacement field or a decoded escape, a string
    # with a decoded escape. Such a string always reaches the classifiers as a record of joined_records (with other
    # items, or as a lone record) holding its value; its raw text would read `-{ pg }` as a signal spec, `-{pg - 1}` as
    # `-$pg` (cleared by a guard on pg) and `1\nkill -9 -1` as one command. Type A calls are still matched on the
    # strings-kept view, so a call spelled in the raw text is never hidden (review r4).
    shv = [list(r) for r in keep]
    for sr, sc, er, ec in dspans:
        blank(shv, sr, sc, er, ec)
    i = 0
    while fs is not None and i < len(toks):
        if toks[i].type != fs:
            i += 1
            continue
        depth = 1
        j = i + 1
        while j < len(toks) and depth > 0:
            if toks[j].type == fs:
                depth += 1
            elif toks[j].type == fe:
                depth -= 1
            j += 1
        _txt, nf, dec = render_fstring(toks, i, j)
        if nf or dec:
            (sr, sc), (er, ec) = toks[i].start, toks[j - 1].end
            blank(shv, sr, sc, er, ec)
        i = j
    # Python NFKC-normalises identifiers: a fullwidth / mathematical-alphanumeric `killpg` IS `killpg`. Rewrite
    # every non-ASCII NAME token to its NFKC form (last column first, so earlier columns stay valid); a name inside a
    # span blanked from the shell-operand view stays blank there.
    names = [t for t in toks if t.type == tokenize.NAME and not t.string.isascii()]
    for t in sorted(names, key=lambda t: (t.start[0], -t.start[1])):
        nm = unicodedata.normalize('NFKC', t.string)
        (sr, sc), (er, ec) = t.start, t.end
        if sr == er:
            for view in (keep, ns, shv):
                if view is shv and not ''.join(view[sr - 1][sc:ec]).strip():
                    continue
                view[sr - 1][sc:ec] = list(nm)
    # Every literal `$` of a string (a STRING token, an f-string or t-string still present in the shell-operand view) is
    # spelled `$\x04` there, as in the records (shell_lit): last column first, so earlier columns stay valid.
    lit = [(t.start, t.end) for t in toks if t.type == tokenize.STRING]
    for a, b in (('FSTRING_START', 'FSTRING_END'), ('TSTRING_START', 'TSTRING_END')):
        ta, tb = getattr(tokenize, a, None), getattr(tokenize, b, None)
        k = 0
        while ta is not None and k < len(toks):
            if toks[k].type != ta:
                k += 1
                continue
            depth = 1
            m = k + 1
            while m < len(toks) and depth > 0:
                if toks[m].type == ta:
                    depth += 1
                elif toks[m].type == tb:
                    depth -= 1
                m += 1
            lit.append((toks[k].start, toks[m - 1].end))
            k = m
    for (sr, sc), (er, ec) in sorted(lit, reverse=True):
        for r in range(er, sr - 1, -1):
            row = shv[r - 1]
            lo = sc if r == sr else 0
            hi = min(ec if r == er else len(row), len(row))
            for c in range(hi - 1, lo - 1, -1):
                if row[c] == '$':
                    row[c:c + 1] = ['$', '\x04']
    recs = joined_records(toks, lines, fs, fe)
    joined = []
    for ln, txt, cat, end in recs:
        joined.append((ln, txt, end))
        if cat and re.fullmatch(r'(?:[A-Za-z_][A-Za-z0-9_]*\.)*killpg', txt.strip()):
            cl.add(ln)
    return keep, ns, cl, marks, joined, shv


HMARK = re.compile(r'#[ \t]*killpg-gate:allow[ \t]+(\S.*)')
HD = re.compile(r'<<(-?)[ \t]*(["\']?)([A-Za-z_][A-Za-z0-9_]*)\2')


PYHD = re.compile(r'(^|[^A-Za-z0-9_])python[0-9.]*([^A-Za-z0-9_]|$)')


def scan_sh(lines):
    n = len(lines)
    keep = [None] * n
    ns = [None] * n
    marks = {}
    hd_marks = {}
    in_sq = in_dq = ansi = False
    hds = []
    bodies = []
    for idx, line in enumerate(lines):
        if hds:
            hd = hds[0]
            body = line.lstrip('\t') if hd['strip'] else line
            keep[idx] = line
            ns[idx] = line
            if body.rstrip('\r') == hd['w']:
                hds.pop(0)
                if hd['py'] and hd['lines']:
                    bodies.append(hd)
                continue
            hd['lines'].append(idx)
            if not hd['py']:
                hm = HMARK.search(line)
                if hm:
                    hd_marks[idx + 1] = hm.group(1)
            continue
        k = list(line)
        s = list(line)
        j = 0
        L = len(line)
        newh = []
        while j < L:
            c = line[j]
            if in_sq:
                if ansi and c == '\\':
                    s[j] = ' '
                    if j + 1 < L:
                        s[j + 1] = ' '
                    j += 2
                    continue
                if c == "'":
                    in_sq = False
                    ansi = False
                else:
                    s[j] = ' '
                j += 1
                continue
            if in_dq:
                if c == '\\':
                    s[j] = ' '
                    if j + 1 < L:
                        s[j + 1] = ' '
                    j += 2
                    continue
                if c == '"':
                    in_dq = False
                else:
                    s[j] = ' '
                j += 1
                continue
            if c == '\\':
                j += 2
                continue
            if c == "'":
                in_sq = True
                ansi = j > 0 and line[j - 1] == '$'
                j += 1
                continue
            if c == '"':
                in_dq = True
                j += 1
                continue
            if c == '#' and (j == 0 or line[j - 1] in ' \t;&|(`'):
                m = MARK.search(line[j:])
                if m:
                    marks[idx + 1] = m.group(1)
                for q in range(j, L):
                    k[q] = ' '
                    s[q] = ' '
                break
            if c == '<' and line.startswith('<<', j):
                if line.startswith('<<<', j):
                    j += 3
                    continue
                m = HD.match(line, j)
                if m:
                    newh.append({'w': m.group(3), 'strip': m.group(1) == '-', 'lines': [],
                                 'py': bool(PYHD.search(line[:j]))})
                    j = m.end()
                    continue
                j += 2
                continue
            j += 1
        keep[idx] = ''.join(k)
        ns[idx] = ''.join(s)
        hds.extend(newh)
    if in_sq or in_dq or hds:
        return list(lines), list(lines), {}, {}, list(lines), [], list(lines)
    win = list(keep)
    shv = list(keep)
    joined = []
    # A Python heredoc inside a shell script is PYTHON: its comments are real comments, its strings are not
    # code-bearing for the guard window, and an audited marker in a real Python comment is honoured exactly
    # as in a .py file. A body that does not tokenize stays raw (comments kept, strings kept: stricter).
    for hd in bodies:
        idxs = hd['lines']
        btxt = [lines[i].lstrip('\t') if hd['strip'] else lines[i] for i in idxs]
        try:
            pk, pn, pcl, pm, pj, ps = scan_py('\n'.join(btxt), btxt)
        except ValueError:
            continue
        for off, i in enumerate(idxs):
            if off < len(pk):
                keep[i] = ''.join(pk[off])
                ns[i] = ''.join(pn[off])
                win[i] = ns[i]
                shv[i] = ''.join(ps[off])
        for ln, mt in pm.items():
            marks[idxs[0] + ln] = mt
        for ln, tx, end in pj:
            joined.append((idxs[0] + ln, tx, idxs[0] + end))
    return keep, ns, marks, hd_marks, win, joined, shv


CHR = re.compile(r"'(?:\\.[^']{0,6}|[^\\'])'")


def scan_c(lines):
    n = len(lines)
    keep = [None] * n
    ns = [None] * n
    marks = {}
    in_blk = in_raw = False
    for idx, line in enumerate(lines):
        k = list(line)
        s = list(line)
        j = 0
        L = len(line)
        while j < L:
            c = line[j]
            if in_blk:
                end = line.find('*/', j)
                stop = L if end < 0 else end + 2
                m = MARK.search(line[j:stop])
                if m:
                    marks[idx + 1] = m.group(1)
                for q in range(j, stop):
                    k[q] = ' '
                    s[q] = ' '
                j = stop
                if end >= 0:
                    in_blk = False
                continue
            if in_raw:
                if c == '`':
                    in_raw = False
                else:
                    s[j] = ' '
                j += 1
                continue
            nx = line[j + 1] if j + 1 < L else ''
            if c == '/' and nx == '/':
                m = MARK.search(line[j:])
                if m:
                    marks[idx + 1] = m.group(1)
                for q in range(j, L):
                    k[q] = ' '
                    s[q] = ' '
                break
            if c == '/' and nx == '*':
                in_blk = True
                end = line.find('*/', j + 2)
                stop = L if end < 0 else end + 2
                m = MARK.search(line[j:stop])
                if m:
                    marks[idx + 1] = m.group(1)
                for q in range(j, stop):
                    k[q] = ' '
                    s[q] = ' '
                j = stop
                if end >= 0:
                    in_blk = False
                continue
            if c == '"':
                q = j + 1
                while q < L and line[q] != '"':
                    q += 2 if line[q] == '\\' else 1
                for r in range(j + 1, min(q, L)):
                    s[r] = ' '
                j = q + 1
                continue
            if c == '`':
                in_raw = True
                j += 1
                continue
            if c == "'":
                m = CHR.match(line, j)
                if m:
                    for r in range(j + 1, m.end() - 1):
                        s[r] = ' '
                    j = m.end()
                    continue
            j += 1
        keep[idx] = ''.join(k)
        ns[idx] = ''.join(s)
    if in_blk or in_raw:
        return list(lines), list(lines), {}, True
    return keep, ns, marks, False


def decode_py(raw):
    try:
        enc, _first = tokenize.detect_encoding(io.BytesIO(raw).readline)
        return raw.decode(enc)
    except (SyntaxError, LookupError, UnicodeDecodeError, ValueError):
        sys.exit(3)


def main():
    lang, path, allowok, keepf, nsf, cf, mf, winf, joinf, shvf = sys.argv[1:11]
    allowok = allowok == '1'
    with open(path, 'rb') as fh:
        raw = fh.read()
    if lang == 'py':
        text = decode_py(raw)
    else:
        text = raw.decode('utf-8', errors='replace')
    if '\x00' in text:
        sys.exit(3)
    lines = text.split('\n')
    cl = set()
    hd_marks = {}
    joined = []
    if lang == 'py':
        try:
            keep, ns, cl, marks, joined, shv = scan_py(text, lines)
        except ValueError:
            sys.exit(3)
        keep = [''.join(r) for r in keep]
        ns = [''.join(r) for r in ns]
        shv = [''.join(r) for r in shv]
        win = list(ns)
    else:
        if lang == 'sh':
            keep, ns, marks, hd_marks, win, joined, shv = scan_sh(lines)
        else:
            keep, ns, marks, _raw = scan_c(lines)
            win = list(keep)
            shv = keep
        for i, ln in enumerate(keep):
            for m in STRKILL.finditer(ln):
                before = ln[:m.start()].rstrip()
                after = ln[m.end():].lstrip()
                if before.endswith(('==', '!=', '=~')) or after.startswith(('==', '!=')):
                    continue
                cl.add(i + 1)
    out = []
    for ln in sorted(marks):
        if allowok:
            if ln - 1 < len(keep):
                keep[ln - 1] = ''
                ns[ln - 1] = ''
                win[ln - 1] = ''
                shv[ln - 1] = ''
            cl.discard(ln)
            kind = 'ALLOWED'
        else:
            kind = 'IGNORED'
        out.append('%s\t%s:%d\t%s' % (kind, path, ln, marks[ln].strip()))
    for ln in sorted(hd_marks):
        if ln not in marks:
            out.append('IGNORED_HD\t%s:%d\t%s' % (path, ln, hd_marks[ln].strip()))
    with open(keepf, 'w', encoding='utf-8', errors='replace') as fh:
        fh.write('\n'.join(keep))
    with open(nsf, 'w', encoding='utf-8', errors='replace') as fh:
        fh.write('\n'.join(ns))
    with open(winf, 'w', encoding='utf-8', errors='replace') as fh:
        fh.write('\n'.join(win))
    with open(shvf, 'w', encoding='utf-8', errors='replace') as fh:
        fh.write('\n'.join(shv))
    with open(cf, 'w') as fh:
        fh.write('\n'.join(str(x) for x in sorted(cl)))
    # Every record ends with a newline: a reader using `while read` drops an unterminated last record.
    with open(mf, 'w', encoding='utf-8', errors='replace') as fh:
        fh.write(''.join(x + '\n' for x in out))
    with open(joinf, 'w', encoding='utf-8', errors='replace') as fh:
        # ALLOWED markers drop a joined record only when EVERY line the record spans carries its own marker (a
        # one-line argv list or tuple, or a multi-line one marked on each line); a record that runs on to an
        # unmarked line is still reported (a marker covers only the line it sits on).
        if allowok:
            joined = [r for r in joined if not all(x in marks for x in range(r[0], r[2] + 1))]
        fh.write(''.join('%d\t%s\n' % (ln, re.sub(r'[\t\r\n]+', ' ', tx)) for ln, tx, _end in joined))


main()
PYEOF

TMPD="$(mktemp -d "${TMPDIR:-/tmp}/killpg_gate.XXXXXX")"
trap 'rm -rf "${TMPD:?}"' EXIT
HELPER="${TMPD}/strip.py"
printf '%s\n' "$PYHELPER" > "$HELPER"
SHAWKF="${TMPD}/sh.awk"; printf '%s\n' "$SHAWK" > "$SHAWKF"
PKAWKF="${TMPD}/pk.awk"; printf '%s\n' "$PKAWK" > "$PKAWKF"
JOINAWKF="${TMPD}/join.awk"; printf '%s\n' "$JOINAWK" > "$JOINAWKF"
KEEPF="${TMPD}/keep.txt"; NSF="${TMPD}/ns.txt"; CF="${TMPD}/c.txt"; MF="${TMPD}/marks.txt"
WINF="${TMPD}/win.txt"; JOINF="${TMPD}/join.txt"; SHF="${TMPD}/sh_rows.txt"; SHIN="${TMPD}/sh_in.txt"
SHVF="${TMPD}/shv.txt"

unguarded=0
guarded=0
allowed_n=0
# Consumer DATA (§11.4.35): extra path globs (relative to the scan root) that may carry the audited marker.
# Read into an ARRAY: a glob such as '*' must stay a pattern and never expand against the cwd.
cm_gate_env_set _allow_paths KILLPG_GUARD_ALLOW_PATHS "" value
read -r -a allow_globs <<<"${_allow_paths:-}"
case ",${CM_GATE_OVERRIDES_HONOURED:-}," in *,KILLPG_GUARD_ALLOW_PATHS,*) echo "⚠ ${GATE}: NOTE — test-mode override KILLPG_GUARD_ALLOW_PATHS honoured (HELIX_TEST_MODE=1; never a production verdict)" ;; esac

# allow_path_ok <relative-path>  — the audited allow marker is honoured ONLY on a test path:
#   a `tests`/`test`/`testing` directory component, a `test_*` basename, a `*_test.*`/`*_tests.*` basename,
#   or a glob in KILLPG_GUARD_ALLOW_PATHS.
allow_path_ok() {
    _ap_rel="$1"; _ap_base="${_ap_rel##*/}"
    case "/${_ap_rel}" in */tests/*|*/test/*|*/testing/*) return 0 ;; esac
    case "$_ap_base" in test_*|*_test.*|*_tests.*) return 0 ;; esac
    for _ap_g in "${allow_globs[@]}"; do
        [ -n "$_ap_g" ] || continue
        # shellcheck disable=SC2254 # allow-list entries are shell globs on purpose, so the pattern must stay unquoted
        case "$_ap_rel" in $_ap_g) return 0 ;; esac
    done
    return 1
}

# apply_exempt <line-text> — print the text with ONLY the exempt pieces removed (a def header with nothing
# after its colon; a canonical safe_killpg(<identifier>, ...) call; a `X.killpg = value` LHS). Reads the
# per-file flags def_here / disq / ok_qual / ok_bare / ok_alias set below.
apply_exempt() {
    local rest="$1" nm
    if [ "$def_here" -eq 1 ] && [ "$disq" -eq 0 ]; then
        rest="$(sed -E 's/^def[[:space:]]+safe_killpg[[:space:]]*\([^)]*\)[[:space:]]*(->[^:]*)?:[[:space:]]*//' <<<"$rest")"
    fi
    if [ "$ok_qual" -eq 1 ]; then
        rest="$(sed -E "s/(^|[^[:alnum:]_.])fc_common\\.safe_killpg${WRAP_ARG}/\\1/g" <<<"$rest")"
    fi
    if [ "$ok_bare" -eq 1 ]; then
        rest="$(sed -E "s/(^|[^[:alnum:]_.])safe_killpg${WRAP_ARG}/\\1/g" <<<"$rest")"
    fi
    if [ "$ok_alias" -eq 1 ]; then
        rest="$(sed -E "s/(^|[^[:alnum:]_.])_safe_killpg${WRAP_ARG}/\\1/g" <<<"$rest")"
        rest="$(sed -E 's/^[[:space:]]*_safe_killpg[[:space:]]*=[[:space:]]*fc_common\.safe_killpg[[:space:]]*;?[[:space:]]*$//' <<<"$rest")"
    fi
    # A def header of a function merely NAMED *killpg (a test double) is a definition, not a signal; the
    # names killpg / safe_killpg / _safe_killpg themselves are never stripped here. A bare `X.killpg =
    # <value>` assignment REPLACES the attribute (monkeypatch) and signals nothing; its right-hand side is
    # still scanned.
    if [[ "$rest" =~ ^[[:space:]]*def[[:space:]]+([A-Za-z0-9_]+)[[:space:]]*\( ]]; then
        nm="${BASH_REMATCH[1]}"
        case "$nm" in
            killpg|safe_killpg|_safe_killpg) : ;;
            *killpg) case "${rest#*(}" in
                *killpg*) : ;;   # killpg mentioned in the parameters / one-line body: stays a finding
                *) rest="$(sed -E 's/^([[:space:]]*)def[[:space:]]+[A-Za-z0-9_]+[[:space:]]*\([^)]*\)[[:space:]]*(->[^:]*)?:/\1/' <<<"$rest")" ;;
               esac ;;
            *) : ;;
        esac
    fi
    sed -E 's/(^|;)([[:space:]]*)[A-Za-z_][A-Za-z0-9_.]*\.killpg[[:space:]]*=([^=])/\1\2_lhs_ =\3/g' <<<"$rest"
}

WRAP_ARG='[[:space:]]*\([[:space:]]*[A-Za-z_][A-Za-z0-9_.]*[[:space:]]*,[^()]*\)'

for f in "${files[@]}"; do
    if [ "$root_is_file" -eq 1 ]; then rel="${f##*/}"; else rel="${f#"$root"/}"; fi

    case "${f##*.}" in
        py) langx=py ;;
        sh|bash) langx="sh" ;;
        *) langx=c ;;
    esac
    # Cheap prefilter: every finding type contains `kill` or `Kill`. A Python file is also analysed when it
    # has any non-ASCII byte or a coding cookie: Python NFKC-normalises identifiers and decodes the source
    # with the declared codec, so a fullwidth `ｋｉｌｌｐｇ` or a `# coding: utf-7` file spells `killpg`
    # without those ASCII letters on disk. Review r4: also when a string can spell `kill` only at run time: a
    # literal that ENDS in k / ki / kil (glued to the next one: `"ki" "ll"`, `"ki" + "ll"`), or an escape that can
    # spell a letter (`\x6b`, `\153`, `\u006b`, `\N{...}`).
    pre_pat='[kK]ill'
    [ "$langx" = py ] && pre_pat='[kK]ill|[^[:print:][:space:]]|coding[:=]|[kK](il?)?["'"'"']|\\(x[46]|[0-7]{3}|[uUN])'
    LC_ALL=C grep -qE "$pre_pat" "$f" 2>/dev/null
    pre_rc=$?
    if [ "$pre_rc" -eq 1 ]; then continue; fi
    if [ "$pre_rc" -ne 0 ]; then
        unguarded=$(( unguarded + 1 ))
        echo "❌ ${GATE}: FAIL — cannot read ${f}; refusing to treat an unreadable file as clean (§11.4.201(4))"
        continue
    fi

    allowok=0
    allow_path_ok "$rel" && allowok=1
    : > "$MF"

    python3 -I "$HELPER" "$langx" "$f" "$allowok" "$KEEPF" "$NSF" "$CF" "$MF" "$WINF" "$JOINF" "$SHVF" 2>/dev/null
    helper_rc=$?
    if [ "$helper_rc" -ne 0 ]; then
        unguarded=$(( unguarded + 1 ))
        echo "❌ ${GATE}: FAIL — cannot analyse ${f} (extractor exit ${helper_rc}); refusing to treat an unreadable file as clean (§11.4.201(4))"
        continue
    fi
    # Report every audited-marker decision (a suppression is never silent). `|| [ -n "$kind" ]` keeps an
    # unterminated last record (the helper terminates every record, but a reader must not depend on it).
    while IFS=$'\t' read -r kind where reason || [ -n "$kind" ]; do
        [ -n "$kind" ] || continue
        case "$kind" in
            ALLOWED)
                allowed_n=$(( allowed_n + 1 ))
                echo "ℹ️  ${GATE}: ALLOWED ${where} ${reason}" ;;
            IGNORED_HD)
                echo "⚠️  ${GATE}: marker IGNORED at ${where} (inside a shell heredoc body: data, not a comment) — the line is still scanned: ${reason}" ;;
            *)
                echo "⚠️  ${GATE}: marker IGNORED at ${where} (not a test path: ${rel}) — the line is still scanned: ${reason}" ;;
        esac
    done < "$MF"

    code_keep="$(<"$KEEPF")"
    code_ns="$(<"$NSF")"
    c_lines="$(<"$CF")"
    window_src="$(<"$WINF")"
    # Adjacent string items of one argv list are joined (["kill","-9","-1"] -> ["kill -9 -1"]).
    code_keep="$(sed -E "s/${QCH}[[:space:]]*,[[:space:]]*${QCH}/ /g" <<<"$code_keep")"

    # Shell-kill operand rows (LINE<TAB>LIT|VAR<TAB>IDENT) over the shell-operand view (strings kept, an f-string
    # with a field blanked; continued lines joined) plus the joined argv / concatenation / lone f-string records.
    { awk -f "$JOINAWKF" "$SHVF"; cat "$JOINF"; } > "$SHIN"
    awk -f "$SHAWKF" "$SHIN" > "$SHF"
    awk -f "$PKAWKF" "$SHIN" >> "$SHF"
    sh_nums="$(cut -f1 "$SHF" | sort -un || true)"
    # Record lines that spell a call: ONE grep over the records (every lone f-string with a field is a record, so a
    # grep per record would fork once per f-string). Same match set as a grep of the record text alone: every
    # alternative is unanchored or starts with (^|[^[:alnum:]_]), and the TAB after the line number satisfies that.
    j_nums="$(grep -E "${CALL_ERE}|${LITERAL_TARGET_ERE}" "$JOINF" | cut -f1 || true)"

    # Hit lines: type A on the strings-kept view, type B on the non-string view, type C from the helper.
    a_nums="$(grep -nE "$CALL_ERE" <<<"$code_keep" 2>/dev/null | cut -d: -f1 || true)"
    b_nums="$(grep -nE "$BARE_KILLPG" <<<"$code_ns" 2>/dev/null | cut -d: -f1 || true)"
    hit_nums="$(printf '%s\n%s\n%s\n%s\n%s\n' "$a_nums" "$b_nums" "$c_lines" "$sh_nums" "$j_nums" | grep -E '^[0-9]+$' | sort -un || true)"
    [ -n "$hit_nums" ] || continue

    # ── The sanctioned safe_killpg wrapper exemption, bound to REAL bindings ─────────────────────────────
    # Granted only by a genuine `import fc_common` / `from fc_common import safe_killpg` line (no `as`
    # rename, no star import) or by the file DEFINING safe_killpg at module level, and withdrawn by ANY
    # rebinding of fc_common / safe_killpg / _safe_killpg in the file. Decided on the NON-STRING view, so
    # text inside a string can neither grant nor withdraw it.
    disq=0
    grep -qE '^[[:space:]]*from[[:space:]]+[A-Za-z0-9_.]+[[:space:]]+import[[:space:]]+\*' <<<"$code_ns" && disq=1
    if grep -vE '^[[:space:]]*_safe_killpg[[:space:]]*=[[:space:]]*fc_common\.safe_killpg[[:space:]]*;?[[:space:]]*$' <<<"$code_ns" \
         | grep -qE '(^|[^A-Za-z0-9_.])(fc_common|safe_killpg|_safe_killpg)[[:space:]]*(=[^=]|:=|:[^=]*=[^=])'; then
        disq=1
    fi
    grep -qE '(^|[^A-Za-z0-9_])sys[[:space:]]*\.[[:space:]]*modules' <<<"$code_ns" && disq=1
    [ "$(grep -cE '(^|[^A-Za-z0-9_.])_safe_killpg[[:space:]]*(=[^=]|:=)' <<<"$code_ns")" -gt 1 ] && disq=1
    grep -qE '(^|[[:space:]])as[[:space:]]+(fc_common|safe_killpg|_safe_killpg)([^A-Za-z0-9_]|$)' <<<"$code_ns" && disq=1
    grep -qE '^[[:space:]]*(global|nonlocal|del|for|with)[[:space:]]+([^#]*[^A-Za-z0-9_.])?(fc_common|safe_killpg)([^A-Za-z0-9_]|$)' <<<"$code_ns" && disq=1
    grep -qE '^[[:space:]]+def[[:space:]]+(safe_killpg|_safe_killpg)|^[[:space:]]*class[[:space:]]+(fc_common|safe_killpg)' <<<"$code_ns" && disq=1
    if grep -E 'from[[:space:]]+[A-Za-z0-9_.]+[[:space:]]+import[^#]*safe_killpg' <<<"$code_ns" \
         | grep -vE 'from[[:space:]]+fc_common[[:space:]]+import[[:space:]]+safe_killpg[[:space:]]*$' | grep -q .; then
        disq=1
    fi
    has_imp_mod=0; has_from_imp=0; def_here=0; alias_ok=0
    grep -qE '^[[:space:]]*import[[:space:]]+fc_common[[:space:]]*;?[[:space:]]*$' <<<"$code_ns" && has_imp_mod=1
    grep -qE '^[[:space:]]*from[[:space:]]+fc_common[[:space:]]+import[[:space:]]+safe_killpg[[:space:]]*$' <<<"$code_ns" && has_from_imp=1
    grep -qE '^def[[:space:]]+safe_killpg[[:space:]]*\(' <<<"$code_ns" && def_here=1
    grep -qE '^[[:space:]]*_safe_killpg[[:space:]]*=[[:space:]]*fc_common\.safe_killpg[[:space:]]*;?[[:space:]]*$' <<<"$code_ns" && alias_ok=1
    ok_qual=0; ok_bare=0; ok_alias=0
    if [ "$disq" -eq 0 ]; then
        [ "$has_imp_mod" -eq 1 ] && ok_qual=1
        { [ "$has_from_imp" -eq 1 ] || [ "$def_here" -eq 1 ]; } && ok_bare=1
        [ "$alias_ok" -eq 1 ] && [ "$ok_qual" -eq 1 ] && ok_alias=1
    fi

    # The guard window (WINF) is read from the non-string view for Python and for python heredoc bodies (a
    # string can never fake a guard), and from the strings-kept view for shell/C-like (a shell guard
    # `[ "$pg" -gt 1 ]` lives inside quotes).

    while IFS= read -r lineno; do
        [ -n "$lineno" ] || continue
        textK="$(sed -n "${lineno}p" <<<"$code_keep")"
        textN="$(sed -n "${lineno}p" <<<"$code_ns")"
        restK="$(apply_exempt "$textK")"
        restN="$(apply_exempt "$textN")"

        a_hit=0; b_hit=0; c_hit=0
        grep -qE "$CALL_ERE" <<<"$restK" && a_hit=1
        # B: a non-call reference to the identifier `killpg` outside any string.
        alias_ref="$(sed -E 's/(^|[^A-Za-z0-9_])killpg[[:space:]]*\(/\1@CALL@(/g' <<<"$restN")"
        grep -qE "$BARE_KILLPG" <<<"$alias_ref" && b_hit=1
        # C: an exact `killpg` string literal.
        grep -qxF "$lineno" <<<"$c_lines" && c_hit=1

        text="$textK"
        start=$(( lineno - window ))
        [ "$start" -lt 1 ] && start=1
        window_text="$(sed -n "${start},${lineno}p" <<<"$window_src")"

        # Candidate call texts: this line's own text, and every joined multi-line record that spells a call.
        cands=()
        [ "$a_hit" -eq 1 ] && cands+=("$textK")
        jlit=0
        while IFS=$'\t' read -r jl jt || [ -n "$jl" ]; do
            [ "$jl" = "$lineno" ] || continue
            grep -qE "$CALL_ERE" <<<"$jt" && cands+=("$jt")
            grep -qE "$LITERAL_TARGET_ERE" <<<"$jt" && jlit=1
        done < "$JOINF"
        # Shell-kill operand rows of this line: LIT is unguardable; a VAR must be guarded on its own name.
        sh_n=0; sh_lit=0; sh_bad=0; sh_ident=""
        while IFS=$'\t' read -r rl rk rid || [ -n "$rl" ]; do
            [ "$rl" = "$lineno" ] || continue
            sh_n=$(( sh_n + 1 ))
            if [ "$rk" = LIT ]; then
                sh_lit=1
            elif ! target_guarded "$window_text" "$rid"; then
                sh_bad=1; sh_ident="$rid"
            fi
        done < "$SHF"
        [ $(( b_hit + c_hit + ${#cands[@]} + sh_n + jlit )) -gt 0 ] || continue

        if [ "$b_hit" -eq 1 ]; then
            unguarded=$(( unguarded + 1 ))
            echo "❌ ${GATE}: FAIL — non-call reference to killpg (alias/indirect use) at ${f}:${lineno}: ${text# }"
            echo "   (an alias, getattr, import-as, dict value or default argument holding killpg cannot be proven guarded — §11.4.263(B); call it directly behind a '>1' guard or use fc_common.safe_killpg)"
        elif [ "$c_hit" -eq 1 ]; then
            unguarded=$(( unguarded + 1 ))
            echo "❌ ${GATE}: FAIL — string literal naming killpg (indirect lookup) at ${f}:${lineno}: ${text# }"
            echo "   (getattr(os, \"killpg\") and friends resolve the call at run time and cannot be proven guarded — §11.4.263(B); a test fixture text needs the audited marker on a test path)"
        elif [ "$sh_lit" -eq 1 ] || [ "$jlit" -eq 1 ] || grep -qE "$LITERAL_TARGET_ERE" <<<"$textK"; then
            unguarded=$(( unguarded + 1 ))
            echo "❌ ${GATE}: FAIL — UNGUARDABLE numeric-literal process-group target at ${f}:${lineno}: ${text# }"
            echo "   (a hardcoded numeric pid/pgid can never be guarded — §11.4.263(A): NEVER signal pgid <= 1; text inside a string or docstring counts too — use the audited marker on a test path for fixture text)"
        else
            bad=0; target=""
            for ctext in "${cands[@]+"${cands[@]}"}"; do
                target="$(extract_target "$ctext")"
                target_guarded "$window_text" "$target" || { bad=1; break; }
            done
            if [ "$sh_bad" -eq 1 ]; then bad=1; target="$sh_ident"; fi
            if [ "$bad" -eq 0 ]; then
                guarded=$(( guarded + 1 ))
                [ "$quiet" -eq 1 ] || echo "✅ ${GATE}: PASS — guarded process-group signal call at ${f}:${lineno}: ${text# }"
            else
                unguarded=$(( unguarded + 1 ))
                echo "❌ ${GATE}: FAIL — UNGUARDED process-group signal call at ${f}:${lineno}: ${text# }"
                echo "   (no direction-correct '>1' comparator on the call's own target '${target:-<non-identifier expression>}' in the preceding ${window} lines — §11.4.263(B))"
            fi
        fi
    done <<< "$hit_nums"
done

echo "======================================================================"
if [ "$allowed_n" -gt 0 ]; then
    echo "ℹ️  ${GATE}: ${allowed_n} call site(s) suppressed by the audited allow marker (listed above as ALLOWED)"
fi
if [ "$unguarded" -gt 0 ]; then
    echo "❌ ${GATE}: FAIL — ${unguarded} unguarded process-group signal call site(s), ${guarded} guarded (§${ANCHOR})"
    exit 1
fi

if [ "$guarded" -gt 0 ]; then
    echo "✅ ${GATE}: PASS — ${guarded} process-group signal call site(s), all guarded (§${ANCHOR})"
else
    echo "✅ ${GATE}: PASS — no process-group signal call sites found under scan root (§${ANCHOR})"
fi
exit 0
