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
         "One line per anchor.", "", "```"]
for i in range(1, 61):
    lines.append("11.4.%d Anchor title number %d CONTENT-MARKER-XYZ" % (i, i))
lines += ["```", "", "Also binding: stays.", "", "## Decision architecture", "- stays", ""]
open(H + "/.claude-shared/CLAUDE.md", "w").write("\n".join(lines))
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
    s = '{\n  "model": "m1",\n  "env": {"API_TOKEN": "SECRET-VALUE-MARKER"},\n  "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "/x/hook.sh --flag"}]}]},\n  "enabledPlugins": {\n    "p1@mk": true,\n    "p2@mk": true,\n    "p3@mk": false\n  }\n}\n'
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
chk P5c-p2-named-by-project "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["plugins"];print({p["name"]:p["named_by_project"] for p in d["surface"]})' "$T/p1.json")" "{'p1@mk': False, 'p2@mk': True}"
chk P5d-disabled-not-listed "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["plugins"];print("p3@mk" in [p["name"] for p in d["surface"]])' "$T/p1.json")" False
chk P6-hook-command-length "$(py 'import json,sys;d=json.load(open(sys.argv[1]))["hooks"];print(d["settings"][0]["command_bytes"])' "$T/p1.json")" "$(printf '%s' '/x/hook.sh --flag' | wc -c)"
chk P6b-hooks-not-reducible "$(jget "$T/p1.json" hooks/reducible_by_setting)" false
# already trimmed: apply then plan again
run apply --claude-md --project-root "$H/proj" >"$T/ap0.out" 2>&1; chk A0-apply-exit $? 0
run plan --project-root "$H/proj" --json >"$T/p2.json" 2>/dev/null
chk P7-already-trimmed "$(jget "$T/p2.json" claude_md/0/status)" already-trimmed
chk P7b-saves-zero "$(jget "$T/p2.json" claude_md/0/bytes_removed)" 0
# no heading
H="$T/h2"; mkfix "$H"; python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("## Anchor index","## Other");open(p,"w").write(t)' "$H/.claude-shared/CLAUDE.md"
run plan --project-root "$H/proj" --json >"$T/p3.json" 2>/dev/null; chk P8-no-heading-exit $? 0
chk P8b-not-applicable "$(jget "$T/p3.json" claude_md/0/status)" not-applicable
b8="$(tree)"; run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk P8c-apply-refuses $? 1; chk P8d-no-change "$(tree)" "$b8"
# unreadable settings JSON does not turn the whole plan into a pass
H="$T/h3"; mkfix "$H"; echo '{ broken' >"$H/.claude-a/settings.json"
run plan --project-root "$H/proj" --json >"$T/p4.json" 2>/dev/null; chk P9-plan-continues $? 0
chk P9b-broken-flagged "$(py 'import json,sys;d=json.load(open(sys.argv[1]));print([s["status"] for s in d["settings_files"] if s["aliases"]==["a"]][0])' "$T/p4.json")" unreadable
env -i PATH="$PATH" nice -n 15 bash "$TOOL" plan >/dev/null 2>&1; chk P10-no-home-exit2 $? 2

# ---------- apply ----------
H="$T/h4"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; orig_sha="$(sha "$CM")"; cp -p "$CM" "$T/CM.orig"
b="$(tree)"; run apply --project-root "$H/proj" >/dev/null 2>&1; chk A1-no-flags-refused $? 1; chk A1b-no-change "$(tree)" "$b"
run apply --hooks --project-root "$H/proj" >/dev/null 2>&1; chk A11-hooks-not-possible $? 1; chk A11b-no-change "$(tree)" "$b"
run apply --hooks --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk A11c-hooks-with-claude-md-refused $? 1; chk A11d-no-change "$(tree)" "$b"
run plan --project-root "$H/proj" --json --save "$T/plan.json" >/dev/null 2>&1; chk A4pre-plan-saved $? 0
python3 -I -c 'import sys;a=open(sys.argv[1],"a");a.write("\nappended after plan\n")' "$CM"
run apply --claude-md --expect-plan "$T/plan.json" --project-root "$H/proj" >"$T/a4.out" 2>&1; chk A4-changed-after-plan-refused $? 1
chk A4b-unchanged "$(grep -c 'appended after plan' "$CM")" 1; chk A4c-no-backup "$(ls "$H/.helix-operator-trims" 2>/dev/null | wc -l)" 0
cp -p "$T/CM.orig" "$CM"
python3 -I - "$T/plan.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1])); p["claude_md"] = []; json.dump(p, open(sys.argv[1], "w"))
PY
run apply --claude-md --expect-plan "$T/plan.json" --project-root "$H/proj" >"$T/a9.out" 2>&1; chk A9-file-not-in-plan-refused $? 1; grep -q 'not in the proposal' "$T/a9.out" && ok A9c-reason || bad A9c-reason; chk A9b-unchanged "$(sha "$CM")" "$orig_sha"
run plan --project-root "$H/proj" --json --save "$T/plan2.json" >/dev/null 2>&1
run apply --claude-md --expect-plan "$T/plan2.json" --project-root "$H/proj" >"$T/a2.out" 2>&1; chk A2-apply-exit $? 0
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
# idempotent
n1="$(ls "$BK" | wc -l)"; run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk A10-second-apply-noop $? 0; chk A10b-no-new-backup "$(ls "$BK" | wc -l)" "$n1"
# list
run list >"$T/l.out" 2>&1; grep -q "$id" "$T/l.out" && ok L1-list-shows-backup || bad L1-list-shows-backup
# undo
run undo --backup "$id" >"$T/u1.out" 2>&1; chk U1-undo-exit $? 0
chk U1b-exact-bytes "$(sha "$CM")" "$orig_sha"; chk U1c-exact-mode "$(mode "$CM")" 664
chk U1d-symlink-kept "$([ -L "$H/.claude-a/CLAUDE.md" ] && echo yes)" yes
run undo --backup "$id" >/dev/null 2>&1; chk U1e-second-undo-noop $? 0; chk U1f-still-original "$(sha "$CM")" "$orig_sha"
# undo refused when changed after apply
run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; id2="$(ls "$BK" | sort | tail -1)"
printf 'later edit\n' >>"$CM"; chg="$(sha "$CM")"
run undo --backup "$id2" >"$T/u2.out" 2>&1; chk U2-changed-refused $? 1
chk U2b-file-untouched "$(sha "$CM")" "$chg"; grep -qi 'line [0-9]' "$T/u2.out" && ok U2c-shows-where || bad U2c-shows-where
# tampered backup / manifest
cp -p "$T/CM.orig" "$CM"; run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; id3="$(ls "$BK" | sort | tail -1)"; ap_sha="$(sha "$CM")"
printf 'x' >>"$BK/$id3/files/0.before"
run undo --backup "$id3" >/dev/null 2>&1; chk U3-tampered-backup-refused $? 1; chk U3b-untouched "$(sha "$CM")" "$ap_sha"
cp -p "$T/CM.orig" "$CM"; run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; id4="$(ls "$BK" | sort | tail -1)"; ap4="$(sha "$CM")"
sed -i 's/"applied": true/"applied": false/' "$BK/$id4/manifest.json"
run undo --backup "$id4" >"$T/u4.out" 2>&1; chk U4-tampered-manifest-refused $? 1; grep -q 'manifest hash mismatch' "$T/u4.out" && ok U4b-reason || bad U4b-reason; chk U4c-untouched "$(sha "$CM")" "$ap4"
run undo --backup "../x" >/dev/null 2>&1; chk U5-traversal-refused $? 1
run undo --backup "20200101T000000Z-deadbeef" >/dev/null 2>&1; chk U5b-unknown-refused $? 1
run undo >/dev/null 2>&1; chk U5c-missing-arg $? 2

# ---------- refusal on doubt ----------
H="$T/h5"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"
python3 -I -c 'import sys;p=sys.argv[1];t=open(p).read().replace("11.4.30 Anchor","not an anchor line");open(p,"w").write(t)' "$CM"
b="$(tree)"; run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk A8-odd-fence-line-refused $? 1; chk A8b-no-change "$(tree)" "$b"
H="$T/h6"; mkfix "$H"; mkdir -p "$H/bk"; : >"$H/.helix-operator-trims"
b="$(tree)"; run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk A5-backup-root-unusable-refused $? 1; chk A5b-no-change "$(tree)" "$b"
H="$T/h7"; mkfix "$H"; CM="$H/.claude-shared/CLAUDE.md"; o="$(sha "$CM")"
TESTING=1 FAULT=backup-corrupt run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk A5c-corrupt-backup-refused $? 1; chk A5d-target-untouched "$(sha "$CM")" "$o"
TESTING=1 FAULT=write-corrupt run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk A5e-corrupt-write-refused $? 1; chk A5f-target-untouched "$(sha "$CM")" "$o"
ls "$H/.claude-shared" | grep -q 'trims-' && bad A5g-no-temp-left || ok A5g-no-temp-left
FAULT=backup-corrupt run apply --claude-md --project-root "$H/proj" >/dev/null 2>&1; chk A5h-fault-ignored-without-testing-flag $? 0
# fault in second target rolls the first back
H="$T/h8"; mkfix "$H"; S1="$H/.claude-a/settings.json"; S2="$H/.claude-b/settings.json"; s1="$(sha "$S1")"; s2="$(sha "$S2")"; c0="$(sha "$H/.claude-shared/CLAUDE.md")"
TESTING=1 FAULT=write-fail-second run apply --claude-md --plugins --all-aliases --disable-plugin p1@mk --project-root "$H/proj" >/dev/null 2>&1; chk A12-midway-failure-exit $? 1
chk A12b-rolled-back "$(sha "$H/.claude-shared/CLAUDE.md")$(sha "$S1")$(sha "$S2")" "$c0$s1$s2"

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
chk A6c-value-flipped "$(py 'import json,sys;print(json.load(open(sys.argv[1]))["enabledPlugins"])' "$S1")" "{'p1@mk': False, 'p2@mk': True, 'p3@mk': False}"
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

echo "operator_trims tests: pass=$pass fail=$fail"
[ "$fail" -eq 0 ]
