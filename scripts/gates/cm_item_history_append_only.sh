#!/usr/bin/env bash
# cm_item_history_append_only.sh — CM-ITEM-HISTORY-APPEND-ONLY gate (§11.4.34 / §11.4.93 / §11.4.214).
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# `item_history` in the workable-items database is the append-only audit trail
# of every item: who opened, reopened, closed or changed it, when, and on what
# evidence (§11.4.34 reopen attribution, §11.4.55 reopen counting, §11.4.214
# recurrence links all read it). An agent that edits a history row IN PLACE
# rewrites that trail silently: nothing in `workable-items validate`, the
# tracker gates or the Markdown views notices, because the edited row is still
# well-formed. That happened on vehicle/gates-main (commit a2dcc7f5 changed row
# 1310's on_date from `2026-12-08T05:25:16Z` to `2026-12-08`; review round 2
# finding F3, restored by 6b34c866 with correction row 1361 appended), and the
# review's mutant HR1 (re-applying that edit) passed every gate of the tree.
# This gate makes an in-place edit a FAIL.
#
# Rule (one comparison = an older DB P and a newer DB T):
#   R1 every row id present in P is present in T (a deleted row is a violation);
#   R2 every such row has the same value in every column P has (an in-place edit
#      is a violation); columns T adds (a schema migration such as the
#      occurred_at columns) are not compared;
#   R3 every row id in T but not in P is greater than max(P id) (a row inserted
#      below the high-water mark is a violation);
#   R4 a column of P missing from T, or the table missing from T, is a violation.
#   The ONE sanctioned in-place edit is the `workable-items correct-history-
#   evidence` command (scripts/workable-items/cmd/workable-items/
#   correct_evidence.go): it changes evidence_path of a closure row (Fixed,
#   Implemented, Completed, Obsolete) and appends, in the same transaction, an
#   `Updated` row by `AI` whose reason starts with the table's correction_audit_prefix
#   (today `evidence-corrected history_id=<id> event=<event> old=`; the gate reads the prefix, it holds no copy) followed by <Go %q of the old value's snippet>, and whose
#   evidence_path is the new value. A difference in evidence_path ONLY, on a
#   closure row, with such audit rows appended in T, is accepted; any other
#   difference is not. Several corrections of one row inside the judged range
#   form a chain: each audit row names the value before its step (old=...) and
#   carries the value after it, and the chain must run from P's value to T's
#   value (review r4 R3 (d)). Each audit row must belong to the corrected row's
#   item, be an `Updated` row by `AI`, carry exactly the expected reason, and is
#   used at most once.
#
#   Engine preconditions (review of 91356a6a, F1). A step is accepted only if
#   the command could have written it:
#     - the new evidence path is non-empty after TrimSpace, the audit row holds
#       the trimmed form, and no argument value holds a NUL byte;
#     - the corrected row's id is above 0;
#     - the value the row now cites resolves as requireEvidencePath demands: a
#       non-empty regular file or non-empty directory, symlinks followed, a
#       relative path joined to the database's directory (its parent when that
#       directory is named `docs`);
#     - the item is in `items` (a Fixed row wins over an Issues row) and is
#       TERMINAL at the audit row's position: closable_at() derives that from the
#       item's earlier appended rows, each classified by the ENGINE's own table
#       (scripts/workable-items/cmd/workable-items/history_effects.json, the file
#       the engine embeds and tests against every writer): a closure event,
#       Reopened, `status: A -> B` (move, update, subtask-status), operator-blocked
#       (block: non-terminal) and the no-status rows; else the older database's
#       status. An Updated row the table cannot classify is Undecidable (BLIND,
#       exit 2). A status that changed with NO row (sync md-to-db) is Undecidable
#       only when the rows predict a PASS; when the rows already show the item
#       non-closable the gate FAILs: a correction is accepted only on proof of
#       closability, so the burden is on the correction (a refusal is reported
#       as an in-place edit of the row, never as a pass);
#     - the reason tail is absent, or ` reason=` plus a non-empty trimmed text;
#     - the audit row is what recordHistory writes: a YYYY-MM-DD on_date, no
#       occurred_at, occurred_at_source UNKNOWN or NULL.
#   Partial ref reads (F2). Without --base the gate is BLIND when anything under
#   refs/ or logs/ cannot be read, when the ref listing fails or warns, when a
#   listed trunk ref names no commit, when merge-base fails for a reason other
#   than "no common history", or when a trunk reflog line is not an entry.
#
# Comparisons made:
#   (a) BASE -> HEAD, where BASE is, in order: --base REV if given; else the
#       OLDEST merge-base of HEAD and the trunk tips, when it differs from HEAD
#       (a vehicle branch is judged on its whole net change since it left the
#       trunk). The trunk tips are --trunk (default `main`) as named AND every
#       remote-tracking ref of that name (refs/remotes/*/<trunk>), so a clone
#       without a local trunk branch, or with several upstreams, still finds
#       the trunk (review r4 R3 (a)); no trunk tip at all is BLIND, never a
#       first-parent guess. On the trunk itself (HEAD at or behind every tip):
#       the previous tip of the local trunk branch (reflog <trunk>@{1}) when it
#       is a strict ancestor of HEAD — after a fast-forward landing of several
#       commits that is the tip before the landing (review r4 R3 (b)/(c)); else
#       HEAD's first parent; else none (a root commit).
#   (b) HEAD -> the working tree (uncommitted edits), unless --no-worktree.
#   A comparison whose two blobs are byte-identical is reported and skipped.
#
# Why net comparison and no allowlist (review r3 N4 asked to choose and
# justify): the legal correction on this branch is a RESTORE — row 1310 is back
# to its base value and row 1361 is appended — so comparing only the rows that
# exist at the base sees no change in 1310 and needs no exception. An allowlist
# keyed by history id would be a standing licence for that id to differ, which
# is exactly the bypass this gate exists to remove; every entry would need its
# own review forever. The cost, stated: an intermediate commit that edited a row
# and a later commit that restored it are not flagged (git keeps both, and the
# project records the episode in appended rows such as 1360/1361).
#
# Checks:
#   C0 control needle — the SAME comparator runs first on synthetic databases:
#      an in-place edit, a deletion, a below-high-water insert and a forged
#      evidence correction must each be reported, a clean append and a genuine
#      evidence correction must not; otherwise the gate is BLIND (exit 2).
#   C1 the project is a git work tree and the database exists at HEAD, in the
#      working tree or at the base (no database in any of the three ⇒ SKIP 3,
#      never PASS). The base is resolved BEFORE this decision, so a vehicle that
#      removes the database from HEAD and the working tree is a FAIL, not a
#      SKIP. When HEAD and the trunk share no history and the database is absent
#      at HEAD and in the working tree, the gate SKIPs only if the trunk tip has
#      no database either; otherwise it is BLIND.
#   C2 every comparison above holds R1..R4.
#
# ── Honest boundary (§11.4.6) ───────────────────────────────────────────────
#   1. Net comparison: an edit later undone inside the judged range is not seen
#      (see above). On the trunk the judged range is the last landing as the
#      local reflog or the remote-tracking refs record it: unpushed commits on
#      the trunk are judged together against the remote-tracking tip, a local
#      fast-forward landing against the trunk tip before it. Commits made one
#      by one on the trunk with no remote-tracking ref behind them are judged
#      one commit at a time, so an edit committed alone and followed by other
#      commits is seen only by a run AT that commit. No landing seam runs this
#      gate today: it is in the §11.4.32 sweep (scripts/verify-all-constitution-
#      rules.sh), which runs on a constitution pull (scripts/post_update_hook.sh
#      STEP 5e) and by hand, and no git hook is installed (§11.4.234). Wiring it
#      into a landing seam is owed work (review r4 F4). `--base <rev>` judges
#      any longer range.
#   2. Only the tables' item_history rows are judged. Other tables (items,
#      doc_segments, ...) are mutable by design and out of scope.
#   3. Values are compared with SQLite's own typing: an integer 5 and a text '5'
#      differ, NULL and '' differ (both count as edits).
#   4. The sanctioned-correction check rebuilds the Go `%q` quoting of the old
#      value in Python. Python's str.isprintable() and Go's unicode.IsPrint()
#      agree on the Unicode categories they exclude; where the two Unicode
#      versions differ for a rarely used character the audit row will not match,
#      and the correction is reported as a violation (conservative: never a
#      false PASS).
#   5. Values added to NEW columns for old rows (a backfill during a schema
#      migration) are not judged.
#   6. A stale local `main` or a lagging remote-tracking ref moves the oldest
#      merge-base back; that widens the judged range (more is compared), it
#      never narrows it. A trunk ref that shares no history with HEAD is left
#      out of the base and named in a NOTE (when none shares history: BLIND).
#   7. A chain step whose intermediate value had surrounding blanks cannot be
#      matched: the audit row stores the trimmed value and the next step's
#      old=... quotes the untrimmed one, which the gate cannot see. Such a chain
#      is reported as a violation (conservative: never a false PASS).
#
#   8. Evidence: only the final value of a correction chain is checked for
#      existence; the engine's WORKABLE_ITEMS_EVIDENCE_ROOT override is
#      ignored; evidence removed after a genuine correction makes it a
#      violation while it is inside the judged range. A database with no items
#      table on either side cannot be judged for item closure.
#
# ── Usage ───────────────────────────────────────────────────────────────────
#   cm_item_history_append_only.sh [--root DIR] [--db RELPATH] [--base REV]
#                                  [--trunk REF] [--no-worktree] [--quiet]
#                                  [--effects PATH]
#     --db RELPATH    the workable-items database (default docs/workable_items.db)
#     --base REV      judge the net change BASE -> HEAD (overrides --trunk)
#     --trunk REF     trunk ref for the merge-base (default main)
#     --no-worktree   do not compare HEAD with the working tree
#     --quiet         suppress PASS and NOTE lines
#     --effects PATH  the engine's table of what each item_history row says about the item's status and of the audit-row
#                     grammar (default: scripts/workable-items/cmd/workable-items/history_effects.json, the file the
#                     engine embeds). Used by the mutation test to judge mutated copies of the table; a path other than
#                     the default is announced in a NOTE line so a verdict never rests on it silently. The table is
#                     NEVER read from the environment (review gm_s3 F1).
#     -h|--help       print this header
#
# ── Inputs ─────────────────────────────────────────────────────────────────
#   The git repository at --root, the database blobs it holds and the effects table (--effects, or the tracked default).
#   No environment variable affects the verdict (TMPDIR only picks the scratch directory; git's repository-locating
#   variables are cleared first; a stray CM_HISTORY_EFFECTS is ignored, which the mutation test proves).
#
# ── Outputs ────────────────────────────────────────────────────────────────
#   `✅ PASS` / `❌ FAIL` / `NOTE` lines, then a one-line verdict.
#
# ── Side-effects / Dependencies ────────────────────────────────────────────
#   Read-only over the project: database blobs and a copy of the working-tree
#   database (with its -wal file, if any) are written to a `mktemp -d` that is
#   removed on exit; the project's own database is never opened. bash, git,
#   python3 (sqlite3 module), mktemp, cmp, od, head, tr, dirname. Parses clean under `bash -n`.
#
# ── Cross-references ───────────────────────────────────────────────────────
#   §11.4.34 (reopen attribution lives in this table), §11.4.55 (reopen
#   counts), §11.4.93 (the database is the single source of truth), §11.4.214
#   (recurrence links), §11.4.113 (no history rewrite — the same principle for
#   the audit table), §11.4.201(6)/(7)(b) and §11.4.273 (control needle),
#   §1.1 (paired mutation test: cm_item_history_append_only_mutation_test.sh),
#   §11.4.18 (guide: docs/scripts/cm_item_history_append_only.md).
#
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND · 3 SKIP · 64 usage.
#
# Classification: universal (§11.4.17).
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)

set -uo pipefail

GATE="CM-ITEM-HISTORY-APPEND-ONLY"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
# The engine's table of what each item_history row says about the item's status and of the audit-row grammar (single
# source of truth, review gm_s2 R3). EFFECTS_DEFAULT is the tracked file; only --effects changes it, never the environment.
EFFECTS_DEFAULT="$HERE/../workable-items/cmd/workable-items/history_effects.json"
EFFECTS="$EFFECTS_DEFAULT"
DB_REL="docs/workable_items.db"
BASE_REV=""
TRUNK="main"
WORKTREE=1
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --root) [ $# -ge 2 ] || { echo "${GATE}: --root needs a value" >&2; exit 64; }; ROOT="$2"; shift 2 ;;
        --db) [ $# -ge 2 ] || { echo "${GATE}: --db needs a value" >&2; exit 64; }; DB_REL="$2"; shift 2 ;;
        --base) [ $# -ge 2 ] || { echo "${GATE}: --base needs a value" >&2; exit 64; }; BASE_REV="$2"; shift 2 ;;
        --trunk) [ $# -ge 2 ] || { echo "${GATE}: --trunk needs a value" >&2; exit 64; }; TRUNK="$2"; shift 2 ;;
        --effects) [ $# -ge 2 ] || { echo "${GATE}: --effects needs a value" >&2; exit 64; }; EFFECTS="$2"; shift 2 ;;
        --no-worktree) WORKTREE=0; shift ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) sed -n '2,/^# Classification/p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "${GATE}: unknown arg '$1'" >&2; exit 64 ;;
    esac
done
case "$DB_REL" in
    ''|/*|..|../*|*/..|*/../*) echo "${GATE}: --db must be a path relative to --root without '..' (got '${DB_REL}')" >&2; exit 64 ;;
esac
[ -n "$TRUNK" ] || { echo "${GATE}: --trunk must not be empty" >&2; exit 64; }

FAILN=0
say()  { [ "$QUIET" -eq 1 ] || echo "$@"; }
pass() { say "✅ PASS  $1"; }
note() { say "NOTE     $1"; }
fail() { echo "❌ FAIL  $1"; FAILN=$((FAILN + 1)); }
blind() { echo "${GATE}: BLIND -- $1" >&2; exit 2; }
skip()  { echo "${GATE}: SKIP -- $1"; exit 3; }

[ -d "$ROOT" ] || blind "root not found: $ROOT"
ROOT="$(cd "$ROOT" && pwd)"
for dep in git python3 mktemp cmp od head tr dirname; do
    command -v "$dep" >/dev/null 2>&1 || blind "'$dep' is required"
done
python3 -I -c 'import sqlite3' 2>/dev/null || blind "python3 has no sqlite3 module"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/cm_item_history.XXXXXX")" || blind "cannot create a scratch dir"
trap 'rm -rf -- "${WORK:?}"' EXIT

# ── The comparator (one program for the control needle and the real data) ──
cat > "$WORK/cmp.py" <<'PY'
import json, os, re, sqlite3, stat, sys

CLOSURE = frozenset()   # filled by effects() from the shared table
TERMINAL = frozenset()

ESC1 = {"a": 7, "b": 8, "f": 12, "n": 10, "r": 13, "t": 9, "v": 11, "\\": 92, '"': 34}

def go_unquote_at(text):
    """Parse the Go strconv.Quote string at the start of text. Returns (bytes, number of characters consumed) or None.
    The Go tool prints `old=%q`; which characters it escapes depends on the Unicode tables of the Go release, which
    differ from Python's, so the gate decodes the quoted text to bytes and compares BYTES (review r5 F4); it no longer
    re-quotes and compares text."""
    if not text.startswith('"'):
        return None
    out, i = bytearray(), 1
    while i < len(text):
        ch = text[i]
        if ch == '"':
            return bytes(out), i + 1
        if ch != "\\":
            out += ch.encode("utf-8", "surrogateescape")
            i += 1
            continue
        i += 1
        if i >= len(text):
            return None
        e = text[i]
        if e in ESC1:
            out.append(ESC1[e]); i += 1
        elif e in "xuU":
            n = {"x": 2, "u": 4, "U": 8}[e]
            h = text[i + 1:i + 1 + n]
            if len(h) != n or not re.fullmatch(r"[0-9a-fA-F]+", h):
                return None
            v = int(h, 16)
            if e == "x":
                out.append(v)
            else:
                try:
                    out += chr(v).encode("utf-8")
                except (ValueError, UnicodeEncodeError):
                    return None
            i += 1 + n
        else:
            return None
    return None

def snippet(old):
    """The old value exactly as correct_evidence.go prints it: firstLine() then an 80-byte cut."""
    b = old.encode("utf-8", "surrogateescape")
    cut = [k for k in (b.find(b"\r"), b.find(b"\n")) if k >= 0]
    if cut:
        b = b[:min(cut)] + " …".encode("utf-8")
    if len(b) > 120:
        b = b[:120] + " …".encode("utf-8")
    if len(b) > 80:
        b = b[:80] + "…".encode("utf-8")
    return b

GO_SPACE = frozenset(chr(c) for c in [9, 10, 11, 12, 13, 32, 0x85, 0xA0, 0x1680] + list(range(0x2000, 0x200B))
                     + [0x2028, 0x2029, 0x202F, 0x205F, 0x3000])  # Go unicode.IsSpace, read from go1.26.8 (a probe program)

def go_trim(s):
    """strings.TrimSpace: Python's str.strip also trims \\x1c-\\x1f and Go does not (review r5 R5-02)."""
    i, j = 0, len(s)
    while i < j and s[i] in GO_SPACE:
        i += 1
    while j > i and s[j - 1] in GO_SPACE:
        j -= 1
    return s[i:j]

def _ws_prefixes(t):
    out = [""]
    for ch in t:
        if ch not in GO_SPACE:
            break
        out.append(out[-1] + ch)
    return out

def old_possible(b, a):
    """True when some U = ws1 + a + ws2 (ws1, ws2 Go whitespace) has snippet(U) == b, a being TrimSpace(U).
    snippet() is the exact transformation of correct_evidence.go, so no prefix is accepted that the engine cannot
    write. The whitespace is not recoverable from the audit row, so it is searched: every whitespace prefix of b is
    a candidate ws1, extended by a line break or by padding longer than the 120-byte cut; ws2 likewise from what
    follows a in b."""
    if go_trim(a) != a:
        return False
    bs = b.decode("utf-8", "surrogateescape")
    fillers = ("", "\n", "\r", " " * 130)
    # A byte cut can end b inside a multibyte whitespace rune of the padding: add that rune as filler.
    core = b[:-3] if b.endswith("…".encode("utf-8")) else b
    for k in (1, 2):
        tail = core[-k:]
        if len(tail) == k and tail[0] >= 0xC0:
            fillers += tuple(c * 130 for c in sorted(GO_SPACE)
                             if len(c.encode("utf-8")) > k and c.encode("utf-8").startswith(tail))
    for p in _ws_prefixes(bs):
        for f1 in fillers:
            w1 = p + f1
            rest = bs[len(w1) + len(a):] if bs.startswith(w1 + a) else ""
            for q in _ws_prefixes(rest):
                for f2 in fillers:
                    if snippet(w1 + a + q + f2) == b:
                        return True
    return False

def load(path):
    con = sqlite3.connect(path)
    try:
        t = con.execute("select 1 from sqlite_master where type='table' and name='item_history'").fetchone()
        if not t:
            return None
        cols = [r[1] for r in con.execute("pragma table_info(item_history)")]
        if "id" not in cols:
            raise ValueError("item_history has no id column")
        rows = {}
        for r in con.execute("select * from item_history"):
            rid = r[cols.index("id")]
            if not isinstance(rid, int) or rid in rows:
                raise ValueError("item_history id %r is not a unique integer" % (rid,))
            rows[rid] = r
        return cols, rows
    finally:
        con.close()

def short(v):
    s = repr(v)
    return s if len(s) <= 90 else s[:87] + "..."

def evidence_resolves(evroot, a):
    """checkEvidencePathAt (evidence.go), which correct_evidence.go runs on the new --evidence-path before it writes:
    the trimmed value, joined to the evidence root when relative, must name a non-empty regular file or a non-empty
    directory (symlinks followed)."""
    path = a if os.path.isabs(a) else os.path.join(evroot, a)
    try:
        st = os.stat(path)
        if stat.S_ISDIR(st.st_mode):
            return bool(os.listdir(path))
        return stat.S_ISREG(st.st_mode) and st.st_size > 0
    except (OSError, ValueError):
        return False

def load_items(path):
    """{atm_id: status of the row correct_evidence.go would load}: the Fixed row when there is one, else the Issues row
    (loadItem: section representation first). None when the database has no items table."""
    con = sqlite3.connect(path)
    try:
        if not con.execute("select 1 from sqlite_master where type='table' and name='items'").fetchone():
            return None
        cols = [r[1] for r in con.execute("pragma table_info(items)")]
        rep_col = "coalesce(representation,'section')" if "representation" in cols else "'section'"
        best = {}
        for atm, status, loc, rp in con.execute("select atm_id, status, current_location, %s from items" % rep_col):
            if loc not in ("Fixed", "Issues"):
                continue
            rank = (0 if loc == "Fixed" else 1, 0 if rp == "section" else 1)
            if atm not in best or rank < best[atm][0]:
                best[atm] = (rank, status)
        return {k: v[1] for k, v in best.items()}
    finally:
        con.close()

class Undecidable(ValueError):
    """The status of an item at an audit row cannot be derived from the rows. Reported as BLIND (exit 2), never guessed."""

# What an item_history row says about the item's status is NOT decided here. It is read from the engine's own table,
# scripts/workable-items/cmd/workable-items/history_effects.json (path: --effects, default the tracked file), the file
# the engine embeds (correct-history-evidence formats its audit row with the table's correction_audit_prefix) and
# tests against every real writer (history_effects_test.go, history_effects_writers_test.go). This gate holds no parallel copy of the rules
# (review gm_s2 R3: a hand-written table here had pinned the wrong rule for `update` and `block`). A table that cannot
# be read or is malformed is Undecidable (BLIND), never a default.
PREFIX_TOKEN = "{correction_audit_prefix}"  # in an updated_rows pattern: replaced by the regex form of correction_audit_prefix

def correction_prefix_regex(prefix):
    """The regex that matches what the engine writes for correction_audit_prefix (one %d, then one %s). Mirrors Go's
    validCorrectionPrefix exactly: '%d' found, '%s' found after it, no other '%' anywhere (so '%%ds%s' is refused, as in
    Go; review gm_s4 N4), and the text is then verified by formatting it, so a refusal names the real cause."""
    if not isinstance(prefix, str):
        raise ValueError("correction_audit_prefix must be a string")
    i, j = prefix.find("%d"), prefix.find("%s")
    if i < 0 or j < i + 2 or "%" in prefix[:i] + prefix[i + 2:j] + prefix[j + 2:] or prefix.count("%d") != 1 or prefix.count("%s") != 1:
        raise ValueError("correction_audit_prefix must hold exactly one %d then one %s and no other verb or percent sign")
    prefix % (1, "x")  # cannot fail after the checks above; a failure here would be named, not reported as a broken instrument
    return re.escape(prefix[:i]) + "[0-9]+" + re.escape(prefix[i + 2:j]) + "[^ ]+" + re.escape(prefix[j + 2:])

_EFFECTS = None
EFFECTS_PATH = ""   # set by main() from the command line (--effects); never from the environment
CORRECTION_PREFIX = ""
def effects():
    global _EFFECTS, CLOSURE, TERMINAL, CORRECTION_PREFIX
    if _EFFECTS is not None:
        return _EFFECTS
    path = EFFECTS_PATH
    try:
        with open(path, encoding="utf-8") as fh:
            data = json.load(fh)
        closure = frozenset(data["closure_events"])
        reopen = frozenset(data["reopen_events"])
        terminal = frozenset(data["terminal_statuses"])
        prefix = data["correction_audit_prefix"]
        prefix_rx = correction_prefix_regex(prefix)  # the SAME rule as validCorrectionPrefix in history_effects.go (one %d then one %s)
        rows = [(re.compile(r["pattern"].replace(PREFIX_TOKEN, prefix_rx), re.S), r["effect"]) for r in data["updated_rows"]]
        empty = data["empty_updated_reason"]
        if not closure or not terminal or empty != "none" or not all(e in ("none", "set-nonterminal", "status-b") for _, e in rows):
            raise ValueError("the table is empty or carries an unknown effect")
    except (OSError, ValueError, KeyError, TypeError, re.error) as exc:
        raise Undecidable("the history effects table %r cannot be read (%s: %s)" % (path, type(exc).__name__, exc))
    CLOSURE, TERMINAL, CORRECTION_PREFIX = closure, terminal, prefix
    _EFFECTS = (closure, reopen, terminal, rows)
    return _EFFECTS

def closable_at(base_terminal, earlier):
    """The status at an audit row's position. base_terminal: the item's status in the older snapshot (True = terminal).
    earlier: (event_type, reason) of the item's rows below the audit row, in id order. Each row is classified by the
    engine's table (effects()): a closure event makes the item terminal, a Reopened row non-terminal, an Updated row of
    effect `status-b` sets it to its new status, `set-nonterminal` (block) makes it non-terminal, `none` leaves it, an
    empty reason leaves it (the engine writes a row for every status change), and any other Updated row is UNDECIDABLE:
    Undecidable is raised, never a guess. Returns True when the engine would accept the correction at that point."""
    closure, reopen, terminal_set, rows = effects()
    terminal = bool(base_terminal)
    unknown = None  # the first row (in id order) after the last status-deciding row that may have changed the status
    for ev, reason in earlier:
        if ev in closure:
            terminal, unknown = True, None
        elif ev in reopen:
            terminal, unknown = False, None
        elif ev == "Updated":
            if reason is None or (isinstance(reason, str) and reason == ""):
                continue
            if type(reason) is not str:
                unknown = unknown or "an Updated row has a non-text reason"
                continue
            for pat, eff in rows:
                m = pat.fullmatch(reason)
                if m is None:
                    continue
                if eff == "status-b":
                    terminal, unknown = go_trim(m.group(2)) in terminal_set, None
                elif eff == "set-nonterminal":
                    terminal, unknown = False, None
                break
            else:
                unknown = unknown or ("an Updated row with the reason %r matches no row grammar of the engine's table "
                                      "(an older `move` wrote its free --why text)" % reason[:60])
    if unknown:
        raise Undecidable(unknown + "; its terminality cannot be derived")
    return terminal

def compare(p_path, t_path, evroot):
    """Return (violations, notes) for P -> T. evroot is the directory a relative evidence path resolves against."""
    v, notes = [], []
    P, T = load(p_path), load(t_path)
    if P is None:
        notes.append("item_history does not exist in the older database; nothing to compare")
        return v, notes
    if T is None:
        v.append("the item_history table exists in the older database and is missing in the newer one")
        return v, notes
    pc, prow = P
    tc, trow = T
    effects()  # the engine's row-effect table: unreadable is Undecidable (BLIND), before any decision uses it
    ti = {c: k for k, c in enumerate(tc)}
    for c in pc:
        if c not in ti:
            v.append("column %r of item_history was dropped" % c)
    common = [c for c in pc if c in ti]
    maxp = max(prow) if prow else 0
    new_ids = sorted(set(trow) - set(prow))
    for nid in new_ids:
        if nid <= maxp:
            v.append("row id %d appears that the older database does not have, below its high-water mark %d (an insert into the past)" % (nid, maxp))
    added = [trow[n] for n in new_ids if n > maxp]
    used = set()

    def g(row, col):
        return row[ti[col]] if col in ti else None

    p_items, t_items = load_items(p_path), load_items(t_path)

    def item_was_closable(a):
        """correct_evidence.go loads the item and refuses a missing or non-terminal one. The decision is ONE function,
        closable_at(), over the item's ordered rows: the status at the audit row's position is derived from the item's
        EARLIER appended rows (by id); the older database's status is used only when no earlier row decides it, and the
        newer database's status only when the older one does not know the item. No items table in either database: this
        is not a workable-items database and the precondition cannot be judged (round 6, N1/N2/RX1-RX3)."""
        if p_items is None and t_items is None:
            return True
        atm = g(a, "atm_id")
        base = None
        for m in (p_items, t_items):
            if m is not None and atm in m:
                base = m[atm]
                break
        if base is None:
            return False
        # `added` is built from the sorted new ids, so it is already in id order
        mine = [b for b in added if g(b, "atm_id") == atm]
        earlier = [b for b in mine if g(b, "id") < g(a, "id")]
        base_t = isinstance(base, str) and go_trim(base) in TERMINAL
        res = closable_at(base_t, [(g(b, "event_type"), g(b, "reason")) for b in earlier])
        # A status change that wrote NO row (sync md-to-db replaces the items row; a direct edit) is invisible to the
        # rows: when the older database knows the item, the status the rows predict at the END must equal the newer
        # database's, otherwise the status at the audit row cannot be derived (review gm_s1 G1, the sync member).
        # Only a PASS needs this proof: a refusal stands on the absence of proof of closability (the burden is on the
        # correction), so `res` False is returned as it is.
        if res and p_items is not None and atm in p_items and t_items is not None and atm in t_items:
            try:
                end = closable_at(isinstance(p_items[atm], str) and go_trim(p_items[atm]) in TERMINAL,
                                  [(g(b, "event_type"), g(b, "reason")) for b in mine])
            except Undecidable:
                end = None  # a later row that may have changed the status explains any difference; nothing to compare
            t_stat = t_items[atm]
            if end is not None and end != (isinstance(t_stat, str) and go_trim(t_stat) in TERMINAL):
                raise Undecidable("the status of %s in the newer database (%r) differs from what its appended rows predict: "
                                  "it changed with no history row (sync md-to-db or a direct edit)" % (atm, t_stat))
        return res

    def is_audit(a, trow_r, prefix, old_ok):
        """True when appended row a is the audit row correct_evidence.go writes for this step: the corrected row's
        own item, an `Updated` row by `AI`, and a reason that is the expected prefix, then the quoted old value
        (accepted when old_ok says so), then optionally ` reason=<text>`. Each condition is its own line so that each
        can be mutated alone (review r4 R2)."""
        reason = g(a, "reason") or ""
        if not isinstance(reason, str):
            return False  # a non-text reason is never written by correct_evidence.go
        aev = g(a, "evidence_path")
        if not isinstance(aev, str) or go_trim(aev) != aev:
            return False  # correct_evidence.go writes TrimSpace(--evidence-path) to the audit row (R5-01)
        if aev == "":
            return False  # refused: --evidence-path is required (TrimSpace != "")
        if "\x00" in aev:
            return False  # an argv value cannot hold a NUL byte
        if not re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", str(g(a, "on_date"))):
            return False  # recordHistory writes date('now')
        if g(a, "occurred_at") is not None:
            return False  # recordHistory gives no occurrence time
        if g(a, "occurred_at_source") not in (None, "UNKNOWN"):
            return False  # "UNKNOWN", or NULL on a row written before the column existed
        if not reason.startswith(prefix):
            return False
        q = go_unquote_at(reason[len(prefix):])
        if q is None:
            return False
        tail = reason[len(prefix) + q[1]:]
        return (g(a, "atm_id") == g(trow_r, "atm_id")
                and g(a, "event_type") == "Updated"
                and g(a, "by") == "AI"
                and old_ok(q[0])
                and reason_tail_ok(tail))

    def reason_tail_ok(tail):
        """auditReason gets ` reason=<r>` only when r = TrimSpace(--reason) is not empty; argv holds no NUL."""
        if tail == "":
            return True
        if not tail.startswith(" reason="):
            return False
        r = tail[len(" reason="):]
        return r != "" and go_trim(r) == r and "\x00" not in r

    def old_matches(b, exact, first, cur_now):
        """The old= bytes of a step. The first step quotes the value the row held in P, known exactly: the bytes must
        equal the snippet of it. A later step quotes the value the previous step stored UNTRIMMED (correct_evidence.go
        runs UPDATE with the raw --evidence-path and writes TrimSpace(it) to the audit row), so the audit row keeps A =
        the trimmed value and the whitespace around it is not recoverable. The exact rule (review r5 R5-01): the bytes
        are snippet(U) for SOME U = ws1 + A + ws2 with ws1 and ws2 made of Go whitespace; see old_possible."""
        if first:
            return b == exact
        return old_possible(b, cur_now or "")

    def sanctioned(rid, prow_r, trow_r):
        """A chain of one or more correct-history-evidence steps that takes evidence_path from its value in P to its
        value in T. Each step is an appended audit row whose reason names the value the row held BEFORE that step
        (old=...) and whose evidence_path is the value AFTER it; steps are taken in id order, each audit row at most
        once. The chain is accepted only when it has at least one step and ends at T's value (a double correction
        in one judged range is two steps; review r3 asked for it, round 4 added it)."""
        if "event_type" not in ti or "evidence_path" not in ti or "atm_id" not in ti:
            return False
        ev = g(trow_r, "event_type")
        if ev not in CLOSURE:
            return False
        cur = prow_r[pc.index("evidence_path")]
        target = g(trow_r, "evidence_path")
        if not all(v is None or isinstance(v, str) for v in (cur, target)):
            return False  # correct_evidence.go writes text; a BLOB or a number crashed the comparator before round 4
        steps = []
        for k, a in enumerate(added):
            if k in used:
                continue
            effects()
            prefix = CORRECTION_PREFIX % (rid, ev)  # the grammar comes from the shared table the engine formats it with
            exact, first, cur_now = snippet(cur or ""), not steps, cur
            if is_audit(a, trow_r, prefix, lambda b: old_matches(b, exact, first, cur_now)):
                steps.append(k)
                cur = g(a, "evidence_path")
                if not (cur is None or isinstance(cur, str)):
                    break
        if steps and (cur or "") == go_trim(target or ""):
            if not (g(trow_r, "id") > 0):
                return False  # refused: --history-id must be > 0
            if not item_was_closable(added[steps[-1]]):
                return False
            if not evidence_resolves(evroot, cur):
                return False  # requireEvidencePath: the value the row now cites must still resolve
            used.update(steps)
            return True
        return False

    for rid in sorted(prow):
        if rid not in trow:
            v.append("row id %d was deleted" % rid)
            continue
        pr, tr = prow[rid], trow[rid]
        diffs = [c for c in common if pr[pc.index(c)] != tr[ti[c]]]
        if not diffs:
            continue
        if diffs == ["evidence_path"] and sanctioned(rid, pr, tr):
            notes.append("row id %d: evidence_path changed by a correct-history-evidence correction (audit row appended)" % rid)
            continue
        v.append("row id %d was edited in place (or a correction the rows do not prove the engine accepts): %s" % (rid, "; ".join(
            "%s %s -> %s" % (c, short(pr[pc.index(c)]), short(tr[ti[c]])) for c in diffs)))
    notes.append("%d older row(s) checked, %d row(s) appended" % (len(prow), len(added)))
    return v, notes

def emit(label, v, notes):
    for n in notes:
        print("NOTE\t%s: %s" % (label, n))
    for x in v:
        print("VIOL\t%s: %s" % (label, x))
    return 1 if v else 0

SCHEMA = ("create table item_history (id integer primary key autoincrement, atm_id text not null, "
          "event_type text not null, by text, on_date text not null, reason text, evidence_path text, "
          "created_at text not null)")
BASE_ROWS = [
    (1, "X-1", "Opened", "AI", "2026-01-01", None, None, "2026-01-01 00:00:00"),
    (2, "X-1", "Fixed", "AI", "2026-01-02", None, "docs/qa/old.txt", "2026-01-02 00:00:00"),
    (4, "X-1", "Reopened", "AI", "2026-01-03T01:02:03Z", "test-failed", "docs/qa/r.txt", "2026-01-03 00:00:00"),
]  # id 3 is a gap on purpose: the below-high-water case fills it

def mkdb(path, rows, schema=SCHEMA):
    con = sqlite3.connect(path)
    # CON-PENDING-TRIAGE-B5: the needle database is throwaway scratch, so its durability is irrelevant; the default fsync per
    # commit cost about 6 s per gate run on a rotating scratch volume (measured 6.3 s -> 0.11 s with this line), which made
    # the paired mutation test run for hours. Rows and bytes written are unchanged.
    con.execute("pragma synchronous=off")
    con.execute(schema)
    con.executemany("insert into item_history values (%s)" % ",".join("?" * len(rows[0])), rows)
    con.commit()
    con.close()

def selftest(d):
    """Control needle (§11.4.273): the comparator must see each violation shape and accept the legal ones."""
    effects()  # loads CORRECTION_PREFIX; an unreadable table is Undecidable (BLIND) here, named, before any case runs
    # the synthetic audit row is built from the table's own prefix, exactly as the engine formats it (review gm_s4 F5-G):
    # a coherent change of correction_audit_prefix must not make the control needle itself BLIND
    corr = CORRECTION_PREFIX % (2, "Fixed") + '"docs/qa/old.txt"'
    app = (5, "X-1", "Updated", "AI", "2026-01-04", "note", None, "2026-01-04 00:00:00")
    cases = {
        "clean-append": (BASE_ROWS + [app], 0),
        "edit-in-place": ([BASE_ROWS[0], BASE_ROWS[1], BASE_ROWS[2][:4] + ("2026-01-03",) + BASE_ROWS[2][5:]], 1),
        "delete": (BASE_ROWS[:2], 1),
        "insert-below": (BASE_ROWS + [(3, "X-9", "Opened", "AI", "2026-01-09", None, None, "x")], 1),
        "evidence-correction": ([BASE_ROWS[0], BASE_ROWS[1][:6] + ("docs/qa/new.txt",) + BASE_ROWS[1][7:], BASE_ROWS[2],
                                 (5, "X-1", "Updated", "AI", "2026-01-04", corr, "docs/qa/new.txt", "x")], 0),
        "forged-correction": ([BASE_ROWS[0], BASE_ROWS[1][:6] + ("docs/qa/new.txt",) + BASE_ROWS[1][7:], BASE_ROWS[2],
                               (5, "X-1", "Updated", "AI", "2026-01-04", corr.replace("old.txt", "other.txt"), "docs/qa/new.txt", "x")], 1),
        "double-correction": ([BASE_ROWS[0], BASE_ROWS[1][:6] + ("docs/qa/newer.txt",) + BASE_ROWS[1][7:], BASE_ROWS[2],
                               (5, "X-1", "Updated", "AI", "2026-01-04", corr, "docs/qa/new.txt", "x"),
                               (6, "X-1", "Updated", "AI", "2026-01-05", corr.replace("old.txt", "new.txt"), "docs/qa/newer.txt", "x")], 0),
        "cross-item-audit": ([BASE_ROWS[0], BASE_ROWS[1][:6] + ("docs/qa/new.txt",) + BASE_ROWS[1][7:], BASE_ROWS[2],
                              (5, "X-2", "Updated", "AI", "2026-01-04", corr, "docs/qa/new.txt", "x")], 1),
    }
    os.makedirs(os.path.join(d, "docs", "qa"), exist_ok=True)
    for name in ("new.txt", "newer.txt"):
        with open(os.path.join(d, "docs", "qa", name), "w") as fh:
            fh.write("needle\n")
    gone = [BASE_ROWS[0], BASE_ROWS[1][:6] + ("docs/qa/gone.txt",) + BASE_ROWS[1][7:], BASE_ROWS[2],
            (5, "X-1", "Updated", "AI", "2026-01-04", corr, "docs/qa/gone.txt", "x")]
    cases["unresolvable-evidence"] = (gone, 1)
    p = os.path.join(d, "needle_base.db")
    mkdb(p, BASE_ROWS)
    bad = []
    for name, (rows, want) in cases.items():
        t = os.path.join(d, "needle_%s.db" % name)
        mkdb(t, rows)
        v, _ = compare(p, t, d)
        if (1 if v else 0) != want:
            bad.append("%s: expected %s, comparator reported %d violation(s)" % (name, "a violation" if want else "none", len(v)))
    for b in bad:
        print("NEEDLE\t" + b)
    return 1 if bad else 0

def main():
    global EFFECTS_PATH
    if len(sys.argv) == 4 and sys.argv[1] == "selftest":
        EFFECTS_PATH = sys.argv[3]
        try:
            return selftest(sys.argv[2])
        except ValueError as e:  # Undecidable: the table cannot be read; name the cause, never "the instrument is broken"
            print("ERR\tthe effects table cannot be used by the control needle: %s" % e)
            return 2
    if len(sys.argv) == 7 and sys.argv[1] == "compare":
        EFFECTS_PATH = sys.argv[6]
        try:
            v, notes = compare(sys.argv[2], sys.argv[3], sys.argv[5])
        except (sqlite3.Error, ValueError) as e:  # Undecidable is a ValueError: BLIND, never a verdict
            print("ERR\t%s: %s" % (sys.argv[4], e))
            return 2
        return emit(sys.argv[4], v, notes)
    print("ERR\tusage: cmp.py selftest DIR | compare P T LABEL EVIDENCE_ROOT EFFECTS | selftest DIR EFFECTS")
    return 2

if __name__ == "__main__":
    sys.exit(main())
PY

if [ "$EFFECTS" != "$EFFECTS_DEFAULT" ]; then
    note "the effects table is the caller-supplied file ${EFFECTS}, not the tracked ${EFFECTS_DEFAULT}"
fi
# ── C0: control needle ─────────────────────────────────────────────────────
mkdir -p "$WORK/needle" || blind "cannot create the needle dir"
needle_out="$(python3 -I "$WORK/cmp.py" selftest "$WORK/needle" "$EFFECTS" 2>&1)"
needle_rc=$?
if [ "$needle_rc" -ne 0 ]; then
    printf '%s\n' "$needle_out" >&2
    blind "C0 control needle: the comparator does not report the synthetic violations correctly — the instrument is broken, not the database"
fi
pass "C0 control needle: the comparator reports an in-place edit, a deletion, a below-high-water insert, a forged evidence correction and an audit row of another item, and accepts a clean append, a genuine correction and a double correction"

# ── C1: repository and database ────────────────────────────────────────────
git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || blind "${ROOT} is not a git work tree; the gate needs the committed history to compare against"
HEAD_SHA="$(git -C "$ROOT" rev-parse --verify --quiet 'HEAD^{commit}')" || HEAD_SHA=""
WT_DB="$ROOT/$DB_REL"
has_blob() { git -C "$ROOT" cat-file -e "$1:./$DB_REL" 2>/dev/null; }
HEAD_HAS=0
[ -n "$HEAD_SHA" ] && has_blob "$HEAD_SHA" && HEAD_HAS=1

# The base is resolved here, before the SKIP decision: a vehicle that removed
# the database from HEAD and the working tree must FAIL in C2 (a), not SKIP.
# A failure to find a base is held in BASE_ERR and reported (BLIND) only when
# the database exists somewhere, so a project without a database stays SKIP.
#
# Trunk tips (review r4 R3): the trunk ref as named (normally the local branch)
# AND every remote-tracking ref of the same name (refs/remotes/*/<trunk>), so a
# clone with no local branch of that name, or with several upstreams, is judged
# against the trunk it actually left. The base is the OLDEST merge-base of HEAD
# with those tips (their common ancestor): the widest judged range, never a
# narrower one. When no trunk tip resolves at all, the gate cannot tell where
# the branch left the trunk and is BLIND (it never falls back to HEAD's first
# parent there, which saw only the last commit). When HEAD is at or behind every
# trunk tip (on the trunk itself), the base is the previous tip of the local
# trunk branch from its reflog (<trunk>@{1}) when that is a strict ancestor of
# HEAD — after a fast-forward landing of several commits that is the tip before
# the landing — else HEAD's first parent.
BASE_SHA=""
BASE_HOW=""
BASE_ERR=""
TRUNK_SHAS=()
TRUNK_NAMES=()
NOSHARE=()
add_trunk() { # add_trunk <label> <sha> : remember one trunk tip (deduplicated by commit)
    local s
    for s in "${TRUNK_SHAS[@]}"; do [ "$s" = "$2" ] && return 0; done
    TRUNK_SHAS+=("$2"); TRUNK_NAMES+=("$1")
}
trunk_has_db() { # true when any trunk tip holds the database
    local s
    for s in "${TRUNK_SHAS[@]}"; do has_blob "$s" && return 0; done
    return 1
}
# A PARTIAL ref read must never read as "that ref does not exist": git exits 0 and merely warns about a broken loose
# ref, silently serves a stale packed value for a directory it cannot open, and skips unparsable reflog lines. Any of
# these can drop or move a trunk tip and so hide a deletion (review of 91356a6a, F2). Without --base the base comes from
# the refs, so every such sign is BLIND.
REF_ERR=""
REF_LIST=""
ref_census() { # sets REF_LIST, or REF_ERR to the first sign of an incomplete ref read
    local common errf rc
    common="$(git -C "$ROOT" rev-parse --git-common-dir 2>/dev/null)" || { REF_ERR="cannot locate the git directory"; return; }
    case "$common" in /*) ;; *) common="$ROOT/$common" ;; esac
    REF_ERR="$(python3 -I - "$common" "$TRUNK" 2>&1 <<'PYREF'
import os, re, sys
common, trunk = sys.argv[1], sys.argv[2]
def die(msg):
    print(msg); sys.exit(0)
def onerror(e):
    die("cannot read %s: %s" % (e.filename, e.strerror))
for top in ("refs", "logs"):
    base = os.path.join(common, top)
    try:
        os.stat(base)
    except FileNotFoundError:
        continue
    except OSError as e:
        onerror(e)
    for d, subdirs, files in os.walk(base, onerror=onerror):
        if top == "refs":
            for f in files:
                path = os.path.join(d, f)
                try:
                    with open(path, "rb") as fh:
                        fh.read(1)
                except OSError as e:
                    onerror(e)
log = os.path.join(common, "logs", "refs", "heads", trunk)
if os.path.isfile(log):
    try:
        with open(log, "rb") as fh:
            for n, line in enumerate(fh, 1):
                if not re.match(rb"(?:[0-9a-f]{40}|[0-9a-f]{64}) (?:[0-9a-f]{40}|[0-9a-f]{64}) ", line):
                    die("reflog %s line %d is not a reflog entry" % (log, n))
    except OSError as e:
        onerror(e)
PYREF
    )" || REF_ERR="the ref census did not run: ${REF_ERR}"
    [ -z "$REF_ERR" ] || return
    errf="$WORK/for-each-ref.err"
    REF_LIST="$(git -C "$ROOT" for-each-ref --format='%(refname)' refs/heads refs/remotes 2>"$errf")"
    rc=$?
    # R5-10: a listing that failed, or that warned, must not read as "no remote copies" (fail closed, BLIND).
    if [ "$rc" -ne 0 ] || [ -s "$errf" ]; then REF_ERR="could not list every ref (for-each-ref exit ${rc}: $(head -c 300 "$errf" | tr '\n' ' '))"; fi
}
if [ -z "$BASE_REV" ]; then
    ref_census
    [ -n "$HEAD_SHA" ] || [ -z "$REF_ERR" ] || blind "$REF_ERR"
fi

if [ -n "$HEAD_SHA" ]; then
    if [ -n "$BASE_REV" ]; then
        BASE_SHA="$(git -C "$ROOT" rev-parse --verify --quiet "${BASE_REV}^{commit}")" || blind "--base '${BASE_REV}' does not name a commit"
        BASE_HOW="--base ${BASE_REV}"
    else
        if t="$(git -C "$ROOT" rev-parse --verify --quiet "${TRUNK}^{commit}")"; then add_trunk "$TRUNK" "$t"; fi
        case "$TRUNK" in
            */*|*:*|*^*|*~*|*@*) ;;  # a path-like or revision expression names one commit; no remote copies to add
            *) while IFS= read -r r; do
                   [ -n "$r" ] || continue
                   # review r5 F9: a remote whose name holds a slash (refs/remotes/a/b/<trunk>) is matched too, which the
                   # glob of for-each-ref could not do; the ref must end in /<trunk> with a remote name before it.
                   case "$r" in refs/remotes/?*/"$TRUNK"|refs/heads/"$TRUNK") ;; *) continue ;; esac
                   # a trunk ref that is listed but names no readable commit is a missing tip, not an absent one
                   if t="$(git -C "$ROOT" rev-parse --verify --quiet "${r}^{commit}")"; then
                       case "$r" in refs/remotes/*) add_trunk "${r#refs/remotes/}" "$t" ;; esac
                   else REF_ERR="trunk ref ${r} does not resolve to a commit"; fi
               done <<<"$REF_LIST" ;;
        esac
        if [ -n "$REF_ERR" ]; then
            BASE_ERR="$REF_ERR"
        elif [ "${#TRUNK_SHAS[@]}" -eq 0 ]; then
            BASE_ERR="no trunk ref '${TRUNK}' resolves (no local branch, no remote-tracking */${TRUNK}): the gate cannot tell where HEAD left the trunk; name the base with --base or the trunk with --trunk"
        else
            MBS=(); USED=()
            for i in "${!TRUNK_SHAS[@]}"; do
                mb="$(git -C "$ROOT" merge-base "$HEAD_SHA" "${TRUNK_SHAS[$i]}" 2>/dev/null)"; mbrc=$?
                case "$mbrc" in
                    0) MBS+=("$mb"); USED+=("${TRUNK_NAMES[$i]}") ;;
                    1) NOSHARE+=("${TRUNK_NAMES[$i]}") ;;
                    *) REF_ERR="git merge-base of HEAD and ${TRUNK_NAMES[$i]} failed (exit ${mbrc}): history is unreadable or incomplete" ;;
                esac
            done
            if [ -n "$REF_ERR" ]; then
                BASE_ERR="$REF_ERR"
            elif [ "${#MBS[@]}" -eq 0 ]; then
                BASE_ERR="HEAD and the trunk ref(s) '${TRUNK_NAMES[*]}' share no history; name the base with --base"
            elif ! OLDEST="$(git -C "$ROOT" merge-base --octopus "${MBS[@]}" 2>/dev/null)" || [ -z "$OLDEST" ]; then
                BASE_ERR="the merge-bases of HEAD with the trunk ref(s) '${USED[*]}' have no common ancestor; name the base with --base"
            elif [ "$OLDEST" != "$HEAD_SHA" ]; then
                BASE_SHA="$OLDEST"; BASE_HOW="oldest merge-base of HEAD and the trunk (${USED[*]})"
            elif LT="$(git -C "$ROOT" rev-parse --verify --quiet "refs/heads/${TRUNK}^{commit}")" && [ "$LT" = "$HEAD_SHA" ] \
                 && R1="$(git -C "$ROOT" rev-parse --verify --quiet "refs/heads/${TRUNK}@{1}^{commit}")" && [ "$R1" != "$HEAD_SHA" ] \
                 && git -C "$ROOT" merge-base --is-ancestor "$R1" "$HEAD_SHA" 2>/dev/null; then
                BASE_SHA="$R1"; BASE_HOW="previous tip of ${TRUNK} (reflog ${TRUNK}@{1}: the trunk before its last landing)"
            fi
        fi
    fi
    if [ -z "$BASE_ERR" ]; then
        if [ -z "$BASE_SHA" ] && P1="$(git -C "$ROOT" rev-parse --verify --quiet "${HEAD_SHA}^1")"; then
            BASE_SHA="$P1"; BASE_HOW="first parent of HEAD"
        fi
    fi
fi
BASE_HAS=0
[ -n "$BASE_SHA" ] && has_blob "$BASE_SHA" && BASE_HAS=1

if [ "$HEAD_HAS" -eq 0 ] && [ ! -e "$WT_DB" ] && [ "$BASE_HAS" -eq 0 ]; then
    if [ -z "$BASE_ERR" ] || ! trunk_has_db; then
        skip "no ${DB_REL} at HEAD or in the working tree, nor at the base — this project keeps no workable-items database here"
    fi
fi
[ -n "$HEAD_SHA" ] || skip "the repository has no commit yet; there is no history to compare against"
[ -z "$BASE_ERR" ] || blind "$BASE_ERR"
if [ "$HEAD_HAS" -eq 1 ]; then C1_WHERE='tracked at HEAD'
elif [ -e "$WT_DB" ]; then C1_WHERE='present in the working tree only'
else C1_WHERE="tracked at the base ${BASE_SHA:0:12} only"
fi
pass "C1 git work tree at ${HEAD_SHA:0:12}; database ${DB_REL} ${C1_WHERE}"
[ "${#NOSHARE[@]}" -eq 0 ] || note "trunk ref(s) sharing no history with HEAD were not used for the base: ${NOSHARE[*]}"

# extract <rev> <out> : write the raw blob; BLIND when it is not an SQLite database.
extract() {
    git -C "$ROOT" cat-file blob "$1:./$DB_REL" > "$2" 2>/dev/null || blind "cannot read ${DB_REL} at $1"
    [ "$(head -c 16 "$2" | od -An -c | tr -d ' \n')" = 'SQLiteformat3\0' ] \
        || blind "${DB_REL} at $1 is not an SQLite database (an LFS pointer or a corrupt blob?)"
}

# evidenceRootFor (pathresolve.go): the directory of the database, or its parent when that directory is `docs`.
EVDIR="$(dirname -- "$ROOT/$DB_REL")"
if [ "${EVDIR##*/}" = docs ]; then EVROOT="${EVDIR%/*}"; else EVROOT="$EVDIR"; fi

COMPARED=0
# judge <older-db> <newer-db> <label>
judge() {
    local out rc
    out="$(python3 -I "$WORK/cmp.py" compare "$1" "$2" "$3" "$EVROOT" "$EFFECTS" 2>&1)"
    rc=$?
    COMPARED=$((COMPARED + 1))
    case "$rc" in
        0) while IFS= read -r line; do case "$line" in NOTE*) note "${line#NOTE	}" ;; esac; done <<< "$out"
           pass "C2 $3: no history row was edited, deleted or inserted below the high-water mark" ;;
        1) local nv=0
           while IFS= read -r line; do
               case "$line" in
                   NOTE*) note "${line#NOTE	}" ;;
                   VIOL*) fail "C2 ${line#VIOL	}"; nv=$((nv + 1)) ;;
               esac
           done <<< "$out"
           # Exit 1 with no violation line is an uncaught exception (Python exits 1 on one), never a verdict:
           # before review round 4 such a crash was read as "violations found", none were printed, and the gate
           # passed (fail-open). It is BLIND now.
           [ "$nv" -gt 0 ] || { printf '%s\n' "$out" >&2; blind "the comparator exited 1 for $3 without reporting a violation (an uncaught error); its result cannot be trusted"; } ;;
        *) printf '%s\n' "$out" >&2; blind "the comparator could not read the databases for $3" ;;
    esac
}

# ── C2 (a): BASE -> HEAD (the base was resolved in C1) ─────────────────────
if [ -z "$BASE_SHA" ]; then
    note "HEAD is a root commit; there is no base to compare HEAD against"
elif [ "$BASE_HAS" -eq 0 ]; then
    note "${DB_REL} is not tracked at the base ${BASE_SHA:0:12} (${BASE_HOW}); every row at HEAD is new"
elif [ "$HEAD_HAS" -eq 0 ]; then
    fail "C2 base ${BASE_SHA:0:12} -> HEAD: ${DB_REL} is tracked at the base (${BASE_HOW}) and missing at HEAD — the append-only history was removed"
    COMPARED=$((COMPARED + 1))
elif [ "$(git -C "$ROOT" rev-parse "${BASE_SHA}:./${DB_REL}")" = "$(git -C "$ROOT" rev-parse "${HEAD_SHA}:./${DB_REL}")" ]; then
    pass "C2 base ${BASE_SHA:0:12} (${BASE_HOW}) -> HEAD: the database blob is byte-identical"
    COMPARED=$((COMPARED + 1))
else
    extract "$BASE_SHA" "$WORK/base.db"
    extract "$HEAD_SHA" "$WORK/head.db"
    judge "$WORK/base.db" "$WORK/head.db" "base ${BASE_SHA:0:12} (${BASE_HOW}) -> HEAD"
fi

# ── C2 (b): HEAD -> working tree ───────────────────────────────────────────
if [ "$WORKTREE" -eq 1 ] && [ "$HEAD_HAS" -eq 1 ]; then
    if [ ! -e "$WT_DB" ]; then
        fail "C2 HEAD -> working tree: ${DB_REL} is tracked at HEAD and missing from the working tree"
        COMPARED=$((COMPARED + 1))
    else
        [ -f "$WORK/head.db" ] || extract "$HEAD_SHA" "$WORK/head.db"
        if [ ! -e "${WT_DB}-wal" ] && cmp -s "$WT_DB" "$WORK/head.db"; then
            pass "C2 HEAD -> working tree: the database is byte-identical to HEAD"
            COMPARED=$((COMPARED + 1))
        else
            mkdir -p "$WORK/wt" || blind "cannot create the working-tree copy dir"
            cp -- "$WT_DB" "$WORK/wt/db" || blind "cannot copy ${DB_REL}"
            [ -e "${WT_DB}-wal" ] && { cp -- "${WT_DB}-wal" "$WORK/wt/db-wal" || blind "cannot copy ${DB_REL}-wal"; }
            judge "$WORK/head.db" "$WORK/wt/db" "HEAD -> working tree"
        fi
    fi
fi

[ "$COMPARED" -gt 0 ] || skip "nothing to compare: no base holds ${DB_REL} and the working tree is not judged against HEAD"

echo "----------------------------------------------------------------------"
if [ "$FAILN" -ne 0 ]; then
    echo "❌ ${GATE}: FAIL -- ${FAILN} append-only violation(s) in item_history of ${DB_REL}"
    exit 1
fi
echo "✅ ${GATE}: PASS — item_history of ${DB_REL} is append-only across ${COMPARED} comparison(s)"
exit 0
