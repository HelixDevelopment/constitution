#!/usr/bin/env python3
"""checker_mutations.py -- paired mutation run (section 1.1) for check_upstream_fork_register.py and its test.

Purpose
  Copies the checker and its hermetic test into a fresh directory per mutant, applies one source
  mutation to the checker copy, runs the copied test, and reports whether the test caught it (test
  exit != 0). An unmutated run is made last as the control: it must pass. A mutation whose text does
  not occur exactly once in the checker is STALE and fails the run (the checker changed under it).
Usage
  checker_mutations.py            (no arguments; the repository root is found from this file's path)
  All copies live in one temporary directory that is removed on exit; the test is run with TMPDIR set
  to it, so the test's own scratch directories are created and removed there too.
Outputs
  the checker and test sha256, one line per mutant, then the unmutated test's summary line.
Exit
  0 every mutant was caught and the unmutated test passed; 1 otherwise; 64 usage error.
Evidence class
  gate-logic only (section 11.4.289): it proves the test detects these defects of the checker; it
  proves nothing about any upstream repository.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile

for _v in ("GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY "
           "GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE").split():
    os.environ.pop(_v, None)

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, "..", "..", "..", ".."))
SRC = os.path.join(REPO, "scripts", "upstream_forks", "check_upstream_fork_register.py")
TEST = os.path.join(REPO, "scripts", "upstream_forks", "tests", "test_check_upstream_fork_register.sh")

MUTANTS = [
    # round-2 reviewer code mutants C1-C12, re-expressed on the round-3 checker
    ("C1_shared_item", "report(item not in seen_item,", "report(True,"),
    ("C2_duplicate_tp", "report(tp not in seen_tp,", "report(True,"),
    ("C3_glob_always_true", "            if not hits:", "            if False:"),
    ("C4_tsv_item_in_db", "report(hit is not None,", "report(True,"),
    ("C5_field_line_header", 'report(col in header, "TSV field line', 'report(True, "TSV field line'),
    ("C6_lifecycle_dash", "ok = v in members or (v == EMPTY and col != life_col)", "ok = v in members or v == EMPTY"),
    ("C7_path_negative_blinded",
     '("path-negative", bool(tree.expand("docs/findings/zz-fabricated-needle-q9.md")[0]), False)',
     '("path-negative", False, False)'),
    ("C8_db_negative_blinded", '("db-negative", fab is not None, False)', '("db-negative", False, False)'),
    ("C9_tsv_duplicate_column", 'report(len(set(header)) == len(header), "TSV header', 'report(True, "TSV header'),
    ("C10_cell_count", "        if len(cells) != len(cols):", "        if False:"),
    ("C11_investigation_unchecked", "report(got_i == i_state,", "report(True,"),
    ("C12_reproduction_unchecked", "report(got_r == want_r,", "report(True,"),
    # round-3 classes
    ("manifest_hash_unchecked", "report(got == entries[key],", "report(True,"),
    ("manifest_missing_entry_ignored", "        if key not in entries:\n            report(False,",
     "        if key not in entries:\n            report(True,"),
    ("manifest_stale_ignored", "    for key in sorted(set(entries) - set(cited)):", "    for key in []:"),
    ("manifest_duplicate_ignored", "        if parts[1] in entries:", "        if False:"),
    ("ancestor_sums_unchecked", "                        if parts[0] != whole:", "                        if False:"),
    ("binding_unchecked", "report(binds == [tp],", "report(True,"),
    ("unbound_item_accepted", "            if not binds:\n                report(False,",
     "            if not binds:\n                report(True,"),
    ("deleted_row_accepted", "report(tp in row_items,", "report(True,"),
    ("licence_unchecked", "report(got_lic == licences[repo],", "report(True,"),
    ("fork_pin_count_unchecked", "report(pins == n_tsv,", "report(True,"),
    ("tsv_item_not_in_register", "report(row[item_col] in register_items,", "report(True,"),
    ("reversed_range_accepted", "            if a > b:", "            if False:"),
    ("dotdot_accepted", 'if any(s in ("", ".", "..") for s in segs):', "if False:"),
    ("token_grammar_unchecked", "        if m is None:  # refuses", "        if False and m is None:  # refuses"),
    ("second_header_accepted", "report(len(headers) == 1,", "report(True,"),
    ("anchor_blind_as_pass", "    if anchor_blind is not None:", "    if False:"),
    # round-2 mutants kept
    ("bare_name_accepted", "        if len(segs) < 2:", "        if False:"),
    ("security_private_unchecked", '            if v == "security-private":', "            if False:"),
    ("offline_reported_as_pass", "        return 3\n    print(\"VERDICT: PASS (%s)\" % summary)",
     "        return 0\n    print(\"VERDICT: PASS (%s)\" % summary)"),
    ("unmapped_words_ignored", '    report(not left, "every', '    report(True, "every'),
    ("vocab_second_group_dropped", "        while more is not None:", "        while False:"),
    # round-3 reviewer code mutants K1-K22, verbatim from the reviewer's harness (r3_mutants.py CODE)
    ('K1_binding_path_compare', 'binds = [b for b, path in BINDING.findall(desc) if path == rel_register]', 'binds = [b for b, path in BINDING.findall(desc)]'),
    ('K2_completeness_one-item-per-TP_disabled', 'report(len(ids) == 1, "%s is bound by exactly one item', 'report(True, "%s is bound by exactly one item'),
    ('K3_surface_dropped_from', 'want_r = r_state + (" (surface %s)" % r_surface if r_surface else "")', 'want_r = r_state'),
    ('K4_NOASSERTION_classified_as', 'lic = next((spdx for a, b, spdx in LICENCE_TEXT if a in text and b in text), "UNKNOWN")', 'lic = "Apache-2.0"'),
    ('K5_licence-source_disagreement_ignored', 'report(False, "licence sources disagree', 'report(True, "licence sources disagree'),
    ('K6_range_hash_off', 'data.splitlines(True)[lo - 1:hi]', 'data.splitlines(True)[lo:hi + 1]'),
    ('K7_range_end_may', '            if b > n:', '            if b > n + 1:'),
    ('K8_untracked_manifest_accepted', 'report(rel_manifest in tree.fileset,', 'report(True,'),
    ('K9_TSV_evidence_sha', 'report(row[sum_col] == got,', 'report(True,'),
    ('K10_line_0_accepted', '            if a < 1:', '            if False:'),
    ('K11_malformed_manifest_line', 'report(False, "citation manifest line %d', 'report(True, "citation manifest line %d'),
    ('K12_duplicate_TSV_field', 'report(m.group(1) not in fieldmap,', 'report(True,'),
    ('K13_single-member_vocabulary_accepted', 'if len(members) < 2 or len(set(members)) != len(members):', 'if len(members) < 1:'),
    ('K14_Item_cell_multi-id', '        if len(items) != 1:', '        if not items:'),
    ('K15_TSV_evidence_must', 'ok = bool(units) and units[0][2] is None and len(units) == 1', 'ok = bool(units) and units[0][2] is None'),
    ('K16_licence_row_without', 'report(False, "%s names no github.com upstream', 'report(True, "%s names no github.com upstream'),
    ('K17_Fork_pins_missing', 'report(pins is not None and pins.isdigit(),', 'report(True,'),
    ('K18_Licence_sources_missing', 'report(False, "register does not declare \'Licence sources\'")', 'report(True, "register does not declare \'Licence sources\'")'),
    ('K19_licence_source_may', 'report(bool(units) and units[0][2] is None, "licence source', 'report(bool(units), "licence source'),
    ('K20_ancestor_walk_stops', '            d = os.path.dirname(d)', '            return bad'),
    ('K21_tracked-but-missing_file_accepted', '        if not os.path.isfile(os.path.join(self.repo, path)):', '        if False:'),
    ('K22_DB_item_missing', 'report(False, "%s item %s NOT IN DATABASE"', 'report(True, "%s item %s NOT IN DATABASE"'),
    # round-4 own mutants (whole-token evidence, SUMS normalisation and coverage, TSV, prose scan)
    ('R4_evidence_regex_not_whole_item', 'for item_text in cells[idx["Evidence"]].split(";"):', 'for item_text in re.findall(r"[A-Za-z0-9_./*-]+\\.(?:md|txt|sh|py|tsv|json)(?::[0-9]+(?:-[0-9]+)?)?", cells[idx["Evidence"]]):'),
    ('R4_empty_evidence_item_accepted', 'report(False, "%s Evidence cell has an empty item" % tp)', 'report(True, "%s Evidence cell has an empty item" % tp)'),
    ('R4_sums_dotslash_not_normalised', 'name = posixpath.normpath(parts[1][1:] if parts[1].startswith("*") else parts[1])', 'name = parts[1][1:] if parts[1].startswith("*") else parts[1]'),
    ('R4_sums_star_not_stripped', 'name = posixpath.normpath(parts[1][1:] if parts[1].startswith("*") else parts[1])', 'name = posixpath.normpath(parts[1])'),
    ('R4_sums_coverage_off', '        if seen and not listing:', '        if False:'),
    ('R4_tsv_upstream_crosscheck_off', 'report(got_up == want_up,', 'report(True,'),
    ('R4_tsv_evidence_not_cited', '                cited.setdefault(units[0][0], (units[0][1], None, None))', '                pass'),
    ('R4_pins_leading_zero_accepted', 'report(CANONICAL_COUNT.match(pins) is not None,', 'report(True,'),
    ('R4_licence_lead_first_word', 'got_lic = re.split(r"[;(]", lic_cell, maxsplit=1)[0].strip()', 'got_lic = (re.split(r"[\\s;(]+", lic_cell) + [""])[0]'),
    ('R4_prose_scan_off', '    check_prose(args, tree, lines, idx, report, cited)', '    pass'),
    ('R4_bare_name_accepted', 'report(False, "bare file name in prose:', 'report(True, "bare file name in prose:'),
    ('R4_link_unchecked', 'report(found, "link %s %s"', 'report(True, "link %s %s"'),
    ('R4_prose_directory_unchecked', 'report(ok, "prose directory %s %s"', 'report(True, "prose directory %s %s"'),
    ('R4_tsv_single_match_glob_accepted', 'ok = ok and (len(units) != 1 or units[0][0] == row[path_col])', 'ok = ok'),
    ('R4_licence_source_range_still_read', 'for key, path, lo, hi in (units if whole else []):', 'for key, path, lo, hi in units:'),
    ('R4_empty_licence_source_accepted', 'report(False, "\'Licence sources\' has an empty item")', 'report(True, "\'Licence sources\' has an empty item")'),
    ('R4_cited_sums_checked_against_itself', '        if os.path.basename(path) == SUMS:', '        if False:'),
    ('R4_prose_citation_not_hashed', '        for key, path, lo, hi in units:\n            cited.setdefault(key, (path, lo, hi))\n    dirs', '        for key, path, lo, hi in []:\n            cited.setdefault(key, (path, lo, hi))\n    dirs'),
    ("R4_only_first_upstream_licence_checked", "            for owner, name in ups:\n                repo", "            for owner, name in ups[:1]:\n                repo"),
    ('R4_prose_input_hashed_as_citation', '        if RANGE_SUFFIX.sub("", word) in inputs:', '        if False:'),
]


def run_test(tdir, env):
    r = subprocess.run(["bash", os.path.join(tdir, "tests", "test_check_upstream_fork_register.sh")],
                       capture_output=True, text=True, env=env)
    fails = [l[8:].split(" (exit")[0] for l in r.stdout.splitlines() if l.startswith("FAIL")]
    summary = (r.stdout.strip().splitlines() or [""])[-1]
    return r.returncode, fails, summary


def copy_pair(parent, prefix):
    tdir = tempfile.mkdtemp(prefix=prefix, dir=parent)
    os.makedirs(os.path.join(tdir, "tests"))
    shutil.copy(SRC, tdir)
    shutil.copy(TEST, os.path.join(tdir, "tests"))
    return tdir


def main():
    if len(sys.argv) != 1:
        print(__doc__)
        return 64
    for p in (SRC, TEST):
        if not os.path.isfile(p):
            print("BLIND: %s not found" % p)
            return 1
    print("checker sha256=%s" % hashlib.sha256(open(SRC, "rb").read()).hexdigest())
    print("test sha256=%s" % hashlib.sha256(open(TEST, "rb").read()).hexdigest())
    all_caught = True
    with tempfile.TemporaryDirectory(prefix="tp_register_mutations_") as parent:
        env = dict(os.environ, TMPDIR=parent)
        for name, old, new in MUTANTS:
            tdir = copy_pair(parent, "mut_%s_" % name)
            p = os.path.join(tdir, "check_upstream_fork_register.py")
            with open(p) as fh:
                text = fh.read()
            if text.count(old) != 1:
                print("mutant %s: STALE (mutation text found %d times)" % (name, text.count(old)))
                all_caught = False
                continue
            with open(p, "w") as fh:
                fh.write(text.replace(old, new))
            rc, fails, _ = run_test(tdir, env)
            caught = rc != 0
            all_caught = all_caught and caught
            print("mutant %s: test exit=%d %s; failing cases: %s" % (
                name, rc, "CAUGHT" if caught else "SURVIVED", "; ".join(fails) or "none"))
        rc, _, summary = run_test(copy_pair(parent, "unmutated_"), env)
        print("unmutated: test exit=%d %s" % (rc, summary))
    ok = all_caught and rc == 0
    print("RESULT: %s" % ("PASS (every mutant caught, control passed)" if ok else "FAIL"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
