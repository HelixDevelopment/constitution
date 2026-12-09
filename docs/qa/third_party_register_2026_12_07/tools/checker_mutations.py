#!/usr/bin/env python3
"""checker_mutations.py -- paired mutation run (section 1.1) for the structural register checker and its suite.

Purpose
  For each mutant: copies check_upstream_fork_register.py and render_register.py into a fresh directory,
  applies one source mutation to the checker or the renderer copy, and runs the hermetic suite
  (scripts/upstream_forks/tests/test_check_upstream_fork_register.py) against the copy
  (CHECKER_UNDER_TEST; the copied checker imports the copied renderer). A renderer mutant the checker
  suite does not catch is also run through scripts/upstream_forks/tests/test_render_register.py
  (RENDERER_UNDER_TEST). A mutant is CAUGHT when a suite exits non-zero. The unmutated copy is run last
  as the control and must pass the whole suite. The files in the repository are never written; their
  sha256 is compared before and after the run.
  Targeted first run: a mutant may name one case (its HINT); the suite is first run with -k HINT and the
  mutant is CAUGHT when that case fails. That is sound because the control passes every case of the
  whole suite, so a case that fails on the mutant fails because of the mutation. When the targeted run
  does not fail, the whole suite is run. The output says which run caught the mutant.
  Thirteen mutant sets, each named in the output:
    author    the structural round's set (comparison, character set, tables, TP rule, citations,
              SHA256SUMS, sink, GitHub parser, bindings, manifest, verdicts, read errors); four needles
              were rewritten in round 3 because the code they named was replaced
              (tp_no_existence, spans_are_literals, word_outside_span_ok, binding_not_once);
    reviewer  the round-2 reviewer's mutants MD1-MD13 and MR7-MR11, copied verbatim from its harness;
              a needle that no longer occurs is reported NEEDLE-ABSENT (the code it named was replaced
              in round 3) and must have a port;
    port      one semantic port per NEEDLE-ABSENT reviewer mutant: the same defect, written against
              the replacing code;
    author-r3 round 3's own set, written by the author after the code and the suite;
    reviewer-r4 the round-4 reviewer's mutants RM2-RM5, RM7, RM9, RM10, RM12-RM14, copied verbatim
              (NEEDLE-ABSENT ones have a port, as for the round-2 set);
    author-r5 round 5's own set (fold, tokenizer, clause and shape branches);
    reviewer-r5 the round-5 reviewer's surviving code mutants CM1-CM12, CM15 and CM16, copied verbatim from
              its harness r5_codemut.py (review_register2_r5.md, section 6); each names the suite case Q<n>
              built from its non-equivalence witness;
    author-r6 the structural replacement item's own set (section-sign rule, section word form, dotless
              tracked files, closed words in code spans); round 2 of that item rewrote the needles of
              r5_spans_not_tokenized, r5_clauses_not_read and five r6_* mutants because the code they named
              was replaced (read_section, tracked_prefix, the event loop);
    author-r7 round 2 of the structural replacement: list continuation, id continuation, line carries,
              heading-family condition, clause word, lower-case separators, claim blanking;
    reviewer-r6 the round-6 reviewer's mutants M1-M11, copied verbatim from its harness r6_codemut.py;
              M1-M7, M10 and M11 are NEEDLE-ABSENT, each with a port (M<n>p) whose witness is a suite case
              (R7m<n>, R7p<n>, R7g11); the round-5 mutants CM1, CM4, CM5, CM8 and CM12 likewise have ports;
              round 3 of the structural item rewrote the needles of CM1p, CM4p, M1p, M3p, M5p, M6p, M11p,
              r5_clauses_not_read, r6_runs_into_off, r6_spaced_clause_off and r6_section_word_case (the
              clause-list scanner replaced the code they named);
    author-r8 round 3 of the structural item: the connector set, dotted labels, the clause gap, the
              runs-into class, the bare-number depth rule, the list-item carry and the section-word joins;
    reviewer-r7 the review-round-2 mutants RV2, RV3, RV4, RV5 and RV11 of the structural item, copied
              verbatim (they survived the whole suite there; R8m2, R8m3, R8m4, R8m5, R8m11 now kill them);
    author-r9 round 3 resumed: the gap reader (one word, sentence ends, code-span marks, stray brackets,
              connector case, a glued mark before digits), killed by R8s1-R8s15, R8g22, R8g26 and R8u;
    generated one mutant per entry of each closed list the grammar and the tokenizer are built from
              (prose alternatives, closed words, confusables, shape alternatives, separators, id trailers,
              list connectors):
              the entry is removed and a named suite case must fail.
  These are the author's sets plus the reviewer's: NECESSARY but not sufficient (section
  11.4.194(6)(d)); the next independent reviewer adds its own.
Usage
  checker_mutations.py [-j JOBS] [-k SUBSTRING] [--no-hints]
Outputs
  the file sha256s, one line per mutant (set, name, CAUGHT with the run that caught it and its failing
  cases, SURVIVED, NEEDLE-ABSENT or STALE), the control's summary line, then
  "RESULT: caught N of M applied; needle-absent A (every one ported: yes|no); stale S".
Exit
  0 every applied mutant was caught, every NEEDLE-ABSENT reviewer mutant has a caught port, no author
  mutant is STALE and the control passed; 1 otherwise; 64 usage error.
Side-effects
  one temporary directory, removed on exit; the suites' own scratch directories are made inside it.
Evidence class
  gate-logic only (section 11.4.289(C)(2)): it proves the suite detects these defects of the checker.
"""
import argparse
import concurrent.futures
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile

for _v in ("GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY "
           "GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE").split():
    os.environ.pop(_v, None)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))
SD = os.path.join(REPO, "scripts", "upstream_forks")
FILES = {"C": os.path.join(SD, "check_upstream_fork_register.py"), "R": os.path.join(SD, "render_register.py")}
SUITE = os.path.join(SD, "tests", "test_check_upstream_fork_register.py")
RSUITE = os.path.join(SD, "tests", "test_render_register.py")

# (name, file, needle, replacement)
AUTHOR = [
    # comparison of the generated blocks
    ("cmp_skip", "C", "        if got == want:", "        if True:"),
    ("cmp_whitespace_blind", "C", "        got, want = content[b], rendered[b]",
     '        got, want = b"".join(content[b].split()), b"".join(rendered[b].split())'),
    ("cmp_first_200_bytes", "C", "        if got == want:", "        if got[:200] == want[:200]:"),
    ("missing_block_ok", "C", '            report(False, "block %s is missing" % b)', "            pass"),
    ("duplicate_block_ok", "C", "                if name in content:", "                if False:"),
    # character set
    ("allow_cyrillic_te", "R", "return 0x20 <= ord(c) <= 0x7E or c == SECTION",
     'return 0x20 <= ord(c) <= 0x7E or c == SECTION or c == "\\u0422"'),
    ("allow_minus_sign", "R", "return 0x20 <= ord(c) <= 0x7E or c == SECTION",
     'return 0x20 <= ord(c) <= 0x7E or c == SECTION or c == "\\u2212"'),
    ("allow_nbsp", "R", "return 0x20 <= ord(c) <= 0x7E or c == SECTION",
     'return 0x20 <= ord(c) <= 0x7E or c == SECTION or c == "\\u00a0"'),
    ("allow_cr", "C", "            if not rr.char_ok(c):", '            if not rr.char_ok(c) and c != "\\r":'),
    ("skip_headings", "C", "        for c in line:", '        for c in ("" if line.startswith("#") else line):'),
    # tables and markup
    ("second_table_ok", "C", "        if i not in inside and i not in meta and TABLE_LINE.match(line):",
     "        if False:"),
    ("blockquote_table_ok", "C", 'TABLE_LINE = re.compile(r"^\\s*(?:>\\s*)?\\|")', 'TABLE_LINE = re.compile(r"^\\s*\\|")'),
    ("pipe_in_prose_ok", "C", '        if i not in inside and i not in meta and "|" in masked:', "        if False:"),
    ("lt_allowed", "C", '        for ch in "<\\\\":', '        for ch in "\\\\":'),
    ("bad_link_ok", "C", "        if BAD_LINK.search(masked):", "        if False:"),
    ("unmatched_backtick_ok", "C", "            raise ValueError(\"unmatched backtick run", "            break\n            raise ValueError(\"unmatched backtick run"),
    ("metadata_any_order", "C", "    ok = keys == METADATA_KEYS", "    ok = sorted(keys) == sorted(METADATA_KEYS)"),
    # TP rule and item ids
    ("tp_no_lookahead", "C", 'TP_CANON = re.compile(r"TP-[0-9]{2,}(?![A-Za-z0-9])")',
     'TP_CANON = re.compile(r"TP-[0-9]{2,}")'),
    # (an earlier mutant made TP_CANON case-insensitive; it is equivalent, because the matched text is
    # then compared case-sensitively with the ids of candidates.tsv, so it was replaced by this one)
    ("tp_no_existence", "C", "\n            ok = canon is not None and canon.group(0) in tps",
     "\n            ok = canon is not None"),
    ("tp_trigger_digits_only", "C", "[^A-Za-z0-9\\n]*[0-9OoIl|]\")", "[^A-Za-z0-9\\n]*[0-9]\")"),
    ("item_no_existence", "C", "            ok = item_exists(tok) or tok in olds", "            ok = True"),
    # citations
    ("unresolved_path_ok", "C", 'report(bool(units), "%s citation %s%s"', 'report(True, "%s citation %s%s"'),
    ("spans_are_literals", "C",
     # round 6: re-pointed at the span citation test after it gained the dotless-file member
     '                if "://" in tok or PATH_SHAPED.search(tok) or bare in tree.fileset:\n'
     "                    refs.append(", "                if False:\n                    refs.append("),
    ("undeclared_url_ok", "C", '            ok = names.get(c) == "url"\n            if ok:', "            ok = True\n            if ok:"),
    ("unused_external_name_ok", "C", 'report(n in used, "external name %s is %s"', 'report(True, "external name %s is %s"'),
    ("word_outside_span_ok", "C", "            if PROSE_WORD.fullmatch(w) is None:\n                report(False,",
     "            if False:\n                report(False,"),
    ("dotdot_segment_ok", "C", '        if any(s in ("", ".", "..") for s in segs):', "        if False:"),
    # SHA256SUMS
    ("sums_lax", "C", '[exe, "--check", "--strict", "--quiet", SUMS]', '[exe, "--check", "--quiet", SUMS]'),
    ("sums_exit_ignored", "C", 'report(rc == 0, "%s verified by sha256sum', 'report(True, "%s verified by sha256sum'),
    ("sums_lexical_names", "C", "            real = os.path.realpath(os.path.join(sdir, name))",
     "            real = os.path.normpath(os.path.join(sdir, name))"),
    ("sums_tool_absent_pass", "C", '        raise Blind("sha256sum is not on PATH")', '        return None, "absent"'),
    ("sums_unlisted_ok", "C", "        ok = any(real in listed.get(s, ()) for s in sums)", "        ok = True"),
    ("sums_grammar_ok", "C", "            if m is None:\n                report(False, \"%s line %d is not",
     "            if m is None:\n                continue\n                report(False, \"%s line %d is not"),
    # output sink
    ("sink_passthrough", "R", "    text = str(text)\n    if repo:", "    return str(text)\n    if repo:"),
    ("sink_drop_rule3", "R", '    return ABS_PATH.sub(lambda m: "<abs>/" + m.group(0).rstrip("/").rsplit("/", 1)[-1], text)',
     "    return text"),
    ("sink_drop_excepthook", "C", "    sys.excepthook = excepthook", "    pass"),
    # GitHub parser
    ("gh_dot_names_ok", "R", '    if repo in ("", ".", "..") or repo.endswith(".git") or ".." in repo:',
     '    if repo.endswith(".git"):'),
    ("gh_host_suffix_ok", "R", 'GH_BARE = re.compile(r"^github\\.com/', 'GH_BARE = re.compile(r"^[\\w.-]*github\\.com/'),
    # bindings, manifest, verdicts, read errors
    ("binding_not_once", "C", "            report(got == 1, \"item %s description holds",
     "            report(got >= 1, \"item %s description holds"),
    ("unbound_item_ok", "C", '        report(False, "item %s names a row of this register', '        report(True, "item %s names a row of this register'),
    ("manifest_hash_ignored", "C", 'report(got == entries[key], "%s sha256 %s the citation manifest"',
     'report(True, "%s sha256 %s the citation manifest"'),
    ("manifest_unused_ok", "C", "    for key in sorted(set(entries) - set(cited)):", "    for key in []:"),
    ("unreadable_as_fail", "C", '        except rr.Unreadable as exc:\n            raise Blind("a register source cannot be read: %s" % exc)\n', ""),
    ("offline_as_pass", "C", "        return 3\n    OUT.line(\"VERDICT: PASS (%s)\"", "        return 0\n    OUT.line(\"VERDICT: PASS (%s)\""),
    ("anchor_blind_as_pass", "C", "    if anchor_blind is not None:", "    if False:"),
    ("timeout_as_not_found", "C", "    except subprocess.TimeoutExpired:\n        return None\n    return r.returncode == 0",
     "    except subprocess.TimeoutExpired:\n        return False\n    return r.returncode == 0"),
    ("controls_ignored", "C", "            blind = blind or not ok", "            blind = False"),
]

# the round-2 reviewer's mutants, verbatim (CHK and REN name the checker and the renderer)
CHK, REN = "C", "R"
REVIEWER = [
    ("MD1_amp_at_ok", CHK, '        for ch in "&@":\n', '        for ch in "":\n'),
    ("MD2_lower_id_ok", CHK,
     "if idm and idm.group(1) != idm.group(1).upper() and idm.group(1).upper() in prefixes:", "if False:"),
    ("MD3_binding_no_underscore", CHK, r"register[\W_]{0,5}row", r"register[\W]{0,5}row"),
    ("MD4_binding_match_at_start", CHK, "if BINDING_LIKE.search(l):", "if BINDING_LIKE.match(l):"),
    ("MD5_prose_grammar_off", CHK, "if PROSE_WORD.fullmatch(w) is None:", "if False:"),
    ("MD6_codeterm_dotless_ok", CHK, "PATH_SHAPED.search(name) is None):", "False):"),
    ("MD7_codeterm_slash_ok", CHK, 'CODE_TERM.match(name) is None or "/" in name or', "CODE_TERM.match(name) is None or"),
    ("MD8_item_ids_not_in_code_spans", CHK, "for m in ITEM_TOKEN.finditer(scan):", "for m in ITEM_TOKEN.finditer(masked):"),
    ("MD9_tp_not_in_code_spans", CHK, "for m in TP_TRIGGER.finditer(scan):", "for m in TP_TRIGGER.finditer(masked):"),
    ("MD10_codeterm_may_name_repo_top", CHK, "elif segs[0] in tree.tops or name in tree.fileset:",
     "elif name in tree.fileset:"),
    ("MD11_version_tail_any_word", CHK, r'r"(?:[A-Za-z0-9]+(?:[-' + "'" + r'_][A-Za-z0-9]+)*(?:\.[0-9]+)*"',
     r'r"(?:[A-Za-z0-9]+(?:[-' + "'" + r'_][A-Za-z0-9]+)*(?:\.[0-9A-Za-z]+)*"'),
    ("MD12_dotted_words_skipped", CHK, 'if not w or "&" in w or "@" in w:', 'if not w or "&" in w or "@" in w or "." in w:'),
    ("MD13_checker_excepthook_bypasses_sink", CHK,
     '    OUT.line("".join(traceback.format_exception(etype, value, tb)), err=True)\n',
     '    sys.stderr.write("".join(traceback.format_exception(etype, value, tb)))\n'),
    ("MR7_open_ro_unquoted", REN, 'urllib.parse.quote(os.path.abspath(path), safe="/")', "os.path.abspath(path)"),
    ("MR8_sink_ignored", REN, "            self._sink(message)\n", "            (file or sys.stderr).write(message)\n"),
    ("MR9_parser_no_redact", REN, "(file or sys.stderr).write(redact(message, None))", "(file or sys.stderr).write(message)"),
    ("MR10_excepthook_no_redact", REN,
     'sys.stderr.write(redact("".join(traceback.format_exception(etype, value, tb)), _SINK_REPO[0]).rstrip("\\n") + "\\n")',
     'sys.stderr.write("".join(traceback.format_exception(etype, value, tb)))'),
    ("MR11_excepthook_exit0", REN, "    os._exit(2)\n", "    os._exit(0)\n"),
]

# semantic ports: each reviewer mutant whose needle the round-3 replacement removed, written against the
# code that replaced it (the name keeps the reviewer's id)
PORTS = [
    # MD3 narrowed the binding recogniser's separators; port: the item scan sees canonical TP-NN only
    ("MD3p_binding_scan_canonical_only", CHK, "for n, l in enumerate(lines) for m in TP_TRIGGER.finditer(l)]",
     "for n, l in enumerate(lines) for m in TP_CANON.finditer(l)]"),
    # MD4 matched the binding recogniser at the line start only; port: the item scan looks at line starts only
    ("MD4p_binding_scan_line_start_only", CHK, "for n, l in enumerate(lines) for m in TP_TRIGGER.finditer(l)]",
     "for n, l in enumerate(lines) for m in [TP_TRIGGER.match(l)] if m]"),
    # MD6 let a code-term without a dot pass; port: the identifier allow-list accepts one identifier
    ("MD6p_codeterm_dotless_ok", CHK, "^(?:{i}(?:\\.{i})+(?:\\(\\))?|", "^(?:{i}(?:\\.{i})*(?:\\(\\))?|"),
    # MD7 let a code-term hold '/'; port: '/' is read as '.' before the allow-list
    ("MD7p_codeterm_slash_ok", CHK, 'elif kind == "code-term" and CODE_TERM.match(name) is None:',
     'elif kind == "code-term" and CODE_TERM.match(name.replace("/", ".")) is None:'),
    # MD9 did not look for TP ids in code spans; port: the code-span TP scan sees nothing
    ("MD9p_tp_not_in_code_spans", CHK, "for m in TP_SPAN.finditer(c):", "for m in TP_SPAN.finditer(\"\"):"),
    # MD10 let a code-term name a directory of this repository; port: only whole paths are refused
    ("MD10p_codeterm_may_name_repo_dir", CHK, '(name in tree.segments or name in tree.fileset):',
     '(name in tree.fileset):'),
    # MD11 let a version tail hold letters; port: the same on the replacing version part
    ("MD11p_version_tail_any_word", CHK, "(?:\\.[0-9]+){0,2}(?:'s)?\"", "(?:\\.[0-9A-Za-z]+){0,2}(?:'s)?\""),
    # round 5: MD2 refused lower-case ids in prose words; port: the tokenizer's lower-case branch is off
    ("MD2p_lower_id_ok", CHK, "                    if p != p.upper():", "                    if False:"),
    # RM5 let a single separator character through; port: the one separator class takes one character only
    # (witness Q20, the repeated mark `CON__424242` the round-5 reviewer found accepted, R5-2)
    ("RM5p_lookalike_single_sep_char", CHK, '    ("non-alnum-run", r"[^A-Za-z0-9\\n]+"),',
     '    ("non-alnum-run", r"[^A-Za-z0-9\\n]"),'),
    # RM12 scanned prose only; port: the tokenizer's look-alike branch reads prose units only
    ("RM12p_lookalike_prose_only", CHK, '                elif k == "idlike":',
     '                elif k == "idlike" and unit == "prose":'),
    # RM14 refused a letter suffix but not an underscore one; port: the suffix may start with '.' only
    # round 2 of the replacement (ID_TRAILERS): RM14 again; port: a trailer that starts with '_' is accepted
    ("RM14p_lookalike_no_underscore_suffix", CHK, "    if ID_TRAILER.fullmatch(run):",
     '    if ID_TRAILER.fullmatch(run) or run.startswith("_"):'),
    # the round-5 reviewer's mutants whose code round 2 replaced (the clause run, the section number, suffixes)
    ("CM1p_clauses_at_most_one", CHK, 'CLAUSE_RUN = re.compile(r"{g}(?:{c}?{g})*"',
     'CLAUSE_RUN = re.compile(r"{g}(?:{c}?{g}){{0}}"'),
    ("CM4p_clause_upper_only", CHK, r'CLAUSE_TOK = r"[A-Za-z0-9]+(?:\.[A-Za-z0-9]+)*"',
     r'CLAUSE_TOK = r"[A-Z0-9]+(?:\.[A-Z0-9]+)*"'),
    ("CM12p_clause_list_first_only", CHK, r'for g in re.findall(r"[(\[]([^()\[\]]*)[)\]]", r.group(0)):',
     r'for g in re.findall(r"[(\[]([^()\[\]]*)[)\]]", r.group(0))[:1]:'),
    ("CM5p_suffix_letters_lower_only", CHK, "    if ID_TRAILER.fullmatch(run):",
     '    if ID_TRAILER.fullmatch(run) or re.fullmatch(r"[A-Z][A-Za-z0-9_]*", run):'),
    ("CM8p_section_needs_dot", CHK, r'(?P<sec>[0-9]+(?:\.[0-9]+)*)"),', r'(?P<sec>[0-9]+(?:\.[0-9]+)+)"),'),
    # the round-6 reviewer's M1-M7, M10, M11 against the replacing code (witnesses R7m*, R7p*, R7g11)
    ("M1p_section_word_one_blank", CHK, r"(?i:(?:sub)?sections?(?:[ \t]+|", r"(?i:(?:sub)?sections?(?:[ \t]|"),
    ("M2p_section_word_exactly_two_dots", CHK, r"(?P<swn>[0-9]+(?:\.[0-9]+)+)", r"(?P<swn>[0-9]+(?:\.[0-9]+){2})"),
    ("M3p_section_word_no_lookbehind", CHK, r'r"(?<![A-Za-z0-9_$-])(?i:(?:sub)?sections?', r'r"(?i:(?:sub)?sections?'),
    ("M4p_section_word_no_trailing_dot", CHK, r"(?P<swn>[0-9]+(?:\.[0-9]+)+)(?![0-9])",
     r"(?P<swn>[0-9]+(?:\.[0-9]+)+)(?![0-9.])"),
    ("M5p_clause_apart_single_space", CHK, r'PLAIN_GAP = re.compile(r"[ \t]*,?[ \t]*(?:',
     r'PLAIN_GAP = re.compile(r" ?,?(?:'),
    ("M6p_runs_into_letters_only", CHK, '    if re.match(r"[A-Za-z0-9_%]", after) or', '    if re.match(r"[A-Za-z]", after) or'),
    ("M11p_clause_apart_upper_only", CHK, 'CLAUSE_APART_TOK = r"(?:[A-Za-z0-9]{1,3}|[A-Za-z0-9]*[0-9][A-Za-z0-9]*)',
     'CLAUSE_APART_TOK = r"(?:[A-Z0-9]{1,3}|[A-Z0-9]*[0-9][A-Z0-9]*)'),
    ("M7p_bare_drops_range", CHK, "        if tok[:k] in fileset and (k == len(tok)",
     '        if tok[:k] in fileset and "-" not in tok[k:] and (k == len(tok)'),
    ("M10p_hyphen_number_digits_only", CHK, "    if ID_TRAILER.fullmatch(run):",
     '    if ID_TRAILER.fullmatch(run) or re.fullmatch(r"-[0-9]+[A-Za-z_][A-Za-z0-9_]*", run):'),
]
PORT_OF = {"MD3": "MD3p", "MD4": "MD4p", "MD6": "MD6p", "MD7": "MD7p", "MD9": "MD9p", "MD10": "MD10p",
           "MD11": "MD11p", "MD2": "MD2p", "RM5": "RM5p", "RM12": "RM12p", "RM14": "RM14p",
           "CM1": "CM1p", "CM4": "CM4p", "CM12": "CM12p", "CM5": "CM5p", "CM8": "CM8p",
           "M1": "M1p", "M2": "M2p", "M3": "M3p", "M4": "M4p", "M5": "M5p", "M6": "M6p", "M11": "M11p", "M7": "M7p",
           "M10": "M10p"}

# round 3's own mutants, written after the code and the suite
AUTHOR_R3 = [
    ("r3_quoted_check_off", "C", 'report(hit is not None, "external name %s (%s) is %s"',
     'report(True, "external name %s (%s) is %s"'),
    ("r3_quote_edges_off", "C", 'QUOTE_EDGE = (r"(?<![A-Za-z0-9_$])", r"(?![A-Za-z0-9_$]|\\.[A-Za-z0-9])")',
     'QUOTE_EDGE = (r"", r"")'),
    ("r3_prose_repo_name_ok", "C", 'if ("." in w or "/" in w) and (w in tree.segments or w in tree.fileset):',
     "if False:"),
    ("r3_section_check_off", "C", 'report(n in heads, "%s section %s %s"', 'report(True, "%s section %s %s"'),
    ("r3_hash_check_off", "C", 'report(hit is not None, "%s %s is %s" % (where, w,',
     'report(True, "%s %s is %s" % (where, w,'),
    ("r3_hash_prefix_ok", "C", 'pat = re.compile(r"(?<![A-Za-z0-9&])" + re.escape(w) + r"(?![0-9])")',
     'pat = re.compile(r"(?<![A-Za-z0-9&])" + re.escape(w))'),
    ("r3_range_existence_off", "C", "ok = p1 == p2 and lo < hi and len(b1) >= len(a1) and ids and not missing",
     "ok = p1 == p2 and lo < hi"),
    ("r3_range_unbounded", "C", "RANGE_MAX = 200\n", "RANGE_MAX = 10 ** 6\n"),
    ("r3_lookalike_off", "C", '                elif k == "idlike":', '                elif False:'),
    ("r3_lookalike_case_sensitive", "C", '"(?i:%s)" % pre', '"(?:%s)" % pre'),
    ("r3_detached_off", "C", '                elif k == "line":', '                elif False:'),
    ("r3_detached_lines_unchecked", "C", "                ok = 1 <= a <= b <= n\n", "                ok = True\n"),
    ("r3_hash_part_ok", "C", '        if "#" in c:\n            report(False,', '        if False:\n            report(False,'),
    ("r3_qualified_owner_unchecked", "C", 'upstreams.get(rest, "").lower() == "/".join(segs[:3]).lower()', "True"),
    # r3_span_lower_id_ok was the same edit as the port MD2p (review round 5, R5-7): kept once, as MD2p
    ("r3_span_tp_existence_off", "C", "                ok = canon is not None and canon.group(0) in tps\n",
     "                ok = canon is not None\n"),
    ("r3_mentions_entry_unchecked", "C", 'report(why is None, "tp mentions: item %s %s"',
     'report(True, "tp mentions: item %s %s"'),
    ("r3_mentions_untracked_ok", "C", 'report(TP_MENTIONS in tree.fileset, "%s is tracked" % TP_MENTIONS)',
     'report(True, "%s is tracked" % TP_MENTIONS)'),
    ("r3_bound_names_any_row", "C", "ok = canon is not None and canon.group(0) == own",
     "ok = canon is not None and canon.group(0) in rows_by_tp"),
    ("r3_listed_binding_line_ok", "C", "                if l.strip() in binding_lines:", "                if False:"),
    ("r3_unlisted_item_ok", "C", "        elif hits:\n", "        elif False:\n"),
    ("r3_upstream_path_before_repo_path", "C",
     'if base.split("/", 1)[0] in tree.tops or base in tree.fileset or base.rstrip("/") in tree.fileset:',
     'if names.get(base) != "upstream-path" and (base.split("/", 1)[0] in tree.tops or base in tree.fileset):'),
]

# the round-4 reviewer's code mutants that SURVIVED its run (RM2-RM5, RM7, RM9, RM10, RM12-RM14), copied verbatim
# from its harness r4_codemut.py; RM1, RM6, RM8 and RM11 were caught there and are not repeated
REVIEWER_R4 = [
    ("RM2_detached_zero_line", CHK, "                ok = 1 <= a <= b <= n", "                ok = a <= b <= n"),
    ("RM3_quote_edge_dot", CHK, 'QUOTE_EDGE = (r"(?<![A-Za-z0-9_$])", r"(?![A-Za-z0-9_$]|\\.[A-Za-z0-9])")',
     'QUOTE_EDGE = (r"(?<![A-Za-z0-9_$])", r"(?![A-Za-z0-9_$])")'),
    ("RM4_section_self_prefix", CHK, "        if n == SECTION_SELF:", "        if n.startswith(SECTION_SELF):"),
    ("RM5_lookalike_single_sep", CHK, '(?:[_ ]+[0-9]+|-[0-9]+[A-Za-z_][A-Za-z0-9_]*)',
     '(?:[_ ][0-9]+|-[0-9]+[A-Za-z_][A-Za-z0-9_]*)'),
    ("RM7_binding_substring", CHK, "            got = sum(1 for l in lines if l.strip() == want)",
     "            got = sum(1 for l in lines if want in l)"),
    ("RM9_npm_range_ok", CHK, '                (lo is None or names[path] == "upstream-path"):', '                True:'),
    ("RM10_repo_range_ok", CHK, '                ok = lo is None and (o.lower(), n.lower()) in known_l',
     '                ok = (o.lower(), n.lower()) in known_l'),
    ("RM12_lookalike_prose_only", CHK, "        for m in lookalike.finditer(scan):", "        for m in lookalike.finditer(masked):"),
    ("RM13_hash_amp_ok", CHK, '    pat = re.compile(r"(?<![A-Za-z0-9&])" + re.escape(w) + r"(?![0-9])")',
     '    pat = re.compile(r"(?<![A-Za-z0-9])" + re.escape(w) + r"(?![0-9])")'),
    ("RM14_lookalike_underscore_suffix", CHK, '(?:[_ ]+[0-9]+|-[0-9]+[A-Za-z_][A-Za-z0-9_]*)',
     '(?:[_ ]+[0-9]+|-[0-9]+[A-Za-z][A-Za-z0-9_]*)'),
]

# round 5's own mutants, written after the code and the suite
AUTHOR_R5 = [
    ("r5_fold_nfkc_off", "C", '        n = unicodedata.normalize("NFKC", c)\n', "        n = c\n"),
    ("r5_fold_map_off", "C", "        out.append(CONFUSABLES.get(n, n))", "        out.append(n)"),
    ("r5_bindings_unfolded", "C", '        lines = fold(desc or "").split("\\n")', '        lines = (desc or "").split("\\n")'),
    ("r5_spans_not_tokenized", "C", '[(a + 1, fold(c), "span", scan_claims(fold(c), shapes, span=True)) for a, b, c in spans]',
     "[]"),
    ("r5_clause_check_off", "C", '            ok = "(%s)" % p in bodies[n]', "            ok = True"),
    ("r5_clauses_not_read", "C",
     '                clauses += [c for c in re.split(CONN, g) if c]', "                pass"),
    ("r5_self_clauses_skipped", "C", "            if not anchor_ok:\n", "            if True:\n"),
    ("r5_ipv4_ok", "C", '                    report(False, "%s %r is an IPv4 address', '                    report(True, "%s %r is an IPv4 address'),
    ("r5_bare_half_ok", "C", '                        report(False, "%s range %r has a bare second half',
     '                        report(True, "%s range %r has a bare second half'),
    ("r5_odd_separator_ok", "C", '                    elif sep != "-" or suf is not None:', '                    elif suf is not None:'),
    ("r5_suffix_ok", "C", '                    elif sep != "-" or suf is not None:', '                    elif sep != "-":'),
    ("r5_span_refs_end_column", "C", "refs.append((a + 1 + tm.start(),", "refs.append((b,"),
    ("r5_span_range_cited_as_path", "C", "                    continue  # an id range is a claim",
     "                    pass  # an id range is a claim"),
]

# the round-5 reviewer's code mutants that SURVIVED its run, copied verbatim from its harness r5_codemut.py
REVIEWER_R5 = [
    ("CM1_clauses_at_most_one", CHK,
     r'("section", r"§(?P<sec>[0-9]+(?:\.[0-9]+)*)(?P<clauses>(?:\([A-Za-z0-9]+\))*)"),',
     r'("section", r"§(?P<sec>[0-9]+(?:\.[0-9]+)*)(?P<clauses>(?:\([A-Za-z0-9]+\))?)"),'),
    ("CM2_clause_in_whole_anchor", CHK,
     '            ok = "(%s)" % p in bodies[n]',
     '            ok = "(%s)" % p in anchor_text'),
    ("CM3_clause_without_parentheses", CHK,
     '            ok = "(%s)" % p in bodies[n]',
     '            ok = p in bodies[n]'),
    ("CM4_clause_upper_only", CHK,
     r'("section", r"§(?P<sec>[0-9]+(?:\.[0-9]+)*)(?P<clauses>(?:\([A-Za-z0-9]+\))*)"),',
     r'("section", r"§(?P<sec>[0-9]+(?:\.[0-9]+)*)(?P<clauses>(?:\([A-Z0-9]+\))*)"),'),
    ("CM12_clause_list_first_only", CHK,
     '                                                                               m.group("clauses"))))',
     '                                                                               m.group("clauses"))[:1]))'),
    ("CM5_suffix_letters_lower_only", CHK,
     '    ("letters", r"[A-Za-z][A-Za-z0-9_]*"),',
     '    ("letters", r"[a-z][A-Za-z0-9_]*"),'),
    ("CM6_line_lookbehind_paren", CHK,
     r'("line", r"(?<![A-Za-z0-9_$.:])(?P<line>',
     r'("line", r"(?<![A-Za-z0-9_$.:(])(?P<line>'),
    ("CM7_idlike_lookbehind_hyphen", CHK,
     r'("idlike", r"(?<![A-Za-z0-9_$])(?P<ip>',
     r'("idlike", r"(?<![A-Za-z0-9_$-])(?P<ip>'),
    ("CM8_section_needs_dot", CHK,
     r'("section", r"§(?P<sec>[0-9]+(?:\.[0-9]+)*)(?P<clauses>',
     r'("section", r"§(?P<sec>[0-9]+(?:\.[0-9]+)+)(?P<clauses>'),
    ("CM9_lookalike_of_existing_id_ok", CHK,
     '                    elif sep != "-" or suf is not None:',
     '                    elif (sep != "-" and not id_exists("%s-%s" % (p, m.group("inum")))) or suf is not None:'),
    ("CM11_ipv4_trailing_dot_blocks", CHK,
     r'(?![A-Za-z0-9_$]|\.[0-9])"),',
     r'(?![A-Za-z0-9_$.])"),'),
    ("CM10_ref_column_span_start", CHK,
     '                    refs.append((a + 1 + tm.start(), cite(tok, where) or ("other", tok)))',
     '                    refs.append((a + 1, cite(tok, where) or ("other", tok)))'),
    ("CM15_confusable_on_raw_char", CHK,
     '        out.append(CONFUSABLES.get(n, n))',
     '        out.append(CONFUSABLES.get(c, n))'),
    ("CM16_tsv_phrase_not_consumed", CHK,
     '            found = phrase in rest',
     '            found = phrase in sentence'),
]

# the structural replacement item's own mutants, written after the code and the suite
AUTHOR_R6 = [
    ("r6_runs_into_off", "C", '    if re.match(r"[A-Za-z0-9_%]", after) or (re.match(',
     '    if False and (re.match('),
    ("r6_spaced_clause_off", "C", "    return claims, end, clause_gap(after, span)", "    return claims, end, None"),
    ("r6_section_word_unchecked", "C", "                    for j, (n, clauses) in enumerate(claims):",
     '                    for j, (n, clauses) in enumerate(claims if k != "section_word" else []):'),
    ("r6_section_word_case", "C", r"(?i:(?:sub)?sections?(?:[ \t]+|", r"(?:(?:sub)?sections?(?:[ \t]+|"),
    ("r6_sign_bare_ok", "C", '                    report(False, "%s a section sign must',
     '                    report(True, "%s a section sign must'),
    ("r6_dotless_not_cited", "C", " or PATH_SHAPED.search(tok) or bare in tree.fileset:",
     " or PATH_SHAPED.search(tok):"),
    # round 2 of the replacement: the bare name is the longest tracked prefix; the mutant keeps the whole token
    ("r6_bare_keeps_range", "C", '(k == len(tok) or not re.match(r"[A-Za-z0-9_]", tok[k])):',
     "k == len(tok):"),
    ("r6_closed_words_cited_in_spans", "C", "                if tok in PROSE_CLOSED_WORDS:\n                    continue",
     "                if False:\n                    continue"),
]

# round 2 of the structural replacement: its own mutants, written after the code and the suite
AUTHOR_R7 = [
    ("r7_section_cont_off", "C", "        c = SECTION_CONT.match(text, end)", "        c = None"),
    ("r7_id_continuation_off", "C", "    return ID_CONTINUATION.match(text, end)", "    return None"),
    ("r7_carry_section_off", "C", "        carry_sec = CARRIED_SECTION.search(prose_text) is not None",
     "        carry_sec = False"),
    ("r7_carry_id_off", "C", "        carry_id = carried_id.search(prose_text) is not None", "        carry_id = False"),
    ("r7_conditional_all_claims", "C", "        if cond:  # a bare dotted number", "        if False:  # a bare dotted number"),
    ("r7_conditional_problem_ignored", "C", "            if problem is not None:\n                report(False, problem)",
     "            if False:\n                report(False, problem)"),
    ("r7_clause_word_ok", "C", '                    report(False, "%s %r: a clause must be written attached',
     '                    report(True, "%s %r: a clause must be written attached'),
    ("r7_lower_sep_any", "C", '                        if re.fullmatch(LOWER_LOOKALIKE_SEP[unit], sep):', "                        if True:"),
    ("r7_lower_prose_as_span", "C", 'LOWER_LOOKALIKE_SEP = {"prose": r"[^A-Za-z0-9\\s]+", "span": r"[-_]+"}',
     'LOWER_LOOKALIKE_SEP = {"prose": r"[-_]+", "span": r"[-_]+"}'),
    ("r7_lower_span_as_prose", "C", 'LOWER_LOOKALIKE_SEP = {"prose": r"[^A-Za-z0-9\\s]+", "span": r"[-_]+"}',
     'LOWER_LOOKALIKE_SEP = {"prose": r"[^A-Za-z0-9\\s]+", "span": r"[^A-Za-z0-9\\s]+"}'),
    ("r7_lower_blank_sep", "C", 'LOWER_LOOKALIKE_SEP = {"prose": r"[^A-Za-z0-9\\s]+", "span": r"[-_]+"}',
     'LOWER_LOOKALIKE_SEP = {"prose": r"[^A-Za-z0-9]+", "span": r"[-_]+"}'),
    ("r7_claims_not_blanked", "C", "                words = blank(words, info[3], en)", "                pass"),
]

# the round-6 reviewer's code mutants RV6-M1..M11 (review of round 1 of the structural replacement), copied
# verbatim from its harness r6_codemut.py; M1-M7, M10 and M11 named code that round 2 replaced and are
# reported NEEDLE-ABSENT, each with its port in PORTS
SW6 = r'("section-word", r"(?<![A-Za-z0-9_$])(?i:section)[ \t]+(?P<swn>[0-9]+(?:\.[0-9]+)+)(?![0-9])"),'
REVIEWER_R6 = [
    ("M1_section_word_one_blank", CHK, SW6, SW6.replace(r"(?i:section)[ \t]+", r"(?i:section)[ \t]")),
    ("M2_section_word_exactly_two_dots", CHK, SW6, SW6.replace(r"(?:\.[0-9]+)+)", r"(?:\.[0-9]+){2})")),
    ("M3_section_word_no_lookbehind", CHK, SW6, SW6.replace(r'r"(?<![A-Za-z0-9_$])(?i:section)', r'r"(?i:section)')),
    ("M4_section_word_no_trailing_dot", CHK, SW6, SW6.replace(r'(?![0-9])"),', r'(?![0-9.])"),')),
    ("M5_clause_apart_single_space", CHK,
     r'                    elif re.match(r"[ \t]+\([A-Za-z0-9]+\)", after):',
     r'                    elif re.match(r" \([A-Za-z0-9]+\)", after):'),
    ("M6_runs_into_letters_only", CHK,
     r'                    if re.match(r"[A-Za-z0-9]", after):',
     r'                    if re.match(r"[A-Za-z]", after):'),
    ("M11_clause_apart_upper_only", CHK,
     r'                    elif re.match(r"[ \t]+\([A-Za-z0-9]+\)", after):',
     r'                    elif re.match(r"[ \t]+\([A-Z0-9]+\)", after):'),
    ("M7_bare_drops_range", CHK,
     r'                bare = re.sub(r":[0-9]+(?:-[0-9]+)?$", "", tok)',
     r'                bare = re.sub(r":[0-9]+$", "", tok)'),
    ("M8_bare_only_with_line", CHK,
     r'                if "://" in tok or PATH_SHAPED.search(tok) or bare in tree.fileset:',
     r'                if "://" in tok or PATH_SHAPED.search(tok) or (bare != tok and bare in tree.fileset):'),
    ("M9_separator_at_most_two", CHK,
     r'    ("non-alnum-run", r"[^A-Za-z0-9\n]+"),',
     r'    ("non-alnum-run", r"[^A-Za-z0-9\n]{1,2}"),'),
    ("M10_hyphen_number_digits_only", CHK,
     r'    ("hyphen-number", r"-[0-9][A-Za-z0-9_]*"),',
     r'    ("hyphen-number", r"-[0-9]+"),'),
]


# the round-2 reviewer's mutants of the structural item that survived the whole suite (review F7, its table
# rows RV2, RV3, RV4, RV5, RV11), copied verbatim; round 3 adds a case for each (R8m2, R8m3, R8m4, R8m5, R8m11)
REVIEWER_R7 = [
    ("RV2_carried_number_no_gt", CHK, r'CARRIED_NUMBER = re.compile(r"[ \t>]*(?P<n>',
     r'CARRIED_NUMBER = re.compile(r"[ \t]*(?P<n>'),
    ("RV3_carried_id_no_tail", CHK, r'(?:%s)[^A-Za-z0-9]*$" % upper)', r'(?:%s)$" % upper)'),
    ("RV4_carry_digit_only", CHK, '        if ci and re.match(r"[^A-Za-z0-9\\n]*[0-9]", prose_text):',
     '        if ci and re.match(r"[0-9]", prose_text):'),
    ("RV5_unparsable_paren_only", CHK, '    if after[:1] in ("(", "["):', '    if after[:1] == "(":'),
    ("RV11_carried_section_no_double_sign", CHK, r'secs?\.?)|§§)[ \t]*$")', r'secs?\.?))[ \t]*$")'),
]

# round 3 (structural): one mutant per new piece of the clause-list scanner
AUTHOR_R8 = [
    ("r8_conn_word_glued", "C", r'"[ \t]*(?<![A-Za-z0-9])(?i:%s)(?![A-Za-z0-9])[ \t]*"',
     r'"[ \t]*(?i:%s)[ \t]*"'),
    ("r8_dotted_label_off", "C", r'CLAUSE_TOK = r"[A-Za-z0-9]+(?:\.[A-Za-z0-9]+)*"', r'CLAUSE_TOK = r"[A-Za-z0-9]+"'),
    ("r8_apart_digit_label_off", "C",
     'CLAUSE_APART_TOK = r"(?:[A-Za-z0-9]{1,3}|[A-Za-z0-9]*[0-9][A-Za-z0-9]*)',
     'CLAUSE_APART_TOK = r"(?:[A-Za-z0-9]{1,3})'),
    ("r8_plain_gap_any", "C", "    if PLAIN_GAP.fullmatch(after[:pos]):", "    if True:"),
    ("r8_strict_gap_off", "C", '        return "unparsable"\n    return None', "        return None\n    return None"),
    ("r8_strict_blank_sep", "C", " and all(x.strip() for x in seps):", ":"),
    ("r8_gap_mark_off", "C", r'|[(\[](?=[ \t]*[(\[])|[^A-Za-z0-9\s(\[]")', r'|[(\[](?=[ \t]*[(\[])")'),
    ("r8_gap_glued_dot_off", "C", r'|[(\[](?=[ \t]*[(\[])|[^A-Za-z0-9\s(\[]")', r'|[(\[](?=[ \t]*[(\[])|[^A-Za-z0-9\s.(\[]")'),
    ("r8_cont_runs_into_digits_only", "C", r'(?P<n>(?>[0-9]+(?:\.[0-9]+)+))(?![0-9A-Za-z_%])")',
     r'(?P<n>(?>[0-9]+(?:\.[0-9]+)+))(?![0-9])")'),
    ("r8_runs_into_no_percent", "C", '    if re.match(r"[A-Za-z0-9_%]", after) or', '    if re.match(r"[A-Za-z0-9_]", after) or'),
    ("r8_bare_depth_one", "C", '            if n.count(".") < 2 or', '            if "." not in n or'),
    ("r8_list_item_off", "C", "        if ci and LIST_ITEM.match(prose_text):", "        if False:"),
    ("r8_section_word_sep_blank_only", "C", r"sections?(?:[ \t]+|[ \t]*[-:_][ \t]*)|", r"sections?(?:[ \t]+)|"),
    ("r8_section_word_after_hyphen", "C", r'r"(?<![A-Za-z0-9_$-])(?i:(?:sub)?sections?', r'r"(?<![A-Za-z0-9_$])(?i:(?:sub)?sections?'),
    ("r8_clauses_keep_connectors", "C", "                clauses += [c for c in re.split(CONN, g) if c]",
     "                clauses += [c for c in re.findall(CLAUSE_TOK, g)]"),
]

# round 3 (structural), resumed after a host reset: the class inventory's surviving members (R8s1-R8s13), one
# mutant per new piece of the gap reader
AUTHOR_R9 = [
    ("r9_conn_words_case_sensitive", "C", r'"[ \t]*(?<![A-Za-z0-9])(?i:%s)(?![A-Za-z0-9])[ \t]*"',
     r'"[ \t]*(?<![A-Za-z0-9])(?:%s)(?![A-Za-z0-9])[ \t]*"'),
    ("r9_span_sentence_end", "C", "        if not span and (pos == 0 or not after[pos - 1].isspace())",
     "        if (pos == 0 or not after[pos - 1].isspace())"),
    ("r9_sentence_end_after_blank", "C", "        if not span and (pos == 0 or not after[pos - 1].isspace())",
     "        if not span"),
    ("r9_stray_bracket_off", "C", r'|[(\[](?=[ \t]*[(\[])|', r'|'),
    ("r9_one_word_gap_off", "C", "        w = GAP_WORD.match(after, pos)", "        w = None"),
    ("r9_two_words_read", "C", '    if words > 1 or pos == 0 or', '    if words > 2 or pos == 0 or'),
    ("r9_glued_mark_digit_off", "C", r'or (re.match(r"[^A-Za-z0-9\s(\[]+[0-9]", after)', 'or (False'),
    ("r9_glued_connector_digit_runs_into", "C", '                                             and not re.match(CONN + r"[0-9]", after)):',
     '                                             ):'),
    ("r9_span_flag_dropped", "C", 'scan_claims(fold(c), shapes, span=True)', 'scan_claims(fold(c), shapes)'),
    ("r9_clause_word_counted", "C", 'if w.lower() not in ("clause", "clauses")])', '])'),
    ("r9_gap_word_any_case", "C", 'GAP_WORD = re.compile(r"[a-z]+', 'GAP_WORD = re.compile(r"[A-Za-z]+'),
]


def generated():
    """One mutant per line of each closed list the checker builds its grammar and tokenizer from: the entry is
    removed, so the suite must hold a case that only that alternative, word or confusable admits or refuses.
    Returns (mutant, hint) pairs; the hint names the suite case written for that entry."""
    text = open(FILES["C"]).read()
    out = []
    for block, opener in (("prose", "PROSE_ALTS = ["), ("closed", "PROSE_CLOSED_WORDS = ["),
                          ("conf", "CONFUSABLES = {"), ("shape", "SHAPE_ALTS = ["), ("sep", "LOOKALIKE_SEPS = ["),
                          ("trail", "ID_TRAILERS = ["), ("conn", "LIST_CONNECTORS = [")):
        start = text.index(opener) + len(opener) + 1
        end = text.index("\n]" if opener.endswith("[") else "\n}", start)
        entries, entry = [], []
        for line in text[start:end + 1].split("\n"):
            if line.startswith("    ") and not line.startswith("     ") and entry:
                entries.append(entry)
                entry = []
            if line.strip():
                entry.append(line)
        if entry:
            entries.append(entry)
        for e in entries:
            old = "\n".join(e) + "\n"
            key = re.search(r'"([^"]*)"', e[0]).group(1)
            hint = GEN_HINTS.get((block, key)) or GEN_HINTS[block]
            if block == "conf":
                hint = "H%04X" % ord(key.encode().decode("unicode_escape"))
            out.append((("gen_%s_%s" % (block, re.sub(r"[^A-Za-z0-9]+", "-", key.replace("+", "p").replace("#", "s"))), "C", old, ""), hint))
    return out


GEN_HINTS = {"prose": "GA", "closed": "GA", "conf": "H", "shape": "A", "sep": "A", "trail": "A", "conn": "R8u",
             ("shape", "section"): "A3", ("shape", "range"): "A10", ("shape", "ipv4"): "A5", ("shape", "hash"): "A4",
             ("shape", "line"): "A6", ("shape", "idlike"): "A1",
             ("sep", "non-alnum-run"): "A1", ("trail", "possessive"): "R7g26", ("trail", "closing"): "R7g20",
             ("shape", "section-sign-bare"): "Q24", ("shape", "section-word"): "Q26",
             ("shape", "section-bare"): "R7v16j", ("shape", "clause-word"): "R7w14"}
GENERATED = generated()

HINTS = {
    'RV2': 'R8m2', 'RV3': 'R8m3', 'RV4': 'R8m4', 'RV5': 'R8m5', 'RV11': 'R8m11',
    'r9_conn_words_case_sensitive': 'R8s3', 'r9_span_sentence_end': 'R8s14', 'r9_sentence_end_after_blank': 'R8s7',
    'r9_stray_bracket_off': 'R8s9', 'r9_one_word_gap_off': 'R8s1', 'r9_two_words_read': 'R8g22',
    'r9_glued_mark_digit_off': 'R8s12', 'r9_glued_connector_digit_runs_into': 'R8u',
    'r9_span_flag_dropped': 'R8s14', 'r9_clause_word_counted': 'R8u', 'r9_gap_word_any_case': 'R8g26',
    'r8_conn_word_glued': 'R8u', 'r8_dotted_label_off': 'R8u', 'r8_apart_digit_label_off': 'R8u',
    'r8_plain_gap_any': 'R8u', 'r8_strict_gap_off': 'R8u', 'r8_strict_blank_sep': 'R8u', 'r8_gap_mark_off': 'R8u',
    'r8_gap_glued_dot_off': 'R8u', 'r8_cont_runs_into_digits_only': 'R8u', 'r8_runs_into_no_percent': 'R8u',
    'r8_bare_depth_one': 'R8g1', 'r8_list_item_off': 'R8g17', 'r8_section_word_sep_blank_only': 'R8u',
    'r8_section_word_after_hyphen': 'R8u', 'r8_clauses_keep_connectors': 'R8u',
    'RM2': 'RM2',
    'RM3': 'RM3',
    'RM4': 'RM4',
    'RM5': 'RM5',
    'RM7': 'RM7',
    'RM9': 'RM9',
    'RM10': 'RM10',
    'RM12': 'RM12',
    'RM13': 'RM13',
    'RM14': 'RM14',
    'MD2p': 'Y7',
    'RM5p': 'Q20',
    'RM12p': 'RM12',
    'RM14p': 'RM14',
    'CM1': 'Q1',
    'CM2': 'Q2',
    'CM3': 'Q3',
    'CM4': 'Q4',
    'CM12': 'Q1',
    'CM5': 'Q5',
    'CM6': 'Q6',
    'CM7': 'Q7',
    'CM8': 'Q8',
    'CM9': 'Q9',
    'CM11': 'Q11',
    'CM10': 'Q10',
    'CM15': 'Q15',
    'CM16': 'Q16',
    'r6_runs_into_off': 'Q23',
    'r6_spaced_clause_off': 'R7m5',
    'r6_section_word_unchecked': 'R7p3',
    'r6_section_word_case': 'Q26b',
    'r6_sign_bare_ok': 'Q24',
    'r6_dotless_not_cited': 'Q27',
    'r6_bare_keeps_range': 'R7d4',
    'r6_closed_words_cited_in_spans': 'Q31',
    'r7_section_cont_off': 'R7v16b',
    'r7_id_continuation_off': 'R7x7',
    'r7_carry_section_off': 'R7s5b',
    'r7_carry_id_off': 'R7i13',
    'r7_conditional_all_claims': 'R7g13',
    'r7_conditional_problem_ignored': 'R7v16k',
    'r7_clause_word_ok': 'R7w14',
    'r7_lower_sep_any': 'R7g1',
    'r7_lower_prose_as_span': 'A20',
    'r7_lower_span_as_prose': 'R7g27',
    'r7_lower_blank_sep': 'R7g28',
    'r7_claims_not_blanked': 'R7g9',
    'CM1p': 'Q1',
    'CM4p': 'Q4',
    'CM12p': 'Q1',
    'CM5p': 'Q5',
    'CM8p': 'Q8',
    'M1p': 'R7p1',
    'M2p': 'R7m2',
    'M3p': 'R7g11',
    'M4p': 'R7p4',
    'M5p': 'R7m5',
    'M6p': 'R7m6',
    'M11p': 'R7m11',
    'M7p': 'R7p7',
    'M10p': 'R7m10',
    'M8': 'R7m8',
    'M9': 'R7m9',
    'r5_fold_nfkc_off': 'A15',
    'r5_fold_map_off': 'H0422',
    'r5_bindings_unfolded': 'A14',
    'r5_spans_not_tokenized': 'A3',
    'r5_clause_check_off': 'A8',
    'r5_clauses_not_read': 'A8',
    'r5_ipv4_ok': 'A5',
    'r5_bare_half_ok': 'A10',
    'r5_odd_separator_ok': 'A1',
    'r5_suffix_ok': 'A11',
    'r5_span_refs_end_column': 'A7',
    'r5_self_clauses_skipped': 'A8',
    'cmp_skip': 'T3a',
    'cmp_whitespace_blind': 'T3a',
    'cmp_first_200_bytes': 'T3d',
    'missing_block_ok': 'T3e',
    'duplicate_block_ok': 'T3c',
    'allow_cyrillic_te': 'T4p',
    'allow_minus_sign': 'T4p',
    'allow_nbsp': 'T4p',
    'allow_cr': 'T4p',
    'skip_headings': 'T4e',
    'second_table_ok': 'N3',
    'blockquote_table_ok': 'N4',
    'pipe_in_prose_ok': 'T5a',
    'lt_allowed': 'T5j',
    'bad_link_ok': 'T5f',
    'unmatched_backtick_ok': 'T5i',
    'metadata_any_order': 'T6c',
    'tp_no_lookahead': 'T7g',
    'tp_no_existence': 'T7d',
    'tp_trigger_digits_only': 'T7c',
    'item_no_existence': 'N6',
    'unresolved_path_ok': 'T9a',
    'spans_are_literals': 'G0',
    'undeclared_url_ok': 'N7',
    'unused_external_name_ok': 'T9f',
    'word_outside_span_ok': 'T8a',
    'dotdot_segment_ok': 'T9h',
    'sums_lax': 'T11u',
    'sums_exit_ignored': 'N11',
    'sums_lexical_names': 'T11k',
    'sums_tool_absent_pass': 'T11g',
    'sums_unlisted_ok': 'T11e',
    'sums_grammar_ok': 'T11j',
    'sink_passthrough': 'T12u',
    'sink_drop_rule3': 'T12u',
    'sink_drop_excepthook': 'T12d',
    'gh_dot_names_ok': 'T8u',
    'gh_host_suffix_ok': 'T8u',
    'binding_not_once': 'T13b',
    'unbound_item_ok': 'T13c',
    'manifest_hash_ignored': 'T9i',
    'manifest_unused_ok': 'T9j',
    'unreadable_as_fail': 'T12c',
    'offline_as_pass': 'G0',
    'anchor_blind_as_pass': 'G1',
    'timeout_as_not_found': 'T10c',
    'controls_ignored': 'T10d',
    'MD1': 'Y1',
    'MD2': 'Y7',
    'MD5': 'Y5',
    'MD8': 'E8',
    'MD12': 'D9',
    'MD13': 'T12d',
    'MR7': 'F7',
    'MR8': 'F6',
    'MR9': 'F6',
    'MD3p': 'W4b',
    'MD4p': 'W1',
    'MD6p': 'C2',
    'MD7p': 'C1',
    'MD9p': 'E9',
    'MD10p': 'C3',
    'MD11p': 'Y5g',
    'r3_quoted_check_off': 'C7',
    'r3_quote_edges_off': 'C7',
    'r3_prose_repo_name_ok': 'D9',
    'r3_section_check_off': 'Z32',
    'r3_hash_check_off': 'Z31',
    'r3_hash_prefix_ok': 'D2b',
    'r3_range_existence_off': 'Z34',
    'r3_range_unbounded': 'D4c',
    'r3_lookalike_off': 'Z40',
    'r3_lookalike_case_sensitive': 'Z42b',
    'r3_detached_off': 'Z30',
    'r3_detached_lines_unchecked': 'D1',
    'r3_hash_part_ok': 'Z50e',
    'r3_qualified_owner_unchecked': 'Z56c',
    'r3_span_tp_existence_off': 'E9',
    'r3_mentions_entry_unchecked': 'W8',
    'r3_mentions_untracked_ok': 'W12',
    'r3_bound_names_any_row': 'W5',
    'r3_listed_binding_line_ok': 'W7',
    'r3_unlisted_item_ok': 'W1',
    'r3_upstream_path_before_repo_path': 'Z50d',
}


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def run(cmd, env):
    r = subprocess.run(cmd, capture_output=True, text=True, env=env)
    fails = [l[8:].split(":")[0][:70] for l in r.stdout.splitlines() if l.startswith("FAIL    ")]
    summary = ([l for l in r.stdout.splitlines() if l.startswith("SUMMARY")] or [r.stdout.strip()[-120:]])[-1]
    return r.returncode, fails, summary


def suite(tdir, parent, k=""):
    env = dict(os.environ, TMPDIR=parent, CHECKER_UNDER_TEST=os.path.join(tdir, os.path.basename(FILES["C"])),
               SOURCE_REPO=REPO)
    return run([sys.executable, "-I", "-B", SUITE] + (["-k", k] if k else []), env)


def rsuite(tdir):
    env = dict(os.environ, RENDERER_UNDER_TEST=os.path.join(tdir, os.path.basename(FILES["R"])))
    return run([sys.executable, "-I", "-B", RSUITE], env)


def prepare(parent, prefix):
    tdir = tempfile.mkdtemp(prefix=prefix, dir=parent)
    for p in FILES.values():
        shutil.copy(p, tdir)
    return tdir


def fmt(fails):
    return "; ".join(fails[:4]) + (" (+%d more)" % (len(fails) - 4) if len(fails) > 4 else "")


def one(parent, use_hints, kind, name, which, old, new):
    tdir = prepare(parent, "mut_%s_" % name)
    try:
        p = os.path.join(tdir, os.path.basename(FILES[which]))
        text = open(p).read()
        if text.count(old) != 1:
            return kind, name, "NEEDLE-ABSENT" if kind.startswith("reviewer") and text.count(old) == 0 else "STALE", \
                "mutation text found %d times" % text.count(old)
        open(p, "w").write(text.replace(old, new))
        hint = HINTS.get(name.split("_", 1)[0] if kind.startswith("reviewer") or kind == "port" else name)
        if kind == "generated":
            hint = dict((m[0], h) for m, h in GENERATED)[name]
        if use_hints and hint:
            rc, fails, summary = suite(tdir, parent, hint + " ")
            if rc != 0 and fails:
                return kind, name, "CAUGHT", "targeted run -k %r: %s; failing: %s" % (hint, summary, fmt(fails))
        rc, fails, summary = suite(tdir, parent)
        if rc != 0:
            return kind, name, "CAUGHT", "whole suite exit %d: %s; failing: %s" % (rc, summary, fmt(fails))
        if which == "R":
            rc2, fails2, summary2 = rsuite(tdir)
            if rc2 != 0:
                return kind, name, "CAUGHT", "renderer suite exit %d: %s; failing: %s" % (rc2, summary2, fmt(fails2))
            summary += " | renderer suite: " + summary2
        return kind, name, "SURVIVED", summary
    finally:
        shutil.rmtree(tdir, ignore_errors=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-j", type=int, default=4)
    ap.add_argument("-k", default="")
    ap.add_argument("--no-hints", action="store_true")
    try:
        a = ap.parse_args()
    except SystemExit:
        return 64
    for p in list(FILES.values()) + [SUITE, RSUITE]:
        if not os.path.isfile(p):
            print("BLIND: %s not found" % os.path.relpath(p, REPO))
            return 1
    before = {p: sha(p) for p in list(FILES.values()) + [SUITE, RSUITE]}
    for p, h in before.items():
        print("%s sha256=%s" % (os.path.relpath(p, REPO), h))
    todo = [("author",) + m for m in AUTHOR] + [("reviewer",) + m for m in REVIEWER] + \
        [("port",) + m for m in PORTS] + [("author-r3",) + m for m in AUTHOR_R3] + \
        [("reviewer-r4",) + m for m in REVIEWER_R4] + [("author-r5",) + m for m in AUTHOR_R5] + \
        [("reviewer-r5",) + m for m in REVIEWER_R5] + [("author-r6",) + m for m in AUTHOR_R6] + \
        [("author-r7",) + m for m in AUTHOR_R7] + [("reviewer-r6",) + m for m in REVIEWER_R6] + \
        [("author-r8",) + m for m in AUTHOR_R8] + [("reviewer-r7",) + m for m in REVIEWER_R7] + \
        [("author-r9",) + m for m in AUTHOR_R9] + \
        [("generated",) + m for m, _ in GENERATED]
    todo = [m for m in todo if a.k in m[1]]
    with tempfile.TemporaryDirectory(prefix="tp_register_mutations_") as parent:
        with concurrent.futures.ThreadPoolExecutor(max_workers=max(1, a.j)) as ex:
            results = list(ex.map(lambda m: one(parent, not a.no_hints, *m), todo))
        for kind, name, status, detail in results:
            print("mutant %-11s %-38s %-13s %s" % (kind, name, status, detail))
        ctl = prepare(parent, "unmutated_")
        rc, fails, summary = suite(ctl, parent)
        rc2, _, summary2 = rsuite(ctl)
        print("unmutated: suite exit=%d %s | renderer suite exit=%d %s" % (rc, summary, rc2, summary2))
    after = {p: sha(p) for p in before}
    untouched = after == before
    print("repository files unchanged by the run: %s" % ("yes" if untouched else "NO"))
    status = {name: s for _, name, s, _ in results}
    applied = [r for r in results if r[2] in ("CAUGHT", "SURVIVED")]
    caught = sum(1 for r in applied if r[2] == "CAUGHT")
    absent = [r[1] for r in results if r[2] == "NEEDLE-ABSENT"]
    ported = all(any(n.startswith(PORT_OF.get(x.split("_", 1)[0], "\0") + "_") and s == "CAUGHT"
                     for n, s in status.items()) for x in absent)
    stale = sum(1 for r in results if r[2] == "STALE")
    print("RESULT: caught %d of %d applied; needle-absent %d (every one ported: %s); stale %d (control exit %d, "
          "renderer control exit %d)" % (caught, len(applied), len(absent), "yes" if ported else "no", stale, rc, rc2))
    return 0 if caught == len(applied) and ported and not stale and rc == 0 and rc2 == 0 and untouched else 1


if __name__ == "__main__":
    sys.exit(main())
