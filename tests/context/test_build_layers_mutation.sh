#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done
# test_build_layers_mutation.sh — paired mutants for scripts/context/build_layers.py, progressive/generate_split.py
#                                 and the two group entries added to scripts/anchors/anchor_lib.py (WP1).
# Purpose  : prove tests/context/test_build_layers.sh can FAIL: each mutant of the generator must make it fail.
# Usage    : bash tests/context/test_build_layers_mutation.sh        (about 12 minutes: one full test run per mutant)
# Inputs   : the real generator files, copied into a scratch tree whose other entries are symlinks to the real tree.
# Outputs  : one KILLED/SURVIVED/BROKEN line per mutant; exit 0 only if the clean copy passes and every mutant is killed.
# Side-effects: writes only inside a mktemp -d directory it removes at the end; no tracked file is edited.
# Depends  : bash, python3 (stdlib only).
# See also : docs/scripts/test_build_layers_mutation.md
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
T="$(mktemp -d)"; : "${T:?}"
trap 'chmod -R u+rwx "${T:?}" 2>/dev/null; rm -rf -- "${T:?}"' EXIT
killed=0; survived=0
mkcopy() { # name : a scratch repo whose three generator files are private copies and everything else is a link
  local d="$T/$1"; mkdir -p "$d/scripts/context" "$d/scripts/anchors" "$d/progressive" "$d/config"
  cp "$ROOT/scripts/context/build_layers.py" "$d/scripts/context/"
  cp "$ROOT/scripts/anchors/anchor_lib.py" "$d/scripts/anchors/"
  cp "$ROOT/scripts/context/canon_census.py" "$d/scripts/context/"
  cp "$ROOT/progressive/generate_split.py" "$d/progressive/"
  ln -s "$ROOT/Constitution.md" "$d/Constitution.md"
  ln -s "$ROOT/config/context" "$d/config/context"
  local e; for e in "$ROOT"/progressive/*; do
    case "$(basename "$e")" in generate_split.py) ;; *) ln -s "$e" "$d/progressive/$(basename "$e")";; esac
  done
}
runtest() { BUILD="$T/$1/scripts/context/build_layers.py" CENSUS="$T/$1/scripts/context/canon_census.py" nice -n 15 bash "$HERE/test_build_layers.sh" >"$T/$1.out" 2>&1; }
mkcopy clean
if runtest clean; then echo "CONTROL clean copy passes"; else echo "CONTROL FAILED: clean copy does not pass"; tail -5 "$T/clean.out"; exit 1; fi
mut() { # name file old new [old new ...]
  local n="$1" f="$2"; shift 2
  if [ -n "${MUT_ONLY:-}" ] && ! printf '%s\n' "$MUT_ONLY" | tr ',' '\n' | grep -qx "$n"; then return 0; fi   # MUT_ONLY=a,b reruns just those mutants
  mkcopy "$n"
  if ! python3 -I - "$T/$n/$f" "$@" <<'PY'
import sys
p=sys.argv[1]; a=sys.argv[2:]; s=open(p).read()
for old,new in zip(a[0::2],a[1::2]):
    if s.count(old)!=1:
        sys.stderr.write("mutation anchor found %d times: %r\n"%(s.count(old),old[:60])); sys.exit(3)
    s=s.replace(old,new)
open(p,"w").write(s)
PY
  then echo "BROKEN   $n (anchor missing)"; survived=$((survived+1)); return; fi
  if runtest "$n"; then echo "SURVIVED $n"; survived=$((survived+1)); else echo "KILLED   $n"; killed=$((killed+1)); fi
}
BL=scripts/context/build_layers.py; GS=progressive/generate_split.py; AL=scripts/anchors/anchor_lib.py
# --- cards
mut card-shape-check-off $BL '    u = bare(t)
    if len(t) < MIN_SENTENCE:' '    return None
    u = bare(t)
    if len(t) < MIN_SENTENCE:'
mut card-bad-lead-never-matches $BL '    if BAD_LEAD_RE.match(u) or BAD_ANY_RE.search(t):' '    if False:'
mut card-quote-lead-allowed $BL '    if t.lstrip().startswith(">"):' '    if False:'
mut card-verbatim-check-off $BL '    parts = card_text.split(JOIN)' '    return None
    parts = card_text.split(JOIN)'
mut override-verbatim-check-off $BL '            vp = verbatim_problem(text, rule_bytes.decode("utf-8"))
            if vp:' '            vp = None
            if vp:'
mut override-see-unchecked $BL '            if bad_see:' '            if False:'
mut stale-override-allowed $BL '    if stale:
        raise Fatal("card_overrides.json' '    if False:
        raise Fatal("card_overrides.json'
mut list-marker-split-allowed $BL '        if low in ABBREV_TOK or SECTION_TOK.match(tok) or LIST_MARK_TOK.match(tok):' '        if low in ABBREV_TOK or SECTION_TOK.match(tok):'
mut abbreviation-split-allowed $BL '        if low in ABBREV_TOK or SECTION_TOK.match(tok) or LIST_MARK_TOK.match(tok):' '        if SECTION_TOK.match(tok) or LIST_MARK_TOK.match(tok):'
mut last-modal-sentence-wins $BL 'MODAL1_RE = re.compile(r"\b(MUST|NEVER|FORBIDDEN|REQUIRED|MANDATORY|SHALL)\b")' 'MODAL1_RE = re.compile(r"\b(MUST|NEVER|FORBIDDEN|REQUIRED|MANDATORY|SHALL)\b$")'
mut summary-label-bonus-removed $BL 'SUMMARY_LABEL_RE = re.compile(r"^[*_ ]*(?:Compact summary|Summary|The mandate|Operative rule|The rule|Rule)[:.]?' 'SUMMARY_LABEL_RE = re.compile(r"^[*_ ]*(?:Compactsummary|Summaryx|The mandatex|Operative rulex|The rulex|Rulex)[:.]?'
mut card-text-altered-no-guard $BL '        if text.encode("utf-8") not in rule_bytes:' '        text = text.replace(" ", "  ", 1)
        if False:'
mut card-verbatim-guard-removed-and-text-cut $BL '        if text.encode("utf-8") not in rule_bytes:' '        text = text[:-1]
        if False:'
mut first-card-dropped $BL '        cards.append(card)' '        if c["id"] != "§7.1":
            cards.append(card)'
mut stale-source-hash $BL 'sha256_bytes(rule_bytes)[:SHA_LEN]' 'sha256_bytes(rule_bytes + b"x")[:SHA_LEN]'
mut cards-keys-unsorted $BL 'json.dumps(c, sort_keys=True, ensure_ascii=False, separators=(",", ":")) for c in cards]' 'json.dumps(c, sort_keys=False, ensure_ascii=False, separators=(",", ":")) for c in cards]'
mut lowercase-required-is-modal $BL 'MODAL1_RE = re.compile(r"\b(MUST|NEVER|FORBIDDEN|REQUIRED|MANDATORY|SHALL)\b")' 'MODAL1_RE = re.compile(r"\b(MUST|NEVER|FORBIDDEN|REQUIRED|MANDATORY|SHALL|required)\b")'
# --- L1
mut id-dropped-from-l1 $BL '        ids = [e["id"].lstrip("§") for e in entries if e["group"] == g]' '        ids = [e["id"].lstrip("§") for e in entries if e["group"] == g][1:]'
mut l1-header-not-deterministic $BL 'do not edit.",' 'do not edit. " + str(__import__("time").time_ns()),'
mut group-fallback-instead-of-error $BL '        raise Fatal(f"anchor {anchor_id} has no group (add it to EXPLICIT_ID_GROUPS or an id range in scripts/anchors/anchor_lib.py)")' '        return "testing-and-tdd"'
mut unused-trigger-group-allowed $BL '    if unused:' '    if False:'
mut missing-trigger-group-allowed $BL '    if missing:' '    if False:'
# --- limits and budgets
mut hard-ceiling-raised $BL 'CARDS_FORM_HARD_CEILING = 210000' 'CARDS_FORM_HARD_CEILING = 21000000'
mut hard-ceiling-build-check-off $BL '    if measured > CARDS_FORM_HARD_CEILING:' '    if False:'
mut hard-ceiling-limit-not-clamped $BL 'min(-(-measured * 11 // 10), CARDS_FORM_HARD_CEILING)' '-(-measured * 11 // 10)'
mut hard-ceiling-limits-file-unchecked $BL '            if lim.get("cards_form_limit_bytes", 0) > CARDS_FORM_HARD_CEILING:' '            if False:'
mut limit-has-no-headroom $BL '-(-measured * 11 // 10)' 'measured'
mut limits-file-not-compared $BL '    elif lp.read_bytes() != limits_bytes(info["limits"]):' '    elif False:'
mut reasonless-long-card-allowed $BL '        elif n > CARD_NORMAL_MAX and not c.get("long"):' '        elif False:'
mut over-2000-allowed $BL '        if n > CARD_LONG_MAX:
            problems.append' '        if False:
            problems.append'
mut l1-over-budget-allowed $BL '    if l1 > L1_MAX:' '    if False:'
mut missing-card-not-reported $BL '        if a["id"] not in cids:' '        if False:'
# --- check and write behaviour
mut check-never-fails $BL '    if problems:
        print("check: FAIL", file=sys.stderr)' '    if False:
        print("check: FAIL", file=sys.stderr)'
# --- the independent census (the real generator is untouched, the census instrument is mutated)
CC=scripts/context/canon_census.py
mut only-first-span-verified $BL '    for p in parts:
        if not p.strip():' '    for p in parts[:1]:
        if not p.strip():'
mut census-digit-headings-not-seen $CC 'HEADING_SHAPE = re.compile(r"^(#{1,6})[ \t]+(§|\d|Appendix\b)")' 'HEADING_SHAPE = re.compile(r"^(#{1,6})[ \t]+(§|Appendix\b)")'
mut census-needle-present-unchecked $CC '    if needle_present not in ids:' '    if False:'
mut census-needle-absent-unchecked $CC '    if needle_absent in ids:' '    if False:'
mut census-unlisted-heading-ignored $CC '        if got is None:' '        if False:'
mut census-rule-file-content-unchecked $CC '        if data != want.encode("utf-8"):' '        if False:'
mut census-tiling-unchecked $CC '            if ra["line_end"] + 1 != rb["line_start"]:' '            if False:'
mut census-count-unchecked $CC '    if canon_nonblank != rule_nonblank:' '    if False:'
# --- extra files, triggers
mut extra-rule-files-ignored $BL '    for k in sorted((set(have) - set(files)) | odd):' '    for k in sorted(set(have) - set(files) - {"rules/notes.txt"}):'
mut extra-dirs-and-links-not-odd $BL '            if p.is_symlink() or p.is_dir() or not p.is_file():' '            if False:'
mut extra-non-md-written-kept $BL '        for p in sorted(Path(td).rglob("*")):' '        for p in sorted(Path(td).rglob("*.md")):'
mut generic-trigger-allowed $BL '            if w in GENERIC_TRIGGERS:' '            if False:'
mut short-trigger-allowed $BL '            if len(w) < 3:' '            if False:'
mut duplicate-trigger-allowed $BL '            if w in seen:' '            if False:'
mut ungrounded-trigger-allowed $BL '            if w not in text.get(g, ""):' '            if False:'
mut canon-unreadable-is-exit-1 $BL 'raise Fatal(f"canon unreadable: {src}", 2)' 'raise Fatal(f"canon unreadable: {src}", 1)'
mut stale-rule-file-kept $BL '            if rel not in want_rules:
                p.unlink()' '            if False:
                p.unlink()'
# --- the split
mut numbered-section-form-dropped $GS '        sec = SECTION_RE.match(line)' '        sec = None'
mut appendix-form-dropped $GS '        app = APPENDIX_RE.match(line)' '        app = None'
mut bare-heading-form-dropped $GS '        bare = BARE_RE.match(line)' '        bare = None'
mut lettered-heading-form-dropped $GS 'CLAUSE_RE = re.compile(r"^(#{2,6})\s+§(\d+(?:\.\d+)*(?:\.[A-Z])?)\.?' 'CLAUSE_RE = re.compile(r"^(#{2,6})\s+§(\d+(?:\.\d+)*)\.?'
mut lettered-bold-form-dropped $GS 'BOLD_RE = re.compile(r"^\*\*§(\d+(?:\.\d+)*(?:\([A-Z]\))?)' 'BOLD_RE = re.compile(r"^\*\*§(\d+(?:\.\d+)*)'
mut rule-file-name-keeps-parentheses $GS 'return re.sub(r"\(([A-Z])\)", r"_\1", anchor_id.lstrip("§")) + ".md"' 'return anchor_id.lstrip("§") + ".md"'
# --- the anchor library
mut section-8-group-removed $AL '    "8": "testing-and-tdd",' '    "8x": "testing-and-tdd",'
mut section-11-group-removed $AL '    "11": "anti-bluff-and-evidence",' '    "11x": "anti-bluff-and-evidence",'
# --- R2: reviewed_sha, governed-by note, code-span / label shapes, committed-file checks, census boundaries
CC=scripts/context/canon_census.py
mut reviewed-sha-check-off $BL '            if ov["reviewed_sha"] != sha256_bytes(rule_bytes)[:SHA_LEN]:' '            if False:'
mut reviewed-sha-not-required $BL '                and isinstance(v.get("reviewed_sha"), str) and re.fullmatch(r"[0-9a-f]{%d}" % SHA_LEN, v["reviewed_sha"])
' '
'
mut see-note-not-appended $BL '                text = text + JOIN + see_note(ov["see"])' '                text = text'
mut committed-see-note-unchecked $BL '    return text, "the card has a '"'"'see'"'"' pointer but does not end with its governed-by note"' '    return text, None'
mut committed-shape-check-off $BL '            why = bad_shape(c["text"])
            if why:
                problems.append' '            why = None
            if why:
                problems.append'
mut committed-override-shape-off $BL '            op = override_problem(ctext)
            if op:
                problems.append' '            op = None
            if op:
                problems.append'
mut override-problem-off $BL '            op = override_problem(text)
            if op:
                raise Fatal' '            op = None
            if op:
                raise Fatal'
mut backtick-check-off-in-override $BL '    if t.count("`") % 2:
        return "unbalanced backtick (the card is cut inside a code span)"' '    pass'
mut backtick-check-off-in-shape $BL '    if t.count("`") % 2:
        return "unbalanced backtick (cut inside a code span)"' '    pass'
mut label-only-check-off-in-shape $BL '    if label_only(t):
        return "only bold labels, no rule text"
    stripped' '    stripped'
mut whitespace-not-normalised-in-shape $BL '    t = re.sub(r"\s+", " ", t)     # a line break inside a phrase must not hide it from the patterns below' '    pass'
mut label-expansion-off $BL '    if LABEL_ONLY_RE.match(src[a:b].strip()):
        nxt' '    if False:
        nxt'
mut label-rule-word-exemption-everywhere $BL '    if any(RULE_WORD_RE.search(m.group(0)) for m in BOLD_RUN_RE.finditer(t)):
        return False' '    if True:
        return False'
mut census-c1-id-mismatch-off $CC '        elif got[0] != cid:' '        elif False:'
mut census-c1-underivable-off $CC '        if cid is None:
            problems.append' '        if False:
            problems.append'
mut census-c2-off $CC '        if r["line_start"] not in cen_starts:' '        if False:'
mut census-c3-first-off $CC '        if ordered[0][1]["line_start"] != first:' '        if False:'
mut census-c3-last-off $CC '        if ordered[-1][1]["line_end"] != len(lines)' '        if False and ordered[-1][1]["line_end"] != len(lines)'
mut committed-see-target-unchecked $BL '        elif c.get("see") and not set(c["see"]) <= cids:' '        elif False:'
mut census-c7-limit-off $CC '    if first - 1 > max_preamble:' '    if False:'
mut census-c7-title-off $CC '    if not lines or not lines[0].startswith("# "):' '    if False:'
echo "SUMMARY killed=$killed survived=$survived"
[ "$survived" -eq 0 ]
