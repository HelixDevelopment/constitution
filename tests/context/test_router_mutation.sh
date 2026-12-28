#!/usr/bin/env bash
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic
# test_router_mutation.sh - paired §1.1 mutants of scripts/context/router.py and its tables (context plan WP3).
# Purpose : each mutant is a one-edit copy of the router or of a table; the router suite (test_router.sh, one run per
#           fixture) must FAIL on it. A SURVIVED line is a gap in the suite.
# Usage   : bash tests/context/test_router_mutation.sh      Exit 0 only when the baseline passes and every mutant is killed.
# Env     : MUT_DRY=1 only checks every pattern matches exactly once; MUT_ONLY=glob runs the mutants whose name matches.
# Side-effects: writes only inside a mktemp -d directory it removes; fake HOME; one suite run at a time (~30 s each).
set -uo pipefail
H="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; REAL="$(cd "$H/../.." && pwd)"
T="$(mktemp -d)"; : "${T:?}"; trap 'rm -rf -- "${T:?}"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
killed=0; survived=0
suite() { # router root: a fast front of the cheap checks first (a failure there kills the mutant at once), then the whole suite
  local f
  for f in router_struct.py router_cases.py; do
    if ! ROUTER="$1" ROUTER_ROOT="$2" nice -n 15 python3 -I "$H/$f" > "$T/front.out" 2>&1; then
      { echo "front check $f failed:"; grep -E '^FAIL' "$T/front.out" | head -3; tail -1 "$T/front.out"; } > "$T/suite.out"; return 0; fi
  done
  ROUTER="$1" ROUTER_ROOT="$2" ROUTER_RUNS=1 nice -n 15 bash "$H/test_router.sh" > "$T/suite.out" 2>&1; }
mkroot() { local d="${T:?}/${1:?}"; rm -rf -- "${d:?}"; mkdir -p "$d/config" "$d/scripts/context"; cp -r "$REAL/config/context" "$d/config/context"; ln -s "$REAL/progressive" "$d/progressive"; cp "$REAL/scripts/context/router.py" "$d/scripts/context/router.py"; }
mkroot base
[ -n "${MUT_DRY:-}" ] || suite "$T/base/scripts/context/router.py" "$T/base"
if [ -n "${MUT_DRY:-}" ]; then echo "ok   dry run: patterns only, no suite is run"; elif grep -q ' 0 failed' "$T/suite.out"; then echo "ok   baseline (unmutated copy) passes: $(tail -1 "$T/suite.out")"; else echo "FAIL baseline does not pass"; tail -5 "$T/suite.out"; exit 1; fi
mut() { # name file(relative to root) old new
  local n="${1:?}" f="${2:?}"; mkroot "m_$n"
  python3 -I - "$T/m_$n/$f" "$3" "$4" <<'PY' || { echo "BROKEN   $n (pattern not found exactly once)"; survived=$((survived+1)); return; }
import sys
p,o,n=sys.argv[1:4]; s=open(p,encoding="utf-8").read()
if s.count(o)!=1: sys.exit(3)
open(p,"w",encoding="utf-8").write(s.replace(o,n))
PY
  if [ -n "${MUT_DRY:-}" ]; then echo "FOUND    $n"; rm -rf -- "${T:?}/m_${n:?}"; return; fi
  if [ -n "${MUT_ONLY:-}" ]; then local hit=0 g; for g in $MUT_ONLY; do [[ "$n" == $g ]] && hit=1; done
    [ "$hit" = 1 ] || { rm -rf -- "${T:?}/m_${n:?}"; return; }; fi
  suite "$T/m_$n/scripts/context/router.py" "$T/m_$n"
  if grep -q ' 0 failed' "$T/suite.out"; then echo "SURVIVED $n"; survived=$((survived+1)); else echo "KILLED   $n ($(tail -1 "$T/suite.out"))"; killed=$((killed+1)); fi
  rm -rf -- "${T:?}/m_${n:?}"
}
R=scripts/context/router.py
mut drop-push-row config/context/action_classes.json '"name": "push",' '"name": "push-x",'
mut unresolved-as-empty "$R" '        if not confident and not fallback:' '        if False:'
mut budget-drops-must "$R" '    out["must"] = must
' '    out["must"] = must[:1]
'
mut ignore-path-input "$R" '                    cls_names += classes_for_path(classes, pv)' '                    pass'
mut declaration-removes "$R" '            cls_names.append(n)
            reasons.append("declare:class:%s" % n)' '            cls_names[:] = [n]
            reasons.append("declare:class:%s" % n)'
mut no-nfkc "$R" 't = unicodedata.normalize("NFKC", text)' 't = text'
mut no-truncate "$R" 'if len(prompt) > d["budgets"]["max_prompt_chars"]:' 'if False:'
mut never-blocked "$R" '            out["blocked"] = True
            out["blocked_reason"] = "unparseable command holds a high-risk token"' '            out["blocked_reason"] = "x"'
mut fallback-never-set "$R" 'out["fallback"] = "bounded"
        out["layers"] = ["L1"]' 'out["fallback"] = None
        out["layers"] = ["L1"]'
mut substring-match "$R" 'r = re.compile(r"(?<!\w)" + body + suffix + r"(?!\w)")' 'r = re.compile(body + suffix)'
mut window-inverted "$R" 'if isinstance(window, int) and window >= t["min_window"]:' 'if isinstance(window, int) and window <= t["min_window"]:'
mut logs-prompt-text "$R" '        rec["subject_chars"] = len(subject)' '        rec["subject_chars"] = len(subject); rec["text"] = subject'
mut enforce-accepted "$R" 'choices=["shadow"]' 'choices=["shadow", "enforce"]'
mut timestamp-in-output "$R" '"window": window})
    text = dumps(out)' '"window": window, "ts": datetime.datetime.now().isoformat()})
    text = dumps(out)'
mut data-check-skips-must-limit "$R" 'if len(c["must"]) > lim["max_must"]:' 'if False:'
mut class-order-by-name "$R" 'out["action_class"] = cls_names[0] if cls_names else "none"' 'out["action_class"] = sorted(cls_names)[0] if cls_names else "none"'
mut should-not-excluding-must "$R" 'should = [i for i in should if i not in must]' 'should = list(should)'
# --- round 2: the twelve reviewer mutants (R1-R12) adapted to the rewritten classifier, plus mutants of the new work
AC=config/context/action_classes.json
mut R1-no-substitution-inspection "$R" '    res, i, n, sq, dq = [], 0, len(cmd), False, False
    while i < n:' '    return [], False
    res, i, n, sq, dq = [], 0, len(cmd), False, False
    while i < n:'
mut R2-indirect-never-flagged "$R" '        if indirect:
            out["unresolved"].append("command:indirect")' '        if False:
            out["unresolved"].append("command:indirect")'
mut R3-credential-path-commands-off "$R" ' or any(r.search(s) for r in c["_pcmd"])' ''
mut R4-budget-not-enforced "$R" 'if used + size > tier["budget_chars"]:' 'if False:'
mut R5-pending-dropped "$R" 'out["should"], out["pending"] = keep, pending' 'out["should"], out["pending"] = keep, []'
mut R6a-find-delete-row-gone "$AC" '"^find\\s.*(?:\\s-delete' '"^findx\\s.*(?:\\s-delete'
mut R6b-rsync-delete-row-gone "$AC" '"^rsync\\s.*--delete"' '"^rsyncx\\s.*--delete"'
mut R7-gh-release-row-gone "$AC" '"^gh\\s+release\\s+(?:create|upload|edit|delete)"' '"^gh\\s+releasex\\s+(?:create|upload|edit|delete)"'
mut R8-failclosed-loses-plain-verbs "$R" '    r"(?<![\w.-])(?:rm|shred|unlink|chmod|chown|chgrp|truncate|dd|wipefs|mkfs\S{0,20})(?![\w-])",' '    r"(?<![\w.-])(?:zzzz)(?![\w-])",'
mut R9-wrappers-not-stripped "$R" '        elif b in PREFIX_ARGS:' '        elif False:'
mut R10-declared-unknown-id-silent "$R" '            out["unresolved"].append(tag("declare:unknown-id", i))' '            pass'
mut R11-non-latin-check-off "$R" '        elif non_latin(text):' '        elif False:'
mut R12-catalog-hash-constant "$R" 'd["catalog_sha256"] = hashlib.sha256(raw).hexdigest()' 'd["catalog_sha256"] = "0"'
mut ids-cap-not-enforced "$R" 'omitted = max(0, len(keep) + len(pending) - room)' 'omitted = 0'
mut risk-unclassified-silent "$R" '        if RISK_NARROW.search(seg[:RISK_SCAN_CHARS]):' '        if False:'
mut failclosed-escapes-not-read "$R" 'texts.append(re.sub(r"\\(?:[ntr]|u000[9aAdD])", " ", payload_text[:RISK_SCAN_CHARS + 1]))' 'texts.append(payload_text[:RISK_SCAN_CHARS + 1])'
mut failclosed-event-not-logged "$R" '"failed_closed": "error" in out,' '"failed_closed": False,'
mut salt-file-world-readable "$R" 'os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)' 'os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o644)'
mut log-file-world-readable "$R" 'os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)' 'os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o644)'
mut log-hash-unsalted "$R" 'hashlib.sha256(subject_salt(path) + subject.encode("utf-8", "replace"))' 'hashlib.sha256(subject.encode("utf-8", "replace"))'
# (empty-class-table-accepted was tried and survives: the required-classes check rejects an empty table independently, so the empty check is redundant, not load-bearing)
mut command-not-capped "$R" '    if len(cmd) > cap:' '    if False:'
# --- round 3: the fourteen reviewer mutants of round 2 (O1-O14, the surviving ones as adapted) and mutants of the round-3 work
mut O2-truncation-not-flagged "$R" '        out["unresolved"].append("command:truncated")' '        pass'
mut O4-internal-error-not-failclosed "$R" '    except Exception as exc:        # any defect' '    except KeyboardInterrupt as exc:        # any defect'
mut O5-only-first-substitution "$R" '        for _, _, inner in spans:
            if inner.strip():
                try:
                    o, i2 = analyse(inner, depth + 1)' '        for _, _, inner in spans[:1]:
            if inner.strip():
                try:
                    o, i2 = analyse(inner, depth + 1)'
mut O5b-span-ceiling-silent "$R" '        if len(res) >= 64:
            return res, True' '        if len(res) >= 64:
            return res, False'
mut O9-gh-api-release-off "$AC" '"^gh\\s+api\\s.*/releases(?=\\s|/|$|\\?)",' ''
mut O10-confidence-threshold "$R" 'CONFIDENT_SCORE = 3 ' 'CONFIDENT_SCORE = 1 '
mut O11-depth-limit-off "$R" '    if depth > MAX_DEPTH:' '    if depth > 99:'
mut G1-double-quote-hides-subst "$R" "        elif ch == \"'\" and not dq:" "        elif ch == \"'\":"
mut G2-risk-check-skipped-when-class-found "$R" '        cls_names += found
        if found:
            continue' '        cls_names += found
        if cls_names:
            continue'
mut G4-too-long-not-risky "$R" '    if len(t) > RISK_SCAN_CHARS:
        return True' '    if len(t) > RISK_SCAN_CHARS:
        return False'
mut G4b-failclosed-ignores-segments "$R" '    return any(x in SENTINELS or BUILTIN_HIGH_RISK.search(x) or (READERS.match(x) and not reader_pure(x)) for x in segs)' '    return False'
# (G5-quadratic-rm-flags was tried and survives: at the 20,000-character ceiling the quadratic form still finishes in well under a second here, so the time bound alone does not separate it; the flag regexes are kept linear by review)
mut G6-salt-not-atomic "$R" '            os.link(tmp, sp)' '            os.replace(tmp, sp)'
mut G7-find-name-flagged "$R" '(?:delete|exec|execdir|ok|okdir)\b",' '(?:delete|exec|execdir|ok|okdir|name)\b",'
# (G7b: a mutant of the narrow git tag alternative is equivalent: the table row for tag classifies the command, the broad set covers the fail-closed path)
# --- round 4: the reviewer mutants of round 3 (O1, O3, O6, O7, O12-O14, P1-P22), adopted
mut O1-newline-not-a-separator "$R" '                out.append(" ; ")' '                out.append(" ")'
mut O3-unparseable-classes-dropped "$R" '        cls_names += classes_for_segments(classes, [x for x in segs if x not in SENTINELS])
        if cls_names or risky:' '        if cls_names or risky:'
mut O6-ssh-remote-not-analysed "$R" '        elif v == "ssh":' '        elif v == "sshx":'
mut O7-git-c-takes-no-arg "$R" 'GIT_ARG = {"-c", ' 'GIT_ARG = {'
mut O12-unclassified-tool-silent "$R" '            out["unresolved"].append("tool:unclassified")
            fallback = True' '            pass'
# NOTE multi-edit: O13 fail-closed loses governance
mut O14-regexp-chmod-chown-row-removed "$AC" '    "^(?:chmod|chown|chgrp)' '    "^(?:chmodx)'
mut P1-verb-by-substitution-not-indirect "$R" 'if v.startswith(SUBST) or v[:1] in "$`":' 'if v[:1] in "$`":'
mut P2-variable-verb-not-indirect "$R" 'if v.startswith(SUBST) or v[:1] in "$`":' 'if v.startswith(SUBST):'
mut P3-assignment-values-not-scanned "$R" '        out += [x for x in vals if RISK_NARROW.search(x[:RISK_SCAN_CHARS])]' '        pass'
mut P4-sh-c-trailing-args-dropped "$R" '                if rest:            # `bash' '                if False:            # `bash'
# (P5 survives in round 5 and is recorded EQUIVALENT: `emit_dropped(out, opts)` now also emits the text of every git global option, so the alias text stays scanned through that path; the alias branch is a redundant second route.)
# (not run) mut P5-alias-text-not-kept "$R" '            if any(x.startswith("alias.") for x in toks[1:k]):' '            if False:'
mut P7-mask-substitutions-off "$R" 'split_segments(mask_substitutions(cmd, spans))' 'split_segments(cmd)'
mut P8-narrow-rsync-row-gone "$R" '    r"(?<![\w.-])rsync\b",
' ''
mut P9-narrow-podman-push-row-gone "$R" '(?:podman|docker|buildah|skopeo|crane)' '(?:zzzz)'
mut P10-narrow-make-deploy-row-gone "$R" 'make(?:\s+\S{1,100}){0,6}?' 'makezz(?:\s+\S{1,100}){0,6}?'
mut P11-narrow-interpreter-row-gone "$R" '(?:shutil\.rmtree|rmtree|os\.' '(?:zzzz|os\.zz'
mut P13-narrow-IFS-row-gone "$R" '    r"\$\{?IFS\b",
' ''
mut P14-NFKC-cut-removed "$R" '        if len(text) > d["budgets"]["max_prompt_chars"]:         # NFKC' '        if False:         # NFKC'
mut P16-strings-of-content-not-skipped "$R" 'def strings_of(obj, skip=("content",)' 'def strings_of(obj, skip=()'
mut P17-dq-state-never-set "$R" '            dq = not dq' '            dq = False'
mut P18-short-salt-accepted "$R" 'return salt if len(salt) >= 16 else None' 'return salt'
mut P20-narrow-deploy-script-row-gone "$R" '    r"(?:^|[;&|(\n])[ \t]{0,20}(?:\./)?(?:\S{0,200}/)?(?:deploy|flash|release|push_all_upstreams|commit-push-all)\S*",
' ''
# (P21: a mutant of the `cd scripts/gates` row is equivalent: GATES_SRC matches the same text, so the row was removed)
mut P22-fail-closed-exception-not-risky-kept-lenient-dropped "$R" '        segs = lenient_segments(t)[0]
    except Exception' '        segs = []
    except Exception'
mut unreadable-catalog-allows-delete "$R" '    if event == "PreToolUse" and payload_text:
        texts, cut = risk_texts(payload_text)' '    if False and payload_text:
        texts, cut = risk_texts(payload_text)'
mut O8-credentials-path-off "$R" 'CRED_SRC2 = ("(?i:/credentials(?![\\w-])|credentials' 'CRED_SRC2 = ("(?i:/credentialsx(?![\\w-])|credentials'
mut G3-echo-pipe-exempt "$R" '        elif ch in "|&;<>()`#\\{}$":
            return False' '        elif ch in "&;<>()`#\\{}$":
            return False'
mut P6-bash-s-not-a-sink "$R" '            if not toks or sflag or toks[0] == "-"' '            if not toks or toks[0] == "-"'
mut P12-narrow-gh-row-gone "$R" '(?:pr\s+merge|release|api|repo\s+(?:delete' '(?:pr\s+merge|release|apix|repo\s+(?:delete'
mut P15-ssh-dir-boundary-weakened "$R" 'SSH_SRC = "(?i:" + _BEF + r"\.(?:ssh|aws|kube|gnupg|azure)' 'SSH_SRC = "(?i:" + _BEF + r"\.(?:ssh|aws|kube|gnupg)'
mut P19-echo-exemption-widened "$R" 'if not re.match(r"(?:echo|printf)(?=\s|$)", s)' 'if not re.match(r"(?:echo|printf|cat|watch)(?=\s|$)", s)'
# --- round 4: mutants of the default-deny work itself
mut N1-print-newline-allowed "$R" ' or "\n" in s or "\r" in s:' ':'
mut N2-comments-not-cut "$R" '        elif ch == "#" and (i == 0 or cmd[i - 1] in " \t\n;&|("):
            j = cmd.find("\n", i)
            j = n if j < 0 else j
            comments.append' '        elif False:
            j = cmd.find("\n", i)
            j = n if j < 0 else j
            comments.append'
mut N3-comments-trusted-inert "$R" '    out = ["# " + c for c in comments if c.strip()]' '    out = []'
mut N4-ansi-c-not-decoded "$R" '        elif ch == "$" and cmd.startswith("$'"'"'", i):
            j = i + 2
            while j < n and cmd[j] != "'"'"'":
                j += 2 if cmd[j] == "\\" else 1
            body = ' '        elif False:
            j = i + 2
            while j < n and cmd[j] != "'"'"'":
                j += 2 if cmd[j] == "\\" else 1
            body = '
mut N5-reader-exempt-with-redirect "$R" ' and not REDIRECT.search(seg)):' '):'
mut N6-cut-scan-not-blocking "$R" '        if cut:
            out["blocked"] = True' '        if False:
            out["blocked"] = True'
mut N7-cut-not-reported "$R" '    return texts, bool(stack)' '    return texts, False'
mut N8-should-complete-true "$R" '"catalog_sha256": "", "ids_omitted": 0, "should_complete": False}' '"catalog_sha256": "", "ids_omitted": 0, "should_complete": True}'
mut N9-sink-not-flagged "$R" '        out["unresolved"].append("command:shell-reads-stdin")' '        pass'
# (N10 survives in round 5 and is recorded EQUIVALENT: with the redirect tokens left in the interpreter arguments, the full command text, redirect target included, is still emitted as one string and classed, so `removed` is a redundant second route.)
# (not run) mut N10-redirects-kept-as-args "$R" '            rest = strip_redirs(toks[1:], removed)' '            rest = toks[1:]'
mut N11-analyser-defect-not-risky "$R" '        return True              # a defect of the analyser is never read as "not risky"' '        return False'
mut N12-credential-boundary-case-sensitive "$R" 'CRED_SRC = ("(?i:" + _BEF' 'CRED_SRC = ("(?:" + _BEF'
mut N13-shared-boundary-not-checked "$R" '        if want and c.get("path_commands", [])[:len(want)] != want:' '        if False:'
# --- round 5 (structural replacement): the six surviving reviewer mutants of round 4 (Q2, Q3, Q4, Q6, Q12, Q20) and mutants of the new work
mut Q2-runner-shell-lookup-off "$R" '        elif v in RUNNERS and any(x in SHELLS or x in INTERPS or norm_prog(x) in INTERPS for x in toks[1:]):' '        elif False:'
mut Q3-at-not-a-sink "$R" 'SINKVERBS = frozenset(("at", "batch"))' 'SINKVERBS = frozenset(("batch",))'
mut Q4-bare-ssh-not-a-sink "$R" '            return out + [SINK], ind          # no remote command: ssh passes its stdin to a remote shell' '            return out, ind'
mut Q6-dev-stdin-not-a-sink "$R" ' or toks[0].startswith(("/dev/", "/proc/", SUBST)):' ':'
mut Q12-remote-set-url-row-gone "$R" '|remote\s+(?:remove|rm|set-url)' '|remote\s+(?:remove|rm)'
mut Q20-ln-patch-gates-row-gone "$AC" '|truncate|rm|chmod|chown|ln|patch|dd|rsync|' '|truncate|rm|chmod|chown|dd|rsync|'
mut S1-heredocs-not-extracted "$R" '    cmd, docs = extract_heredocs(cmd)
    cmd, comments = preprocess(cmd)' '    docs = []
    cmd, comments = preprocess(cmd)'
mut S2-heredoc-body-not-analysed-for-shell "$R" '    if vn in SHELLS or vn in INTERPS or v in RUNNERS or not toks or (data and sink):' '    if False:'
mut S3-heredoc-unknown-receiver-risk-silent "$R" '    if vn not in SHELLS and risky:
        out.append(body[:RISK_SCAN_CHARS])
        ind = True' '    if False:
        ind = True'
mut S4-unquoted-heredoc-substitution-ignored "$R" '    if not quoted:
        spans, cut = substitution_spans(body)' '    if False:
        spans, cut = substitution_spans(body)'
mut S5-redirect-targets-not-recorded "$R" '            emit_dropped(out, removed)          # `bash gen.sh > CLAUDE.md`: the redirect target is scanned' '            pass'
mut S6-dropped-wrapper-text-not-scanned "$R" '    txt = " ".join(x for x in dr if x != OPTCODE).strip()
    if txt:
        out.append(txt)' '    pass'
mut S7-optcode-not-flagged "$R" '        out["unresolved"].append("command:option-runs-code")' '        pass'
mut S8-git-c-any-value-safe "$R" '                if x == "-c" and j + 1 < len(opts) and not GIT_C_SAFE.match(opts[j + 1]):' '                if False:'
mut S9-ssh-proxycommand-not-code "$R" '            if c in codeletters or (c == "o" and SSH_O_CODE.search(val)):' '            if c in codeletters:'
mut S10-env-split-string-not-code "$R" 'elif b == "env" and re.match(r"-[A-Za-z]*S|--split-string", o):' 'elif False:'
mut S11-reader-sort-output-pure "$R" '    if w[0] in ("sort", "tree", "less") and any(re.fullmatch(r"-[A-Za-z]*[oO]\S*", x) for x in w[1:]):
        return False' '    if False:
        return False'
mut S12-reader-code-option-pure "$R" '    return not any(long_opt_is(x, READER_CODE_LONG) for x in w[1:])' '    return True'
mut S13-sed-any-script-pure "$R" '        if any(x != "-n" for x in opts) or not pos or not SED_SCRIPT.fullmatch(pos[0]):' '        if False:'
mut S14-git-grep-O-pure "$R" '    if w[0] == "git" and any(x.startswith("-O") for x in w[1:]):
        return False' '    if False:
        return False'
mut S15-impure-reader-not-flagged "$R" '            out["unresolved"].append("command:reader-runs-code")' '            pass'
mut S16-heredoc-herestring-shell-not-sink "$R" '                if re.search(r"[$`]|" + SUBST, w):
                    o, ii = o + [SINK], True' '                if False:
                    pass'
mut S17-interpreter-stdin-not-sink "$R" '    r["stdin"] = (r["script"] in (None, "-")) and not r["code"] and not r["info"]' '    r["stdin"] = False'
mut S18-sudo-shell-not-sink "$R" '            return out + [SINK], ind          # `sudo -s`: a root shell that runs what is piped to it' '            return out, ind'
mut S19-rcfile-not-code "$R" '    if OPTCODE in dr or any(x.startswith(("--rcfile", "--init-file")) for x in dr):' '    if OPTCODE in dr:'
mut S20-path-tool-skips-shared-boundary "$R" '                    cls_names += classes_for_segments(classes, [pv])      # the shared' '                    pass      # the shared'
mut S21-search-tool-path-unchecked "$R" '        if tool in ("Grep", "Glob"):' '        if False:'
mut S22-failclosed-ignores-sentinels "$R" 'return any(x in SENTINELS or BUILTIN_HIGH_RISK.search(x) or' 'return any(BUILTIN_HIGH_RISK.search(x) or'
mut S23-failclosed-ignores-impure-reader "$R" ' or (READERS.match(x) and not reader_pure(x)) for x in segs)' ' for x in segs)'
mut S24-path-normalisation-off "$R" '    segs = [" ".join(norm_word(w) for w in x.split(" ")) for x in segs if x not in SENTINELS]' '    segs = [x for x in segs if x not in SENTINELS]'
mut S25-ansi-c-escape-heredoc-unhandled "$R" '                j += 2 if cmd[j] == "\\" else 1
            out.append(cmd[i:j + 1])' '                j += 1
            out.append(cmd[i:j + 1])'
mut S26-data-heredoc-receiver-list-empty "$R" 'DATA_RECEIVERS = frozenset("cat tee' 'DATA_RECEIVERS = frozenset("zzcat zztee'
mut S27-heredoc-without-body-accepted "$R" '    if pend:
        raise ValueError("heredoc without body")' '    if False:
        raise ValueError("heredoc without body")'
# round 2 (PR 152 review): the reviewer's four surviving mutants (R2-O2, R2-O6, R2-O7, R2-O8) and one mutant per new class-level rule
mut R2-O2-ssh-o-list-short "$R" 'SSH_O_CODE = re.compile(r"(?i)(?:command|proxyjump|proxyusefdpass|include|match|exec|permitlocal|knownhosts|\$|`)")' 'SSH_O_CODE = re.compile(r"(?i)(?:command|proxyusefdpass|exec|permitlocal|knownhosts|\$|`)")'
mut R2-O6-perl-data-receiver "$R" 'DATA_RECEIVERS = frozenset("cat tee' 'DATA_RECEIVERS = frozenset("perl cat tee'
# (R2-O7 is recorded EQUIVALENT in round 2: `--textconv` is in both READER_CODE_LONG and GIT_SUB_CODE, so removing it from the reader list alone leaves `git log --textconv` flagged through the git sub-option route; the cases `O7 git log/diff --textconv` in router_struct.py keep the behaviour covered.)
# (not run) mut R2-O7-textconv-not-code "$R" 'READER_CODE_LONG = ("output", "compress-program", "pre", "pre-glob", "ext-diff", "textconv", ' 'READER_CODE_LONG = ("output", "compress-program", "pre", "pre-glob", "ext-diff", '
mut R2-O8-sed-w-is-print "$R" 'SED_SCRIPT = re.compile(r"[0-9$,;!pPqQ=dl+~]+|' 'SED_SCRIPT = re.compile(r"[0-9$,;!pPqQ=dlw+~ \w/.-]+|'
mut R2-option-prefix-off "$R" '    return bool(nm) and any(c.startswith(nm) for c in names)' '    return bool(nm) and any(c == nm for c in names)'
mut R2-lead-redirect-kept "$R" '            toks, lr = lead_redirs(toks)
            if not lr:' '            lr = []
            if not lr:'
# (R2-glued-operator-swallows is recorded EQUIVALENT in round 2: the single-character SEPARATORS branch yields the same pieces for `&&`, `||` and `|&`, because an empty current segment is never appended twice.)
# (not run) mut R2-glued-operator-swallows "$R" '        if t.startswith(("&&", "||", "|&"), i):
#             out.append(("sep", None))' '        if False:
#             out.append(("sep", None))'
mut R2-gate-tail-exempt "$R" '            tail = seg[gm.end():]
            if tail.strip():' '            tail = ""
            if tail.strip():'
mut R2-code-env-ignored "$R" 'if m and CODE_ENV.fullmatch(m.group(1)) and not SAFE_ENV_VAL' 'if False and not SAFE_ENV_VAL'
mut R2-source-process-subst-not-sink "$R" '            if len(toks) < 2 or toks[1] == "-" or toks[1].startswith(("/dev/", "/proc/", SUBST)):' '            if False:'
mut R2-glob-wildcard-name-off "$R" '        if re.search(r"[*?\[]", base) and len(re.sub(r"[*?\[\]]", "", base)) >= 2:' '        if False:'
mut R2-glob-brace-off "$R" '    for x in brace_expand(g):' '    for x in [g]:'
mut R2-edit-path-raw-only "$R" '                for pv in dict.fromkeys([path, norm_path(path)]):' '                for pv in [path]:'
mut R2-norm-prog-off "$R" '    vn = norm_prog(v)' '    vn = v'
mut R2-heredoc-sink-pipe-off "$R" '    if re.search(r"\|", rest) or rest.rstrip().endswith("\\"):
        return True' '    if False:
        return True'
# round 3 (T1-T4): the group/exec/file-run sinks, the interpreter option table, the gate-script tail, the extra stdin readers
mut R3-unseen-group-sink-off "$R" '    if unseen and (w0 in DATA_RECEIVERS or not w):
        return True' '    if False:
        return True'
mut R3-prose-file-run-off "$R" '    return any(t and not t.startswith("/dev/") and code.count(t) >= 2 and RUNS_FILE.search(code) for t in clean)' '    return False'
mut R3-prose-target-json-yaml "$R" 'if any(not PROSE_TARGET.fullmatch(t) for t in clean):' 'if False:'
mut R3-subst-exec-redirect-ignored "$R" '    if re.search(r"\bexec[ \t]+\d*(?:>>?|&>)", cmd):
        return False' '    if False:
        return False'
mut R3-subst-redirect-to-file-ignored "$R" '        if not t.startswith("&") and not PROSE_TARGET.fullmatch(t):
            return False' '        if False:
            return False'
mut R3-interp-unknown-option-silent "$R" '                if sc["unknown"]:
                    out.append(OPTCODE)' '                if False:
                    out.append(OPTCODE)'
mut R3-interp-dyn-script-silent "$R" '(rest[k].startswith(SUBST) or re.match(r"[$`]", rest[k])):' '(rest[k].startswith(SUBST)):'
mut R3-gate-tail-not-analysed "$R" '                    to, ti = analyse(tail.strip(), 1)' '                    to, ti = [], False'
mut R3-gate-tail-sink-ignored "$R" '                    if mark in to:
                        out["unresolved"].append(why)' '                    if False:
                        out["unresolved"].append(why)'
mut R3-nested-quote-group-off "$R" '    if cmd.startswith("$(", i):
        return skip_paren(cmd, i + 2)' '    if cmd.startswith("$(", i):
        return None'
mut R3-stdin-repl-silent "$R" '        elif v in STDIN_REPL:
            return out + [SINK], ind' '        elif False:
            return out + [SINK], ind'
mut R3-source-variable-silent "$R" '            if re.match(r"[$`]", toks[1]):
                out.append(OPTCODE)' '            if False:
                out.append(OPTCODE)'
mut R3-runner-interactive-silent "$R" '        elif v in ("docker", "podman", "kubectl") and any(' '        elif False and any('
mut R3-ruby-fileutils-delete-off "$R" 'FileUtils\.(?:rm|remove)\w{0,10}|' ''
printf '\n%s killed, %s survived\n' "$killed" "$survived"; [ "$survived" -eq 0 ]
