#!/usr/bin/env bash
# test_operator_trims.sh — tests for scripts/context/operator_trims.sh (WP11 of the context-efficiency plan).
# Purpose  : prove plan is read-only and exact, apply refuses on doubt and backs up first, undo restores exact bytes and mode.
# Usage    : bash tests/context/test_operator_trims.sh   (OPERATOR_TRIMS_PY=<path> points it at a mutated copy of the tool)
# Inputs   : a fixture HOME built here under mktemp; the real HOME and the real operator files are never read or written.
# Outputs  : one PASS/FAIL line per case; exit 0 only when every case passes.
# Side-effects: writes only inside a mktemp -d directory it removes at the end.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_operator_trims.md, tests/context/test_operator_trims_mutation.sh
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TOOL="$ROOT/scripts/context/operator_trims.sh"
T="$(mktemp -d)"; : "${T:?}"
trap 'rm -rf -- "${T:?}"' EXIT
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "PASS $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1 (want '$3' got '$2')"; fi; }
sha() { sha256sum "$1" | cut -d' ' -f1; }
mode() { stat -c %a "$1"; }
# run the tool with a clean environment and the fixture HOME
run() { env -i PATH="$PATH" HOME="$H" TMPDIR="$T" OPERATOR_TRIMS_PY="${OPERATOR_TRIMS_PY:-}" OPERATOR_TRIMS_TESTING="${TESTING:-}" OPERATOR_TRIMS_FAULT="${FAULT:-}" nice -n 15 bash "$TOOL" "$@" </dev/null; }
tree() { (cd "$H" && find . \( -type f -o -type l \) -printf '%p %s %m %l\n' | sort; find . -type f -exec sha256sum {} + | sort) | sha256sum | cut -d' ' -f1; }

mkfix() { # build a fixture HOME at $1
  H="$1"; mkdir -p "$H/.claude-shared/plugins/cache/mk/p1/1.0" "$H/.claude-shared/plugins/cache/mk/p2/1.0" "$H/.claude-shared/plugins/cache/mk/p3/1.0" "$H/proj/.claude"
  python3 -I - "$H" <<'PY'
import json, os, sys
H = sys.argv[1]
lines = ["# User-scope index", "", "## Read these", "", "1. rule one stays", "", "## Anchor index", "",
         "One line per anchor, carrying the literal `11.4.N` token. Titles are",
         "abbreviated navigation labels, **not** the rule. Read the block in",
         "`constitution/Constitution.md` before relying on any of them.", "", "```"]
for i in range(1, 61):
    lines.append("11.4.%d Anchor title number %d CONTENT-MARKER-XYZ" % (i, i))
lines += ["```", "", "Also binding: stays.", "", "## Decision architecture", "- stays", ""]
open(H + "/.claude-shared/CLAUDE.md", "w").write("\n".join(lines) + (os.environ.get("FIX_TRAILING_NL", "")))
os.chmod(H + "/.claude-shared/CLAUDE.md", 0o664)
for a in ("a", "b"):
    os.makedirs(H + "/.claude-" + a, exist_ok=True)
    os.symlink(H + "/.claude-shared/CLAUDE.md", H + "/.claude-" + a + "/CLAUDE.md")
    os.symlink(H + "/.claude-shared/plugins", H + "/.claude-" + a + "/plugins")
def plug(name, skills, agents, desc):
    d = H + "/.claude-shared/plugins/cache/mk/%s/1.0" % name
    for s in range(skills):
        os.makedirs(d + "/skills/s%d" % s, exist_ok=True)
        open(d + "/skills/s%d/SKILL.md" % s, "w").write("---\nname: s%d\ndescription: %s\n---\nbody\n" % (s, desc))
    for g in range(agents):
        os.makedirs(d + "/agents", exist_ok=True)
        open(d + "/agents/g%d.md" % g, "w").write("---\nname: g%d\ndescription: %s\n---\nbody\n" % (g, desc))
plug("p1", 2, 1, "x" * 50)
plug("p2", 1, 0, "y" * 10)
plug("p3", 0, 0, "z")
inst = {"version": 2, "plugins": {"%s@mk" % n: [{"scope": "user", "installPath": H + "/.claude-shared/plugins/cache/mk/%s/1.0" % n}] for n in ("p1", "p2", "p3")}}
json.dump(inst, open(H + "/.claude-shared/plugins/installed_plugins.json", "w"))
for a, extra in (("a", True), ("b", True)):
    s = '{\n  "model": "m1",\n  "env": {"API_TOKEN": "SECRET-VALUE-MARKER"},\n  "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "/x/hook.sh --flag"}]}]},\n  "enabledPlugins": {\n    "p1@mk": true,\n    "p2@mk": true,\n    "p3@mk": false,\n    "pa-b@mk": true\n  }\n}\n'
    open(H + "/.claude-" + a + "/settings.json", "w").write(s)
    os.chmod(H + "/.claude-" + a + "/settings.json", 0o600)
open(H + "/proj/.claude/settings.json", "w").write('{"note": "uses p2@mk here"}\n')
PY
}

# ---------- plan ----------
H="$T/h1"; mkfix "$H"
before="$(tree)"
run plan --project-root "$H/proj" --json >"$T/p1.json" 2>"$T/p1.err"; chk P1-plan-exit $? 0
py() { python3 -I -c "$@"; }
jget() { py 'import json,sys;d=json.load(open(sys.argv[1]))
for k in sys.argv[2].split("/"): d=d[int(k)] if isinstance(d,list) else d[k]
print(d if isinstance(d,str) else json.dumps(d))' "$@"; }
chk P2-plan-readonly "$(tree)" "$before"
[ -e "$H/.helix-operator-trims" ] && bad P2b-no-backup-dir-created || ok P2b-no-backup-dir-created
want_removed="$(python3 -I - "$H/.claude-shared/CLAUDE.md" <<'PY'
import sys
t = open(sys.argv[1]).read().split("\n")
h = t.index("## Anchor index"); f = [i for i, l in enumerate(t) if l == "```"]
print(len("\n".join(t[h + 1:f[1] + 1]).encode()) )
PY
)"
chk P3-claude-md-status "$(jget "$T/p1.json" claude_md/0/status)" trimmable
got_before="$(jget "$T/p1.json" claude_md/0/bytes_before)"; chk P3b-bytes-before "$got_before" "$(stat -c %s "$H/.claude-shared/CLAUDE.md")"
chk P3c-bytes-removed-ge "$(py 'import json,sys;d=json.load(open(sys.argv[1]));c=d["claude_md"][0];w=int(sys.argv[2]);print(int(w-700<=c["bytes_removed"]<=w and c["bytes_after"]<c["bytes_before"]))' "$T/p1.json" "$want_removed")" 1
chk P3d-aliases-through-links "$(jget "$T/p1.json" claude_md/0/aliases)" '["a", "b", "shared"]'
chk P3e-est-tokens "$(py 'import json,sys;c=json.load(open(sys.argv[1]))["claude_md"][0];print(c["est_tokens_before"]-c["est_tokens_after"]==c["est_tokens_saved"] and c["est_tokens_saved"]>0)' "$T/p1.json")" True
grep -q 'CONTENT-MARKER-XYZ' "$T/p1.json" "$T/p1.err" && bad P4-no-file-content-printed || ok P4-no-file-content-printed
grep -q 'SECRET-VALUE-MARKER' "$T/p1.json" "$T/p1.err" && bad P4b-no-setting-value-printed || ok P4b-no-setting-value-printed
run plan --project-root "$H/proj" >"$T/p1.txt" 2>&1; grep -q 'SECRET-VALUE-MARKER\|CONTENT-MARKER-XYZ' "$T/p1.txt" && bad P4c-text-mode-no-content || ok P4c-text-mode-no-content
chk P5-plugin-p1-skills "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["plugins"];print([ (p["skills"],p["agents"]) for p in d["surface"] if p["name"]=="p1@mk"][0])' "$T/p1.json")" "(2, 1)"
chk P5b-p1-listing-bytes "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["plugins"];print([p["listing_bytes_est"]>=150 for p in d["surface"] if p["name"]=="p1@mk"][0])' "$T/p1.json")" True
chk P5c-p2-named-by-project "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["plugins"];print({p["name"]:p["named_by_project"] for p in d["surface"]})' "$T/p1.json")" "{'p1@mk': False, 'p2@mk': True, 'pa-b@mk': False}"
chk P5d-disabled-not-listed "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["plugins"];print("p3@mk" in [p["name"] for p in d["surface"]])' "$T/p1.json")" False
chk P6-hook-command-length "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["hooks"];print(d["settings"][0]["command_bytes"])' "$T/p1.json")" "$(printf '%s' '/x/hook.sh --flag' | wc -c)"
chk P6b-hooks-not-reducible "$(jget "$T/p1.json" hooks/reducible_by_setting)" false
# already trimmed: apply then plan again
run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >"$T/ap0.out" 2>&1; chk A0-apply-exit $? 0; chk A0b-warns-without-expect-plan "$(grep -c WARNING "$T/ap0.out")" 1
run plan --project-root "$H/proj" --json >"$T/p2.json" 2>/dev/null
chk P7-already-trimmed "$(jget "$T/p2.json" claude_md/0/status)" already-trimmed
chk P7b-saves-zero "$(jget "$T/p2.json" claude_md/0/bytes_removed)" 0
# no heading
H="$T/h2"; mkfix "$H"; python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("## Anchor index","## Other");open(p,"w").write(t)' "$H/.claude-shared/CLAUDE.md"
run plan --project-root "$H/proj" --json >"$T/p3.json" 2>/dev/null; chk P8-no-heading-exit $? 0
chk P8b-not-applicable "$(jget "$T/p3.json" claude_md/0/status)" not-applicable
b8="$(tree)"; run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; chk P8c-apply-refuses $? 1; chk P8d-no-change "$(tree)" "$b8"
# unreadable settings JSON does not turn the whole plan into a pass
H="$T/h3"; mkfix "$H"; echo '{ broken' >"$H/.claude-a/settings.json"
run plan --project-root "$H/proj" --json >"$T/p4.json" 2>/dev/null; chk P9-plan-continues $? 0
chk P9b-broken-flagged "$(py 'import json,sys;d=json.load(open(sys.argv[1]));print([s["status"] for s in d["settings_files"] if s["aliases"]==["a"]][0])' "$T/p4.json")" unreadable
env -i PATH="$PATH" nice -n 15 bash "$TOOL" plan >/dev/null 2>&1; chk P10-no-home-exit2 $? 2

# ---------- apply ----------
H="$T/h4"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; orig_sha="$(sha "$CM")"; cp -p "$CM" "$T/CM.orig"
b="$(tree)"; run apply --project-root "$H/proj" >/dev/null 2>&1; chk A1-no-flags-refused $? 1; chk A1b-no-change "$(tree)" "$b"
run apply --hooks --project-root "$H/proj" >/dev/null 2>&1; chk A11-hooks-not-possible $? 1; chk A11b-no-change "$(tree)" "$b"
run apply --hooks --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >"$T/a11.out" 2>&1; rc11=$?; chk A11c-hooks-with-claude-md-refused $rc11 1; grep -q -- '--hooks is not possible' "$T/a11.out" && ok A11e-hooks-reason || bad A11e-hooks-reason; chk A11d-no-change "$(tree)" "$b"
run plan --project-root "$H/proj" --json --save "$T/plan.json" >/dev/null 2>&1; chk A4pre-plan-saved $? 0
python3 -I -c 'import sys;a=open(sys.argv[1],"a");a.write("\nappended after plan\n")' "$CM"
run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --expect-plan "$T/plan.json" --project-root "$H/proj" >"$T/a4.out" 2>&1; chk A4-changed-after-plan-refused $? 1
chk A4b-unchanged "$(grep -c 'appended after plan' "$CM")" 1; chk A4c-no-backup "$(ls "$H/.helix-operator-trims" 2>/dev/null | wc -l)" 0
cp -p "$T/CM.orig" "$CM"
python3 -I - "$T/plan.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1])); p["claude_md"] = []; json.dump(p, open(sys.argv[1], "w"))
PY
run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --expect-plan "$T/plan.json" --project-root "$H/proj" >"$T/a9.out" 2>&1; chk A9-file-not-in-plan-refused $? 1; grep -q 'not in the proposal' "$T/a9.out" && ok A9c-reason || bad A9c-reason; chk A9b-unchanged "$(sha "$CM")" "$orig_sha"
run plan --project-root "$H/proj" --json --save "$T/plan2.json" >/dev/null 2>&1
run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --expect-plan "$T/plan2.json" --project-root "$H/proj" >"$T/a2.out" 2>&1; chk A2-apply-exit $? 0
chk A2b-symlinks-kept "$([ -L "$H/.claude-a/CLAUDE.md" ] && [ -L "$H/.claude-b/CLAUDE.md" ] && echo yes)" yes
chk A2c-mode-kept "$(mode "$CM")" 664
chk A2d-kept-rules "$(grep -c 'rule one stays\|Also binding: stays\|## Decision architecture\|^## Anchor index$' "$CM")" 4
grep -q '^11\.4\.' "$CM" && bad A2e-anchor-lines-gone || ok A2e-anchor-lines-gone
chk A2f-pointer-marker "$(grep -c 'ctx-wp11:anchor-pointer' "$CM")" 1
BK="$H/.helix-operator-trims"; id="$(ls "$BK" | head -1)"
chk A2g-one-backup "$(ls "$BK" | wc -l)" 1
chk A2h-backup-dir-mode "$(mode "$BK/$id")" 700
chk A2i-backup-file-modes "$(find "$BK/$id" -type f -printf '%m\n' | sort -u | tr '\n' ' ')" "600 "
chk A2j-backup-bytes-identical "$(sha "$BK/$id/files/0.before")" "$orig_sha"
grep -q "undo --backup $id" "$T/a2.out" && ok A2k-prints-undo-command || bad A2k-prints-undo-command
chk A2l-manifest-hash "$( (cd "$BK/$id" && sha256sum -c manifest.sha256 >/dev/null 2>&1 && echo ok) )" ok
chk A2m-manifest-has-no-applied-key "$(grep -c applied "$BK/$id/manifest.json")" 0
[ -f "$BK/$id/applied" ] && ok A2n-applied-marker-separate || bad A2n-applied-marker-separate
# idempotent
n1="$(ls "$BK" | wc -l)"; run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; chk A10-second-apply-noop $? 0; chk A10b-no-new-backup "$(ls "$BK" | wc -l)" "$n1"
# list
run list >"$T/l.out" 2>&1; grep -q "$id" "$T/l.out" && ok L1-list-shows-backup || bad L1-list-shows-backup
# undo
run undo --backup "$id" >"$T/u1.out" 2>&1; chk U1-undo-exit $? 0
chk U1b-exact-bytes "$(sha "$CM")" "$orig_sha"; chk U1c-exact-mode "$(mode "$CM")" 664
chk U1d-symlink-kept "$([ -L "$H/.claude-a/CLAUDE.md" ] && echo yes)" yes
run undo --backup "$id" >/dev/null 2>&1; chk U1e-second-undo-noop $? 0; chk U1f-still-original "$(sha "$CM")" "$orig_sha"
# undo refused when changed after apply
run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; id2="$(ls "$BK" | sort | tail -1)"
printf 'later edit\n' >>"$CM"; chg="$(sha "$CM")"
run undo --backup "$id2" >"$T/u2.out" 2>&1; chk U2-changed-refused $? 1
chk U2b-file-untouched "$(sha "$CM")" "$chg"; grep -qi 'line [0-9]' "$T/u2.out" && ok U2c-shows-where || bad U2c-shows-where
# tampered backup / manifest
cp -p "$T/CM.orig" "$CM"; run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; id3="$(ls "$BK" | sort | tail -1)"; ap_sha="$(sha "$CM")"
printf 'x' >>"$BK/$id3/files/0.before"
run undo --backup "$id3" >/dev/null 2>&1; chk U3-tampered-backup-refused $? 1; chk U3b-untouched "$(sha "$CM")" "$ap_sha"
cp -p "$T/CM.orig" "$CM"; run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; id4="$(ls "$BK" | sort | tail -1)"; ap4="$(sha "$CM")"
sed -i 's/"tool": "operator_trims"/"tool": "x"/' "$BK/$id4/manifest.json"
run undo --backup "$id4" >"$T/u4.out" 2>&1; chk U4-tampered-manifest-refused $? 1; grep -q 'manifest hash mismatch' "$T/u4.out" && ok U4b-reason || bad U4b-reason; chk U4c-untouched "$(sha "$CM")" "$ap4"
run undo --backup "../x" >/dev/null 2>&1; chk U5-traversal-refused $? 1
run undo --backup "20200101T000000Z-deadbeef" >/dev/null 2>&1; chk U5b-unknown-refused $? 1
run undo >/dev/null 2>&1; chk U5c-missing-arg $? 2

# ---------- refusal on doubt ----------
H="$T/h5"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"
python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("11.4.30 Anchor","not an anchor line");open(p,"w").write(t)' "$CM"
b="$(tree)"; run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; chk A8-odd-fence-line-refused $? 1; chk A8b-no-change "$(tree)" "$b"
H="$T/h6"; mkfix "$H"; mkdir -p "$H/bk"; : >"$H/.helix-operator-trims"
b="$(tree)"; run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; chk A5-backup-root-unusable-refused $? 1; chk A5b-no-change "$(tree)" "$b"
H="$T/h7"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; o="$(sha "$CM")"
TESTING=1 FAULT=backup-corrupt run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; chk A5c-corrupt-backup-refused $? 1; chk A5d-target-untouched "$(sha "$CM")" "$o"
TESTING=1 FAULT=write-corrupt run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; chk A5e-corrupt-write-refused $? 1; TESTING=1 FAULT=write-corrupt run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" 2>&1 | grep -q 'temp file did not verify' && ok A5e2-temp-verify-reason || bad A5e2-temp-verify-reason; chk A5f-target-untouched "$(sha "$CM")" "$o"
ls "$H/.claude-shared" | grep -q 'trims-' && bad A5g-no-temp-left || ok A5g-no-temp-left
FAULT=backup-corrupt run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --project-root "$H/proj" >/dev/null 2>&1; chk A5h-fault-ignored-without-testing-flag $? 0
# fault in second target rolls the first back
H="$T/h8"; mkfix "$H"; S1="$H/.claude-a/settings.json"; S2="$H/.claude-b/settings.json"; s1="$(sha "$S1")"; s2="$(sha "$S2")"; c0="$(sha "$H/.claude-shared/CLAUDE.md")"
TESTING=1 FAULT=write-fail-second run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >/dev/null 2>&1; chk A12-midway-failure-exit $? 1
chk A12b-rolled-back "$(sha "$H/.claude-shared/CLAUDE.md")$(sha "$S1")$(sha "$S2")" "$c0$s1$s2"
chk A12c-rollback-mode "$(mode "$H/.claude-shared/CLAUDE.md")" 664
BK8="$H/.helix-operator-trims"; id8="$(ls "$BK8" | head -1)"
chk A12d-manifest-valid-after-failure "$( (cd "$BK8/$id8" && sha256sum -c manifest.sha256 >/dev/null 2>&1 && echo ok) )" ok
TESTING=1 FAULT=write-fail-second run apply --claude-md --file "$H/.claude-shared/CLAUDE.md" --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >"$T/a12.out" 2>&1
grep -q "$id8\|20[0-9]*T[0-9]*Z-" "$T/a12.out" && ok A12e-prints-backup-id || bad A12e-prints-backup-id
grep -q 'rolled back to original' "$T/a12.out" && ok A12f-prints-target-state || bad A12f-prints-target-state

# ---------- plugins ----------
H="$T/h9"; mkfix "$H"; S1="$H/.claude-a/settings.json"; S2="$H/.claude-b/settings.json"; s2="$(sha "$S2")"; cp -p "$S1" "$T/S1.orig"
while IFS='|' read -r args msg; do
  b="$(tree)"; run apply $args --project-root "$H/proj" >"$T/a7.out" 2>&1; chk "A7-refuse[$args]" $? 1; chk "A7-nochange[$args]" "$(tree)" "$b"
  grep -q -- "$msg" "$T/a7.out" && ok "A7-reason[$args]" || bad "A7-reason[$args] (want '$msg')"
done <<'LIST'
--plugins --alias a|needs at least one --disable-plugin
--plugins --disable-plugin p1@mk|needs --alias
--plugins --alias a --disable-plugin nope@mk|not enabled in any readable settings file
--plugins --alias a --disable-plugin p3@mk|not enabled in any readable settings file
--plugins --alias a --disable-plugin p2@mk|named by the project
--plugins --alias zz --disable-plugin p1@mk|unknown alias
LIST
run apply --plugins --alias a --disable-plugin p1@mk --project-root "$H/proj" >"$T/a6.out" 2>&1; chk A6-plugin-apply-exit $? 0
chk A6b-only-that-line-changed "$(diff "$T/S1.orig" "$S1" | grep -c '^[<>]')" 2
chk A6c-value-flipped "$(py 'import json,sys;print(json.load(open(sys.argv[1]))["enabledPlugins"])' "$S1")" "{'p1@mk': False, 'p2@mk': True, 'p3@mk': False, 'pa-b@mk': True}"
chk A6d-other-alias-untouched "$(sha "$S2")" "$s2"; chk A6e-mode-kept "$(mode "$S1")" 600
id="$(ls "$H/.helix-operator-trims" | head -1)"; run undo --backup "$id" >/dev/null 2>&1; chk A6f-undo-exit $? 0
chk A6g-undo-exact "$(sha "$S1")" "$(sha "$T/S1.orig")"
grep -q 'SECRET-VALUE-MARKER' "$T/a6.out" && bad A6h-apply-prints-no-value || ok A6h-apply-prints-no-value
# --all-aliases
run apply --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >/dev/null 2>&1; chk A6i-all-aliases-exit $? 0
chk A6j-both-flipped "$(grep -c '"p1@mk": false' "$S1" "$S2" | tr '\n' ' ')" "$S1:1 $S2:1 "
# unlisted file is never touched: an unrelated file with a settings-like name
H="$T/h10"; mkfix "$H"; echo '{"enabledPlugins":{"p1@mk":true}}' >"$H/proj/.claude/settings.local.json"; o="$(sha "$H/proj/.claude/settings.local.json")"
run apply --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >/dev/null 2>&1
chk A13-unlisted-file-untouched "$(sha "$H/proj/.claude/settings.local.json")" "$o"


# ---------- review round 1 (F1..F15) ----------
for fault in oserror-mkstemp interrupt-second sigterm-second; do
  H="$T/f1$fault"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; S1="$H/.claude-a/settings.json"; S2="$H/.claude-b/settings.json"
  c0="$(sha "$CM")"; s1="$(sha "$S1")"; s2="$(sha "$S2")"
  TESTING=1 FAULT=$fault run apply --claude-md --file "$CM" --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >"$T/f1.out" 2>&1; chk "F1-$fault-exit" $? 1
  chk "F1-$fault-all-restored" "$(sha "$CM")$(sha "$S1")$(sha "$S2")" "$c0$s1$s2"; chk "F1-$fault-mode" "$(mode "$CM")" 664
  grep -q 'rolled back to original' "$T/f1.out" && grep -q 'backup 20' "$T/f1.out" && ok "F1-$fault-reports" || bad "F1-$fault-reports"
  ls "$H/.claude-shared" "$H/.claude-a" | grep -q 'trims-' && bad "F1-$fault-no-temp" || ok "F1-$fault-no-temp"
done
H="$T/f1c"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; c0="$(sha "$CM")"
TESTING=1 FAULT=rollback-fail run apply --claude-md --file "$CM" --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >"$T/f1c.out" 2>&1; chk F1c-rollback-failure-exit $? 1
grep -q 'STILL CHANGED' "$T/f1c.out" && ok F1d-names-target-still-changed || bad F1d-names-target-still-changed
[ "$(sha "$CM")" != "$c0" ] && ok F1e-file-is-in-the-changed-state-as-reported || bad F1e-file-is-in-the-changed-state-as-reported
idc="$(ls "$H/.helix-operator-trims" | head -1)"; run undo --backup "$idc" >/dev/null 2>&1; chk F1f-undo-recovers $? 0; chk F1g-undo-exact "$(sha "$CM")" "$c0"
H="$T/f1r"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; TESTING=1 FAULT=touch-before-write run apply --claude-md --file "$CM" --project-root "$H/proj" >/dev/null 2>&1; chk F1h-edit-before-write-refused $? 1
chk F1i-others-edit-kept "$(grep -c 'edited by someone else' "$CM")" 1
H="$T/f1t"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; c0="$(sha "$CM")"
TESTING=1 FAULT=touch-in-atomic run apply --claude-md --file "$CM" --project-root "$H/proj" >"$T/f1t.out" 2>&1; chk F1t-edit-in-write-window-refused $? 1
grep -q 'changed just before the rename' "$T/f1t.out" && ok F1t2-reason || bad F1t2-reason
grep -q 'edited inside the write window' "$CM" && ok F1t3-others-edit-kept || bad F1t3-others-edit-kept
# F2: undo works after a completed apply even without the marker; manifest is not rewritten
H="$T/f2"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; c0="$(sha "$CM")"; run apply --claude-md --file "$CM" --project-root "$H/proj" >/dev/null 2>&1
id="$(ls "$H/.helix-operator-trims" | head -1)"; rm -f "$H/.helix-operator-trims/$id/applied"; run undo --backup "$id" >/dev/null 2>&1; chk F2-undo-without-marker $? 0; chk F2b-exact "$(sha "$CM")" "$c0"
# F3: text between heading and fence is never deleted unseen
H="$T/f3"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"
python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("## Anchor index\n","## Anchor index\n\n## Host safety\nNEVER run X on the host.\n",1);open(p,"w").write(t)' "$CM"
b="$(tree)"; run apply --claude-md --file "$CM" --project-root "$H/proj" >"$T/f3.out" 2>&1; chk F3-extra-section-refused $? 1; chk F3b-unchanged "$(tree)" "$b"; grep -q 'known intro' "$T/f3.out" && ok F3c-reason || bad F3c-reason
H="$T/f3d"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("## Anchor index\n","## Anchor index\n\n## Anchor index\n",1);open(p,"w").write(t)' "$CM"
run apply --claude-md --file "$CM" --project-root "$H/proj" >/dev/null 2>&1; chk F3d-duplicate-heading-refused $? 1
# exact trimmed bytes, with and without a trailing newline
for nl in "" $'\n'; do
  H="$T/x1${#nl}"; FIX_TRAILING_NL="$nl" mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; cp -p "$CM" "$T/x1.orig"
  run apply --claude-md --file "$CM" --project-root "$H/proj" >/dev/null 2>&1
  python3 -I - "$T/x1.orig" "$T/x1.want" <<'PY'
import sys
t = open(sys.argv[1]).read().split("\n")
h = t.index("## Anchor index"); f = [i for i, l in enumerate(t) if l == "```"]
ptr = ["", "<!-- ctx-wp11:anchor-pointer -->",
       "The per-anchor list is not inlined here (context trim, WP11). Anchors are `\u00a711.4.N`; the canonical block of any",
       "anchor is one hop away: `grep -n '\u00a711\\.4\\.<N> \u2014' constitution/Constitution.md`, or the L1 index",
       "`constitution/progressive/index.md` in a checkout that carries it. Canon wins over any index."]
open(sys.argv[2], "w").write("\n".join(t[:h + 1] + ptr + t[f[1] + 1:]))
PY
  cmp -s "$CM" "$T/x1.want" && ok "X1-exact-bytes[nl=${#nl}]" || bad "X1-exact-bytes[nl=${#nl}]"
done
# F4: both spellings, missing root fails closed
H="$T/f4"; mkfix "$H"; S1="$H/.claude-a/settings.json"
printf '{"permissions": {"allow": ["mcp__plugin_pa-b_srv__tool"]}}\n' >"$H/proj/.claude/settings.json"
run apply --plugins --alias a --disable-plugin pa-b@mk --project-root "$H/proj" >"$T/f4.out" 2>&1; chk F4-hyphen-spelling-kept $? 1; grep -q 'named by the project' "$T/f4.out" && ok F4b-reason || bad F4b-reason
printf '{"permissions": {"allow": ["mcp__plugin_pa_b_srv__tool"]}}\n' >"$H/proj/.claude/settings.json"
run apply --plugins --alias a --disable-plugin pa-b@mk --project-root "$H/proj" >/dev/null 2>&1; chk F4c-underscore-spelling-kept $? 1
run apply --plugins --alias a --disable-plugin p1@mk --project-root "$H/no-such-dir" >"$T/f4d.out" 2>&1; chk F4d-missing-root-fails-closed $? 1; grep -q 'cannot tell' "$T/f4d.out" && ok F4e-reason || bad F4e-reason
# R3: key text found twice is ambiguous
H="$T/r3"; mkfix "$H"; python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("\"model\": \"m1\",","\"model\": \"m1\", \"other\": {\"p1@mk\": true},",1);open(p,"w").write(t)' "$H/.claude-a/settings.json"
run apply --plugins --alias a --disable-plugin p1@mk --project-root "$H/proj" >"$T/r3.out" 2>&1; chk R3-ambiguous-key-refused $? 1; grep -q 'unambiguously' "$T/r3.out" && ok R3b-reason || bad R3b-reason
# R10 + F7: duplicate key makes the file unreadable, and --all-aliases names it instead of skipping
H="$T/r10"; mkfix "$H"; python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("\"p1@mk\": true,","\"p1@mk\": true, \"p1@mk\": true,",1);open(p,"w").write(t)' "$H/.claude-a/settings.json"
b="$(tree)"; run apply --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >"$T/r10.out" 2>&1; chk F7-all-aliases-unreadable-refused $? 1; chk F7b-no-change "$(tree)" "$b"; grep -q 'unreadable' "$T/r10.out" && ok F7c-reason || bad F7c-reason
# R9: unwritable directory refused before any write, no backup
H="$T/r9"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; c0="$(sha "$CM")"; chmod 555 "$H/.claude-b"
run apply --claude-md --file "$CM" --plugins --alias b --disable-plugin p1@mk --project-root "$H/proj" >"$T/r9.out" 2>&1; chk R9-unwritable-refused $? 1
chmod 755 "$H/.claude-b"; chk R9b-claude-md-untouched "$(sha "$CM")" "$c0"; [ -e "$H/.helix-operator-trims" ] && bad R9c-no-backup-made || ok R9c-no-backup-made
grep -q 'not writable' "$T/r9.out" && ok R9d-reason || bad R9d-reason
# R11: a second undo repairs a wrong mode
H="$T/r11"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; run apply --claude-md --file "$CM" --project-root "$H/proj" >/dev/null 2>&1; id="$(ls "$H/.helix-operator-trims" | head -1)"
run undo --backup "$id" >/dev/null 2>&1; chmod 600 "$CM"; run undo --backup "$id" >/dev/null 2>&1; chk R11-mode-repaired "$(mode "$CM")" 664
# F8: plan json carries no hook matcher/event names; saved plan is private
H="$T/f8"; mkfix "$H"; run plan --project-root "$H/proj" --json --save "$T/f8.json" >"$T/f8.out" 2>&1
grep -q 'PreToolUse\|"matcher"' "$T/f8.out" "$T/f8.json" && bad F8-no-hook-names || ok F8-no-hook-names
chk F8b-saved-mode "$(mode "$T/f8.json")" 600
# F12: --claude-md needs --file naming a listed file
run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk F12-needs-file $? 1
run apply --claude-md --file "$H/proj/.claude/settings.json" --project-root "$H/proj" >/dev/null 2>&1; chk F12b-unlisted-file-refused $? 1

# ---------- review round 2 / 3 (B1..B5) ----------
trio() { H="$1"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; S1="$H/.claude-a/settings.json"; S2="$H/.claude-b/settings.json"; c0="$(sha "$CM")"; s1="$(sha "$S1")"; s2="$(sha "$S2")"; }
TRIO_ARGS=(--plugins --all-aliases --disable-plugin p1@mk)
for fault in multisig-second sighup-second signal-in-rollback; do
  trio "$T/b1$fault"
  TESTING=1 FAULT=$fault run apply --claude-md --file "$CM" "${TRIO_ARGS[@]}" --project-root "$H/proj" >"$T/b1.out" 2>&1; chk "B1-$fault-exit" $? 1
  chk "B1-$fault-all-restored" "$(sha "$CM")$(sha "$S1")$(sha "$S2")" "$c0$s1$s2"
  grep -q 'rolled back to original' "$T/b1.out" && ok "B1-$fault-reports" || bad "B1-$fault-reports"
done
# N1: interrupted right after the rename of a target: that target is rolled back, not called untouched
trio "$T/n1"; TESTING=1 FAULT=interrupt-after-rename run apply --claude-md --file "$CM" --project-root "$H/proj" >"$T/n1.out" 2>&1; chk N1-exit $? 1
chk N1-restored "$(sha "$CM")" "$c0"; grep -q 'rolled back to original' "$T/n1.out" && ok N1-reports || bad N1-reports
# N5: another writer's edit is kept and reported as left as is
trio "$T/n5"; TESTING=1 FAULT=edit-first-then-fail-second run apply --claude-md --file "$CM" "${TRIO_ARGS[@]}" --project-root "$H/proj" >"$T/n5.out" 2>&1; chk N5-exit $? 1
grep -q 'left as is' "$T/n5.out" && ok N5-reports-left-as-is || bad N5-reports-left-as-is
chk N5-others-edit-kept "$(grep -c 'edited by someone else after our write' "$CM")" 1
# N6: a failed rollback of one target does not stop the others; undo then restores everything
trio "$T/n6"; TESTING=1 FAULT=rollback-fail-third run apply --claude-md --file "$CM" "${TRIO_ARGS[@]}" --project-root "$H/proj" >"$T/n6.out" 2>&1; chk N6-exit $? 1
chk N6-both-named "$(grep -c 'STILL CHANGED' "$T/n6.out")" 2
id6="$(ls "$H/.helix-operator-trims" | head -1)"; run undo --backup "$id6" >/dev/null 2>&1; chk N6-undo-exit $? 0
chk N6-undo-restores-all "$(sha "$CM")$(sha "$S1")$(sha "$S2")" "$c0$s1$s2"
# B5: an error inside the rollback loop for one target does not abort the rest
trio "$T/b5"; TESTING=1 FAULT=stat-vanish-rollback run apply --claude-md --file "$CM" "${TRIO_ARGS[@]}" --project-root "$H/proj" >"$T/b5.out" 2>&1; chk B5-exit $? 1
grep -q 'settings.json: rolled back to original' "$T/b5.out" && ok B5-later-targets-still-visited || bad B5-later-targets-still-visited
grep -q 'STILL CHANGED' "$T/b5.out" && ok B5-failed-target-named || bad B5-failed-target-named
id5="$(ls "$H/.helix-operator-trims" | head -1)"; run undo --backup "$id5" >/dev/null 2>&1; chk B5-undo-restores "$(sha "$CM")" "$c0"
# B4: marker write failure after the last target says the targets changed and points to undo
trio "$T/b4"; TESTING=1 FAULT=marker-fail run apply --claude-md --file "$CM" --project-root "$H/proj" >"$T/b4.out" 2>&1; chk B4-exit $? 0
grep -q 'ARE changed' "$T/b4.out" && grep -q 'undo --backup' "$T/b4.out" && ok B4-says-changed-and-undo || bad B4-says-changed-and-undo
id4b="$(ls "$H/.helix-operator-trims" | head -1)"; run undo --backup "$id4b" >/dev/null 2>&1; chk B4-undo-works $? 0; chk B4-undo-exact "$(sha "$CM")" "$c0"
# R5: text between the intro and the fence is never deleted unseen
trio "$T/r5"; python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("\n```\n11.4.1 ","\nNEVER run X on the host.\n```\n11.4.1 ",1);open(p,"w").write(t)' "$CM"
b="$(tree)"; run apply --claude-md --file "$CM" --project-root "$H/proj" >"$T/r5.out" 2>&1; chk R5-text-before-fence-refused $? 1; chk R5b-unchanged "$(tree)" "$b"
# B2 / N3 / N4: the project-name guard fails closed
pg() { # name setup-command ; expects refusal "cannot tell" (rc 1)
  trio "$T/$1"; eval "$2"
  timeout 30 env -i PATH="$PATH" HOME="$H" TMPDIR="$T" OPERATOR_TRIMS_PY="${OPERATOR_TRIMS_PY:-}" nice -n 15 bash "$TOOL" apply --plugins --alias a --disable-plugin p1@mk --project-root "$H/proj" >"$T/$1.out" 2>&1; echo $?
}
if [ "$(id -u)" != 0 ]; then
  chk N3-unreadable-file-fails-closed "$(pg n3 'echo "x" >"$H/proj/.claude/secret.md"; chmod 000 "$H/proj/.claude/secret.md"')" 1; grep -q 'cannot tell' "$T/n3.out" && ok N3b-reason || bad N3b-reason
  chmod 644 "$T/n3/proj/.claude/secret.md" 2>/dev/null
  chk B2a-unreadable-subdir-fails-closed "$(pg b2a 'mkdir "$H/proj/.claude/commands"; chmod 000 "$H/proj/.claude/commands"')" 1; grep -q 'cannot tell' "$T/b2a.out" && ok B2a-reason || bad B2a-reason
  chmod 755 "$T/b2a/proj/.claude/commands"
  chk B2b-unreadable-claude-dir-fails-closed "$(pg b2b 'chmod 000 "$H/proj/.claude"')" 1; chmod 755 "$T/b2b/proj/.claude"
fi
chk N4-huge-file-fails-closed "$(pg n4 'truncate -s 21000000 "$H/proj/.claude/big.bin"')" 1; grep -q 'cannot tell' "$T/n4.out" && ok N4b-reason || bad N4b-reason
chk B2c-linked-dir-is-followed "$(pg b2c 'mkdir "$H/real-cmds"; echo "use p1@mk here" >"$H/real-cmds/a.md"; ln -s "$H/real-cmds" "$H/proj/.claude/commands"')" 1; grep -q 'named by the project' "$T/b2c.out" && ok B2c-reason || bad B2c-reason
chk B2d-link-loop-terminates "$(pg b2d 'mkdir "$H/proj/.claude/loop"; ln -s .. "$H/proj/.claude/loop/up"')" 0
chk B2e-fifo-fails-closed "$(pg b2e 'mkfifo "$H/proj/.claude/pipe"')" 1; grep -q 'cannot tell' "$T/b2e.out" && ok B2e-reason || bad B2e-reason
# dotted plugin name matched through the underscore spelling
trio "$T/dot"; python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("pa-b@mk","pa.b@mk");open(p,"w").write(t)' "$S1"
printf '{"permissions": {"allow": ["mcp__plugin_pa_b_srv__tool"]}}\n' >"$H/proj/.claude/settings.json"
run apply --plugins --alias a --disable-plugin pa.b@mk --project-root "$H/proj" >"$T/dot.out" 2>&1; chk DOT-dotted-name-kept $? 1; grep -q 'named by the project' "$T/dot.out" && ok DOT-reason || bad DOT-reason
echo
echo "operator_trims tests: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
