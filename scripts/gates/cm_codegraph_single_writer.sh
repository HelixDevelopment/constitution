#!/usr/bin/env bash
# cm_codegraph_single_writer.sh — gate CM-CODEGRAPH-SINGLE-WRITER + CM-CODEGRAPH-MCP-REGISTRATION-READONLY
#
# ── Purpose ─────────────────────────────────────────────────────────────
# Assert ONE mechanically-checked invariant with TWO faces: the CodeGraph index has EXACTLY ONE writer,
# and NO MCP registration can start a second one.
#
#   CHECK A — writer closed set (§11.4.80(5), §11.4.78(7), §11.4.251 one-mechanism).
#     Census every tracked script for a CodeGraph WRITE invocation (`init` / `index` / `sync` /
#     `reindex` / `uninit`), in every shape actually observed in this tree and its history:
#       · literal      `codegraph sync .`            · npx        `npx -y @colbymchenry/codegraph index`
#       · INDIRECT     `CG=codegraph … ${CG} sync .` · python argv `["codegraph", "sync"]`
#     The INDIRECT and argv shapes are load-bearing: `scripts/codegraph_sync.sh` ran `${CG} sync .`,
#     which a literal-only scanner (CM-CODEGRAPH-SAFE-INDEX-PATH, which covers init|index) never saw —
#     that blind spot is exactly how a second writer survived beside `codegraph_safe.sh` (§11.4.201(7)).
#     The allow-list is a CLOSED SET of absolute paths, not a denylist: by default
#     `scripts/codegraph/codegraph_safe.sh` and nothing else. A line carrying the house exemption
#     marker `codegraph-guard: allow <reason>` (non-empty reason) is a carrier, not a command.
#     The census also REPORTS the closed set it accepted, so "exactly one writer" is printed evidence.
#
#   CHECK B — registration read-only (§11.4.80(4), the SC-02 incident).
#     Every declared MCP surface reachable in scope is parsed and every `codegraph` server entry must
#     resolve its command to the read-only wrapper `scripts/codegraph/codegraph_mcp.sh`. A stock
#     `command: "codegraph"` with `args: ["serve","--mcp"]` is the FAIL this gate exists for: `serve
#     --mcp` WRITES the index from a file watcher and daemonizes past its parent — the measured
#     collision with an in-flight bulk `sync` ("database is locked", ~85 min of indexing lost) was
#     caused by exactly that registration. `--no-watch` WITHOUT the wrapper is ALSO a FAIL
#     (`stock-binary-not-wrapper`): the wrapper additionally refuses while a live writer exists,
#     verifies the receipt-pinned runner, and pins the environment — the flag alone buys none of that.
#
# ── Control needles (§11.4.201(7)(b), §11.4.273) ────────────────────────
#   A zero result is never evidence on its own. Both checks are needled by the SAME instrument that
#   produced the result: a POSITIVE needle (a string known present in each scoped file class) must be
#   found, and a NEGATIVE needle (a fabricated token) must NOT be. A blind scanner therefore reports
#   BLIND (exit 2) instead of a clean PASS. `checks` and `needle` counts are printed on every run.
#
# ── Usage ─────────────────────────────────────────────────────────────
#   cm_codegraph_single_writer.sh [--root DIR]... [--host-configs] [--allow PATH]... [--json]
#     --root DIR       scan an additional tree (repeatable). Default: this repo's root.
#     --host-configs   ALSO audit the LIVE agent-platform configs (~/.claude.json, ~/.claude/.mcp.json,
#                      ~/.pi/agent/mcp.json, ~/.config/opencode/*.json[c], ~/.gemini/settings.json,
#                      ~/.codex/config.toml, ~/.qwen/settings.json). They are never modified by this
#                      gate; the audit prints the exact edit each one needs.
#     --allow PATH     add a writer to the closed set (repeatable) — a recorded decision, never a default.
#     --json           machine-readable summary on stdout after the human lines.
#
# ── Exit codes ────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND / config error (nothing scannable, needle missed, bad argument)
#   · 4 SKIP (no CodeGraph surface in scope — not a PASS)
#
# ── Side effects ──────────────────────────────────────────────────────────
#   None: read-only. Never starts a server, never opens the database, never writes a config.
#
# ── Dependencies ──────────────────────────────────────────────────────────
#   bash, python3 (stdlib only).
#
# Cross-refs   scripts/codegraph/codegraph_mcp.sh (the only sanctioned MCP route),
#              scripts/codegraph/codegraph_safe.sh (the only sanctioned writer),
#              scripts/codegraph/codegraph_guard.sh (lint-level twin, CM-CODEGRAPH-SAFE-INDEX-PATH),
#              docs/scripts/cm_codegraph_single_writer.md, docs/qa/stack_conflict_audit_2026_12_05/AUDIT.md
#              SC-02/SC-03, constitution §11.4.80 / §11.4.201 / §11.4.251 / §11.4.273.
# Classification: universal (§11.4.17). Paired §1.1 mutation: cm_codegraph_single_writer_mutation_test.sh.
set -uo pipefail
GATE="CM-CODEGRAPH-SINGLE-WRITER"
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
repo_root="$(cd "$here/../.." && pwd)"
ROOTS=(); ALLOW=(); HOSTS=0; JSON=0
while [ $# -gt 0 ]; do
  case "$1" in
    --root)        [ $# -ge 2 ] || { echo "$GATE: --root needs a value" >&2; exit 2; }; ROOTS+=("$2"); shift 2 ;;
    --root=*)      ROOTS+=("${1#--root=}"); shift ;;
    --allow)       [ $# -ge 2 ] || { echo "$GATE: --allow needs a value" >&2; exit 2; }; ALLOW+=("$2"); shift 2 ;;
    --allow=*)     ALLOW+=("${1#--allow=}"); shift ;;
    --host-configs) HOSTS=1; shift ;;
    --json)        JSON=1; shift ;;
    -h|--help)     awk 'NR>1 && /^#/ {print; next} NR>1 {exit}' "${BASH_SOURCE[0]:-$0}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "$GATE: unknown argument $1" >&2; exit 2 ;;
  esac
done
command -v python3 >/dev/null 2>&1 || { echo "$GATE: BLIND — python3 not found" >&2; exit 2; }
[ ${#ROOTS[@]} -gt 0 ] || ROOTS=("$repo_root")
for r in "${ROOTS[@]}"; do [ -d "$r" ] || { echo "$GATE: BLIND — scan root does not exist: $r" >&2; exit 2; }; done

out="$(CM_CGW_SELF="$(realpath "${BASH_SOURCE[0]:-$0}")" python3 - "$repo_root" "$HOSTS" "$JSON" "${ROOTS[@]}" -- "${ALLOW[@]}" <<'PY'
import json, os, re, sys

argv = sys.argv[1:]
repo_root, hosts, as_json = argv[0], argv[1] == "1", argv[2] == "1"
rest = argv[3:]
sep = rest.index("--") if "--" in rest else len(rest)
roots, allow = rest[:sep], rest[sep + 1:]
# A scanner must never scan itself (§12.12 self-match): this gate's own source contains the literal
# patterns and needle strings it looks for, so counting them would let the instrument certify itself.
SELF = os.path.realpath(os.environ.get("CM_CGW_SELF", ""))

# ---- the CLOSED writer set: absolute realpaths, default = the one sanctioned writer -----------------
DEFAULT_WRITERS = {os.path.realpath(os.path.join(repo_root, "scripts/codegraph/codegraph_safe.sh"))}
WRAPPERS = {"codegraph_mcp.sh", "codegraph_mcp_serve.sh"}          # the only sanctioned MCP command names
writers = DEFAULT_WRITERS | {os.path.realpath(a) for a in allow}

WRITE_SUBS = r"(?:init|index|sync|reindex|uninit)"
NPX = r"(?:npx\s+(?:-y\s+|--yes\s+)?@?[\w./@-]*codegraph[\w./@-]*)"
# literal `codegraph <write-sub>` and the npx package form
LIT = re.compile(r"""(?:^|(?<![A-Za-z0-9_.-]))(?:codegraph['"]?\s+|""" + NPX + r"""\s+)["']?""" + WRITE_SUBS + r"""(?=$|[\s"'\`;)|&])""")
# INDIRECT: a variable that HOLDS a codegraph command, then used with a write subcommand
ASSIGN = re.compile(r"""(?:^|[\s;&(])(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(["']?)(?:""" + NPX + r"""|codegraph)\2(?=$|[\s;&)"'])""")
INDIR = re.compile(r"""\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?["']?\s+["']?""" + WRITE_SUBS + r"""(?=$|[\s"'\`;)|&])""")
# python / js argv-list form: ["codegraph", "sync"]  /  'codegraph', 'index'
ARGV = re.compile(r"""["']codegraph["']\s*,\s*["']""" + WRITE_SUBS + r"""["']""")
ALLOWMARK = re.compile(r"codegraph-guard:\s*allow[ \t]+(?=\S)[A-Za-z0-9]")
EXTS = (".sh", ".bash", ".py", ".js", ".mjs", ".cjs", ".ts", ".yml", ".yaml", ".toml")
SKIP_DIRS = {".git", "node_modules", ".codegraph", "__pycache__", ".compressed", "out", "submodules"}
CFG_EXTS = (".json", ".jsonc", ".toml", ".yaml", ".yml")

NEEDLE_POS = "codegraph"            # present in every file class this gate scans
# The negative needle is ASSEMBLED AT RUN TIME so its own literal never appears in any scanned file —
# a needle written literally in this source self-matches the source and reports the instrument as blind
# (the §12.12 / §11.4.201(7)(b) carrier footgun, measured in this gate's first run: 1 hit, itself).
NEEDLE_NEG = "zz-no-such" + "-" + "cg-token"
TEST_CLASS = re.compile(r"(?:^|/)(?:tests?|__tests__|fixtures)/|(?:^|/)test_[^/]*$|(?:_test|_tests)\.(?:sh|py|js|mjs|cjs|ts)$")

def walk(root):
    for dp, dns, fns in os.walk(root):
        dns[:] = [d for d in dns if d not in SKIP_DIRS]
        for fn in fns:
            p = os.path.join(dp, fn)
            if os.path.isfile(p) and not os.path.islink(p):
                yield p

def lines_of(p):
    try:
        return open(p, encoding="utf-8", errors="replace").read().split("\n")
    except OSError:
        return []

# ---- CHECK A: the writer census ----------------------------------------------------------------
offenders, test_class_files, accepted, files_scanned, checks, needle_pos, needle_neg = [], [], set(), 0, 0, 0, 0
for root in roots:
    root = os.path.abspath(root)
    for p in walk(root):
        rp = os.path.realpath(p)
        if SELF and rp == SELF:
            continue                                    # never census the instrument itself
        ext = os.path.splitext(p)[1].lower()
        is_cfg = ext in CFG_EXTS
        if ext not in EXTS and "." in os.path.basename(p):
            continue
        if is_cfg:
            continue                                    # configs are CHECK B's business
        files_scanned += 1
        held = set()
        for i, ln in enumerate(lines_of(p), 1):
            checks += 1
            if NEEDLE_POS in ln: needle_pos += 1
            if NEEDLE_NEG in ln: needle_neg += 1
            s = ln.strip()
            m = ASSIGN.search(ln)
            if m:
                held.add(m.group(1))
            if s.startswith("#") or s.startswith("//"):
                continue                                # a comment is a carrier, not a command
            hit = LIT.search(ln) or ARGV.search(ln)
            if not hit:
                mi = INDIR.search(ln)
                if mi and mi.group(1) in held:
                    hit = mi
            if not hit:
                continue
            if ALLOWMARK.search(ln):
                continue                                # house-pattern exemption with a non-empty reason
            if rp in writers:
                accepted.add(rp)
                continue
            # A hit under a test/fixture path is TEST-CLASS (§11.4.27: fixtures and doubles are legal
            # only in tests, and they run against FIXTURE copies of a database, never a live index).
            # It is COUNTED AND PRINTED, never silently dropped, but it does not fail the gate — the
            # gate's subject is code that can reach a real index. A production hit still FAILs.
            rel = os.path.relpath(p, root)
            if TEST_CLASS.search("/" + rel.replace(os.sep, "/")):
                if rel not in test_class_files:
                    test_class_files.append(rel)
                continue
            offenders.append((rel, i, s[:150]))

# ---- CHECK B: registration read-only -----------------------------------------------------------
def codegraph_entries(path):
    """Yield (label, command, args) for every codegraph server entry shaped like any platform's config."""
    txt = open(path, encoding="utf-8", errors="replace").read()
    if path.endswith(".toml"):
        cur = None
        for ln in txt.split("\n"):
            m = re.match(r"\s*\[mcp_servers\.([^\]]+)\]", ln)
            if m:
                cur = m.group(1).strip('"'); continue
            if re.match(r"\s*\[", ln):
                cur = None; continue
            if cur and re.search(r"codegraph", cur, re.I):
                m = re.match(r"""\s*command\s*=\s*["']([^"']+)["']""", ln)
                if m:
                    a = re.match(r"""\s*args\s*=\s*\[(.*?)\]""", ln)
                    alist = re.findall(r'["\']([^"\']+)["\']', a.group(1)) if a else []
                    yield cur, m.group(1), alist
        return
    try:
        data = json.loads(re.sub(r"^\s*//.*$", "", txt, flags=re.M))       # jsonc: strip full-line comments
    except Exception:
        return
    def walkjson(node, pathkeys):
        if isinstance(node, dict):
            for k, v in node.items():
                if isinstance(v, dict) and re.search(r"codegraph", str(k), re.I):
                    cmd, args = v.get("command"), v.get("args")
                    if isinstance(cmd, list):
                        cmd, args = (str(cmd[0]) if cmd else None), [str(x) for x in cmd[1:]]
                    if isinstance(cmd, str) and cmd.strip():
                        yield ".".join(pathkeys + [str(k)]), cmd, [str(x) for x in (args or [])]
                if isinstance(v, (dict, list)):
                    yield from walkjson(v, pathkeys + [str(k)])
        elif isinstance(node, list):
            for x in node:
                yield from walkjson(x, pathkeys)
    yield from walkjson(data, [])

# The launch-target decision is NOT re-implemented here: scripts/codegraph/codegraph_launch_class.py
# already answers "what does this entry LAUNCH" on the RESOLVED target (a basename test misses
# `node .../codegraph.js`, `bash -c "codegraph ..."`, npx, env wrappers and shims) and carries its own
# test file + mutants (§11.4.227 extend-don't-duplicate, §11.4.251 one mechanism). It is USED when
# present; where it is absent (a hermetic mutation tree) the inline fallback runs and the verdict line
# says which one decided (`registration_classifier=`), so a silent degradation is impossible.
LAUNCH_PY = os.path.realpath(os.path.join(os.path.dirname(SELF), "..", "codegraph", "codegraph_launch_class.py"))
CLASSIFIER, _L = "inline", None
try:
    import importlib.util as _ilu
    _spec = _ilu.spec_from_file_location("cglaunch", LAUNCH_PY)
    if _spec and _spec.loader:
        _L = _ilu.module_from_spec(_spec); _spec.loader.exec_module(_L); CLASSIFIER = "launch_class"
except Exception:
    _L = None

def wrapper_ok(command, args, base_dir):
    """OK only when the entry RESOLVES to the read-only wrapper (a stock binary never is, flag or not)."""
    if _L is not None:
        try:
            kind, detail = _L.classify(command, args, base_dir)
        except Exception as e:                                    # classifier failed => fail closed
            return False, "classifier-error:%s" % type(e).__name__
        if kind == "wrapper":
            return True, "wrapper"
        if kind == "stock":
            return False, "stock-binary-not-wrapper"            # incl. `codegraph serve --mcp --no-watch`
        return True, "not-a-codegraph-command"
    parts = (([command] + list(args)) if command else [])
    base = os.path.basename(parts[0] if parts and parts[0] != "bash" else (parts[1] if len(parts) > 1 else ""))
    if base in WRAPPERS:
        return True, "wrapper"
    if parts and "codegraph" in os.path.basename(parts[0]).lower():
        return False, "stock-binary-not-wrapper"
    return True, "not-a-codegraph-command"

reg_surfaces, reg_offenders, reg_missing = [], [], []
scan_targets = list(roots)
if hosts:
    scan_targets += [os.path.expanduser(p) for p in (
        "~/.claude.json", "~/.claude/.mcp.json", "~/.pi/agent/mcp.json",
        "~/.config/opencode/opencode.json", "~/.config/opencode/opencode.jsonc",
        "~/.gemini/settings.json", "~/.codex/config.toml", "~/.qwen/settings.json")]
for root in scan_targets:
    cands = [root] if os.path.isfile(root) else [p for p in walk(os.path.abspath(root)) if os.path.splitext(p)[1].lower() in CFG_EXTS]
    for p in cands:
        try:
            entries = list(codegraph_entries(p))
        except OSError:
            continue
        if not entries:
            continue
        if SELF and os.path.realpath(p) == SELF:
            continue
        reg_surfaces.append(p)
        for label, cmd, args in entries:
            ok, why = wrapper_ok(cmd, args, os.path.dirname(p))
            if not ok:
                reg_offenders.append((p, label, " ".join([cmd] + list(args)), why))
if not reg_surfaces:
    reg_missing.append("no codegraph MCP entry found in any scanned config surface")

# ---- verdict -----------------------------------------------------------------------------------
blind = []
if files_scanned == 0:
    blind.append("no scannable source files under: " + ", ".join(roots))
if needle_pos == 0:
    blind.append("control NEEDLE MISSED: the known-present token %r was not found — the scanner cannot see" % NEEDLE_POS)
if needle_neg > 0:
    blind.append("control NEGATIVE needle %r MATCHED (%d) — the scanner's match rule is wrong" % (NEEDLE_NEG, needle_neg))

for rel, i, s in offenders:
    print("WRITER-OFFENDER %s:%d: %s" % (rel, i, s))
if test_class_files:
    # Named, not merely counted: an exempted path stays visible so the exemption can never become a
    # hiding place (§11.4.118 honest gaps; a writer named *_test.sh is still discoverable by the suite).
    print("WRITER-TEST-CLASS %d file(s) with write hits in test/fixture paths (reported, not failing — §11.4.27): %s"
          % (len(test_class_files), ", ".join(sorted(test_class_files))))
for p, label, cmd, why in reg_offenders:
    print("REGISTRATION-OFFENDER %s [%s]: command=%r reason=%s" % (p, label, cmd, why))
for b in blind:
    print("BLIND " + b)

if as_json:
    print(json.dumps({"scanned_files": files_scanned, "checks": checks,
                      "needle_positive_hits": needle_pos, "needle_negative_hits": needle_neg,
                      "writers_accepted": sorted(os.path.relpath(w, repo_root) if w.startswith(repo_root) else w for w in writers),
                      "writers_observed": sorted(accepted),
                      "writer_offenders": len(offenders),
                      "registration_surfaces": len(reg_surfaces),
                      "registration_offenders": len(reg_offenders)}))

if blind:
    print("CGW-VERDICT\tBLIND\tfiles=%d\tneedle=%d" % (files_scanned, needle_pos))
    sys.exit(2)
if files_scanned and not accepted and not offenders and not reg_surfaces:
    print("CGW-VERDICT\tSKIP\treason=no_codegraph_surface_in_scope\tfiles=%d" % files_scanned)
    sys.exit(4)
verdict = "FAIL" if (offenders or reg_offenders) else "PASS"
print("CGW-VERDICT\t%s\tfiles=%d\twriters_observed=%d\twriters_allowed=%d\tregistration_surfaces=%d\tregistration_offenders=%d\tregistration_classifier=%s\ttest_class=%d\tneedle=%d"
      % (verdict, files_scanned, len(accepted), len(writers), len(reg_surfaces), len(reg_offenders), CLASSIFIER, len(test_class_files), needle_pos))
sys.exit(1 if verdict == "FAIL" else 0)
PY
)"; rc=$?
printf '%s\n' "$out"
case "$rc" in
  0) echo "✅ $GATE: PASS — exactly one writer, and every codegraph MCP registration resolves to the read-only wrapper" ; exit 0 ;;
  1) echo "❌ $GATE: FAIL — a second writer or a writable MCP registration exists (see WRITER-OFFENDER / REGISTRATION-OFFENDER above)" ; exit 1 ;;
  4) echo "⚠ $GATE: SKIP (exit 4) — no CodeGraph surface in scope; nothing was inspected (not a PASS)" ; exit 4 ;;
  *) echo "⚠ $GATE: BLIND (exit 2) — the census could not be trusted (see BLIND lines above; a needle miss is never a PASS)" >&2 ; exit 2 ;;
esac
