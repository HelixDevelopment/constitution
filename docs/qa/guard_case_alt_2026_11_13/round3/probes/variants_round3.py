"""mutants3.py - round-3 mutants of the fixed guard: the reviewer's RV01-RV13 (round 2, RV09 re-anchored to the
round-3 line) and the fixer's own R3M01-R3M55 (one per load-bearing decision of the round-3 rule; R3M49-R3M55 for PE-20 /
PE-21, the fix10 guard).

Usage: python3 -I mutants3.py SRC OUTDIR   -> writes OUTDIR/<id>.py; every anchor must match exactly once.
Prints one line per mutant: id <TAB> description.
"""
import os
import sys

RV = [
    ("RV01", "_AltTrack.ok drops the last-event check",
     '                and self.events[self.k - 1] == ("sep", pos, "|"))', "                )"),
    ("RV02", "_alt_body ignores the unproven-twin (bad) set",
     ' or body not in _ALTCTX["good"] or body in _ALTCTX["bad"]:', ' or body not in _ALTCTX["good"]:'),
    ("RV03", "_alt_root puts every proven definition in the good set",
     "(good if start < lim else bad).add(text[b:e])", "(good if True else bad).add(text[b:e])"),
    ("RV04", "_alt_risky_name: only BASH* names",
     '    return name.startswith("BASH") or name in (', '    return name.startswith("BASH") or False and name in ('),
    ("RV05", "_ALT_DENY loses source and .",
     '_ALT_DENY = frozenset(("alias", "unalias", "eval", "source", ".", "shopt", "enable", "builtin", "fc"))',
     '_ALT_DENY = frozenset(("alias", "unalias", "eval", "shopt", "enable", "builtin", "fc"))'),
    ("RV06", "run loop: the fallback pipe reading (h_pipe) no longer puts the cwd back",
     '        in_pipe = (h_pipe or (arm and _ALT_ARM["restore"])', '        in_pipe = ((arm and _ALT_ARM["restore"])'),
    ("RV07", "second reading drops the hook payload cwd",
     "analyse(t, State(t, findings=extra, markers=[], cwd=start_cwd))", "analyse(t, State(t, findings=extra, markers=[], cwd=None))"),
    ("RV08", "the arm body after the last pattern is handled with a pipe separator",
     "        return (m.group(1) if m.group(1).strip() else None), sep, False",
     '        return (m.group(1) if m.group(1).strip() else None), "|", False'),
    ("RV09", "a further reading is requested only when the arm body starts with cd (re-anchored)",
     "        if (arm or maybe_arm) and st.cwd != cwd_before:",
     '        if (arm or maybe_arm) and st.cwd != cwd_before and h_text.lstrip().startswith("cd "):'),
    ("RV10", "clause terminators reduced to ;;",
     '_CASE_TERMINATORS = (";;", ";&", ";;&")', '_CASE_TERMINATORS = (";;",)'),
    ("RV11", "_alt_statement: the head before the first pattern need not end in `in`",
     'and (not head.strip() or head.split()[-1] == "in"):', "and (not head.strip() or True):"),
    ("RV12", "_alt_root risk-text check is case-sensitive",
     "    low = raw.lower()", "    low = raw"),
    ("RV13", "function bodies called at depth <= 1 get labels",
     "                ch.alt_body = depth == 0", "                ch.alt_body = depth <= 1"),
]
OWN = [
    ("R3M01", "enclosing(): a compound fed by a pipe need not be the first one its statement opens (lead dropped)",
     '            if f[3] and f[6] in ("|", "|&"):', '            if f[6] in ("|", "|&"):'),
    ("R3M02", "stdin_of(): a closer redirection no longer beats a pipe into the compound",
     "                if f[1] == k and f[3] and f[5] is not None:", "                if False and f[5] is not None:"),
    ("R3M03", "stdin_of(): a function body defined in a pipeline stage reads the pipe",
     "                if f[1] == k and f[4]:", "                if False and f[4]:"),
    ("R3M04", "_handle(): a $( ), backtick or <( ) body no longer reads the statement's input",
     "            else:\n                ch.stdin = pin\n            analyse(inner, ch, depth)",
     "            else:\n                ch.stdin = None\n            analyse(inner, ch, depth)"),
    ("R3M05", "_handle(): a >( ) body always reads unknown input (writer_desc dropped)",
     "                    wdesc = writer_desc(seg_text, pin)", "                    wdesc = (None,)"),
    ("R3M06", "main loop: no unlabelled possible arm (maybe_arm always False)",
     '        maybe_arm = (sep == "|" and', '        maybe_arm = False and (sep == "|" and'),
    ("R3M07", "_input_redir(): <&0 is read as another descriptor",
     "                continue  # `<&0`: standard input stays what it was", "                pass"),
    ("R3M08", "_input_redir(): the FIRST input redirection wins",
     "    for m in _REDIR_IN_RE.finditer(blank):", "    for m in list(_REDIR_IN_RE.finditer(blank))[:1]:"),
    ("R3M09", "words: a process substitution leaks its body into the words (psub_words dropped)",
     "    s = psub_words(subst_placeholders(s))", "    s = subst_placeholders(s)"),
    ("R3M10", "main loop: no cut before a closer with an input redirection",
     "        if h_text is not None and cuts is not None and cuts[seg_i] is not None and h_text == seg_text:",
     "        if False:"),
    ("R3M11", "segment(): a heredoc no longer reaches the statements of a compound in a later pipeline stage",
     "        if k > k0 + 1:", "        if False:"),
    ("R3M12", "heredoc post-pass: only the owner's function is checked, not a later stage's",
     "        for fh in [head] + stage_heads:", "        for fh in [head]:"),
    ("R3M13", "_hiding_head(): the case header and pattern are not skipped (raw split)",
     "    toks = clean_segment(stmt).split()", "    toks = stmt.split()"),
    ("R3M14", "CASE_RE: a pattern starting with `(` is not stripped",
     'CASE_RE = re.compile(r"^\\s*case\\b.*?\\bin\\b\\s+\\(?[^\\s()]*\\)\\s*")',
     'CASE_RE = re.compile(r"^\\s*case\\b.*?\\bin\\b\\s+[^\\s()]*\\)\\s*")'),
    ("R3M15", "_stdin_frames(): `(a|` at a clause start is read as a subshell",
     "                i = len(toks)  # `(a|`: a pattern list that a bar continues, never a subshell", "                pass"),
    ("R3M16", "_input_redir(): <&N reads as a file (nothing readable) instead of an unknown descriptor",
     '            last = ("file",) if arg.startswith("-") else ("fd",)', '            last = ("file",)'),
    ("R3M17", "function call: the body does not read the call's input",
     "                ch.stdin = pin if pin is not None or not herestrings(seg_text) else", "                ch.stdin = None if True else"),
    ("R3M18", "eval: the string does not read the statement's input",
     '            run_string(" ".join(w[1:]), env, adopt=True, stdin=pin)', '            run_string(" ".join(w[1:]), env, adopt=True, stdin=None)'),
    ("R3M19", "sh -c: the string does not read the statement's input",
     'if a != "--"] or None, stdin=pin)', 'if a != "--"] or None, stdin=None)'),
    ("R3M20", "enclosing(): a text does not inherit its caller's input",
     "        return st.stdin  # the input of the function call / eval / sh -c / $( ) this text runs in",
     "        return None"),
    ("R3M21", "stdin_of(): a statement without its own pipe never reads the compound's input",
     "            return got if got else None\n        return enclosing(chain)",
     "            return got if got else None\n        return None"),
    ("R3M22", "_stdin_frames(): an array `a=(x) <<< S` is cut as a subshell",
     "and (frames[fid][1] < k or frames[fid][7])):", "and (frames[fid][1] < k)):"),
    ("R3M23", "run(): no all-kept / all-put-back readings when both kinds of arm moved the cwd",
     '            if _ALT_ARM["moved"] and _ALT_ARM["mmoved"]:', "            if False:"),
    ("R3M24", "main loop: a possible arm's move is recorded as a labelled arm's",
     '_ALT_ARM["mmoved" if maybe_arm else "moved"] = True', '_ALT_ARM["moved"] = True'),
    ("R3M25", "main loop: a possible arm follows the labelled arms' orientation",
     '(maybe_arm and _ALT_ARM["mrestore"])', '(maybe_arm and _ALT_ARM["restore"])'),
    ("R3M26", "_stdin_frames(): a clause's pattern is not skipped",
     "            j = _skip_case_pattern(toks, 0)  # a clause starts", "            j = None and _skip_case_pattern(toks, 0)  # a clause starts"),
    ("R3M27", "writer_desc(): tee / cat no longer pass their piped input into a >( ) body (re-anchored after PE-15)",
     "            if pin is not None:\n                return pin\n", "            if False:\n                return pin\n"),
    ("R3M28", "enclosing(): a pipe into the compound is not followed (only closer redirections)",
     "                return (src_at.get(f[1]),)  # `P | { ...; }`", "                return None  # `P | { ...; }`"),
    # added with the paren-pattern compound fix (inventory v2 cells *.clP_brace, probes B43-B49, N21)
    ("R3M29", "enclosing(): a compound opened after an unlabelled pattern bar is read as fed by that bar",
     "                if f[1] in armbar:", "                if False:"),
    ("R3M30", "main loop: maybe_arm looks at the innermost compound including those the statement opens",
     "        outer = [fid for fid in enc[seg_i] if frames[fid][1] < seg_i] if enc else []",
     "        outer = list(enc[seg_i]) if enc else []"),
    ("R3M31", "main loop: armbar is never filled", "            armbar.add(seg_i)", "            pass"),
    ("R3M32", "enclosing(): after a pattern bar only the text's own input is read, not the outer compounds",
     "                    got = enclosing(chain[:i])", "                    got = st.stdin"),
    # added with the producer-side fix (inventory cells prod.*, probes B50-B60, N23-N25: PE-13, PE-14)
    ("R3M33", "producer cat: a here-string is read as a heredoc again (the PE-13 miss)",
     '            if own is not None and own[0] == "here":\n                ops',
     '            if False:\n                ops'),
    ("R3M34", "producer cat: a file operand no longer makes the output unknown",
     '                return here_desc(own[1]) if all(x == "-" for x in ops) else ("other", None)',
     "                return here_desc(own[1])"),
    ("R3M35", "producer cat: a later file / <( ) / <&N after a heredoc is read as the heredoc",
     '            if own is not None and own[0] != "heredoc":\n                return ("other", None)',
     '            if False:\n                return ("other", None)'),
    ("R3M36", "_REDIR_IN_RE: the round-3 lookbehind again (an operator after a word character is not seen)",
     '_REDIR_IN_RE = re.compile(r"(?:(?<![\\w$&<>])(\\d+))?(?<![<>&])(<<<|<<-?|<>|<&|<)")',
     '_REDIR_IN_RE = re.compile(r"(?<![\\w<>&])(\\d*)(<<<|<<-?|<>|<&|<)")'),
    ("R3M37", "_REDIR_IN_RE: digits after & < > are a descriptor (2>&1<f reads as descriptor 1)",
     '_REDIR_IN_RE = re.compile(r"(?:(?<![\\w$&<>])(\\d+))?',
     '_REDIR_IN_RE = re.compile(r"(?:(?<![\\w$])(\\d+))?'),
    ("R3M38", "_input_redir(): descriptor 2 also counts as standard input",
     '        if (m.group(1) or "0") != "0":', '        if (m.group(1) or "0") not in ("0", "2"):'),
    # added with the heredoc / writer fix (PE-15: probes B61-B77, N26-N33)
    ("R3M39", "writer_desc(): the writer's own input redirection is ignored (the pipe wins)",
     "            if own is not None:\n                return redir_desc(own) or (None,)",
     "            if False:\n                return redir_desc(own) or (None,)"),
    ("R3M40", "writer_desc(): a cat file operand is ignored (cat writes its pipe)",
     '            if b == "cat" and not all(x == "-" for x in w[1:] if x == "-" or not x.startswith("-")):\n                return (None,)',
     '            if False:\n                return (None,)'),
    ("R3M41", "writer_desc(): a file redirection falls back to the pipe",
     "                return redir_desc(own) or (None,)", "                return redir_desc(own) or pin or (None,)"),
    ("R3M42", "subst_shell(): the owner's $( ) / <( ) count (not only its >( ))",
     "            return any((wf or not owner) and", "            return any((True) and"),
    ("R3M43", "subst_shell(): nested substitution bodies are not searched",
     "                                              or subst_shell(inner, False, d + 1))", "                                              or False)"),
    ("R3M44", "heredoc pass: the later stages' substitutions are not searched",
     "        psub_shell = subst_shell(seg_text, True) or any(subst_shell(t, False) for t in stages)",
     "        psub_shell = subst_shell(seg_text, True)"),
    ("R3M45", "heredoc pass: the owner's >( ) is not searched",
     "        psub_shell = subst_shell(seg_text, True) or", "        psub_shell = False or"),
    ("R3M46", "heredoc pass: the cat / tee script-file reading wins over a >( ) shell",
     '        if head in ("cat", "tee") and writes_file and not psub_shell:', '        if head in ("cat", "tee") and writes_file:'),
    ("R3M47", "heredoc pass: a called function's substitutions are not searched",
     "                               or subst_shell(st.funcs[fh], False))", "                               or False)"),
    ("R3M48", "subst_shell(): past the nesting limit the body is not analysed (fail open)",
     "            if d > 40:\n                return True", "            if d > 40:\n                return False"),
    # PE-20 / PE-21 (fix10): a consumer's own `< path` is transparent; `<>` / `<&` as their own word are operators
    ("R3M49", "stdin_of(): a statement's own `< path` counts again (gives nothing readable, PE-20)",
     "        own = _input_redir(h_text, paths=False)", "        own = _input_redir(h_text)"),
    ("R3M50", "pop(): a closer's `< path` is recorded for the consumers again (PE-20)",
     "                frames[fid][5] = _input_redir(raw[end:], blank[end:], paths=False)  # read by consumers only",
     "                frames[fid][5] = _input_redir(raw[end:], blank[end:])  # read by consumers only"),
    ("R3M51", "the statement cut before a closer asks for f[5] (no cut before `) < path`, PE-20)",
     "                            and _input_redir(raw[end:], blank[end:]) is not None",
     "                            and frames[fid][5] is not None"),
    ("R3M52", "words_of(): `<>` and `<&` as their own word are no operators again (PE-21)",
     'if re.fullmatch(r"\\d*(?:>>?|<<<|<>|<&|<|&>>?|>&)", x):', 'if re.fullmatch(r"\\d*(?:>>?|<<<|<|&>>?|>&)", x):'),
    ("R3M53", "_input_redir(): `< path` gives a file for consumers too (paths ignored in the `<` branch)",
     "            elif paths:\n                last = (\"file\",)\n        elif op == \"<&\":",
     "            else:\n                last = (\"file\",)\n        elif op == \"<&\":"),
    ("R3M54", "_input_redir(): `<> path` gives a file for consumers too",
     "        elif paths:\n            last = (\"file\",)  # `<> path`", "        else:\n            last = (\"file\",)  # `<> path`"),
    ("R3M55", "words_of(): `<<` and `<<-` as their own word become operators too (the heredoc delimiter is dropped)",
     'if re.fullmatch(r"\\d*(?:>>?|<<<|<>|<&|<|&>>?|>&)", x):', 'if re.fullmatch(r"\\d*(?:>>?|<<<|<<-?|<>|<&|<|&>>?|>&)", x):'),
]


def main():
    src_path, out = sys.argv[1], sys.argv[2]
    with open(src_path, encoding="utf-8") as fh:
        src = fh.read()
    os.makedirs(out, exist_ok=True)
    bad = 0
    for mid, desc, old, new in RV + OWN:
        n = src.count(old)
        if n != 1:
            print("ANCHOR %s matches %d times" % (mid, n))
            bad += 1
            continue
        with open(os.path.join(out, mid + ".py"), "w", encoding="utf-8") as fh:
            fh.write(src.replace(old, new))
        print("%s\t%s" % (mid, desc))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
