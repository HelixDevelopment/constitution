# Round 4 evidence — one release-tag grammar for every reader (CON-2021, review r3 F1–F7)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-15 |
| Last modified | 2026-12-15T00:00:00Z |
| Status | active |

## Table of contents

- [What changed](#what-changed)
- [What was run](#what-was-run)
- [Inventory of every tag-reading or tag-ordering site](#inventory-of-every-tag-reading-or-tag-ordering-site)
- [Files](#files)
- [Honest boundary](#honest-boundary)

## What changed

The r3 review found one class: every site that reads, validates or orders release tags disagreed with the others.
Round 4 is structural rather than per-instance:

- **One grammar, one table.** `tests/release/version_grammar_vectors.tsv` is the shared test-vector table. The
  carry gate (`scripts/gates/cm_release_tag_carry.sh`) and the version tool (`scripts/release/version_grammar.py`)
  both consume it. `tests/release/test_version_grammar_vectors.sh` checks every row against both, plus a
  generated corpus of 3106 ids (values 0, 1, 9, 10, 00, 01, 99, 100 in 1–3 positions, release / pre / dev shapes).
  The invariant it checks: tool accepts ⇒ gate PASSes, and gate FAILs ⇒ tool refuses. The only exceptions are
  the two documented tool-only rules: the pre number starts at 1, and no position anywhere carries a leading zero
  (one spelling per id).
- **F1.** The gate applies canon §11.4.235(E.5) exactly: (i) every dotted group, (ii) no dash-joined numeric runs,
  and (iii) the leading-zero rule on the OWNED group only, after stripping the `v` marker. `p-1.0.0-rc01`,
  `p-v74-beta02`, `p-v74-rc.01` and `p-v74-build-007x` PASS again as golden-FALSE fixtures. `p-v074` and
  `-pre-01` still FAIL.
- **F2.** The tool's REL and dev group are in the carry form: every non-leftmost position is one digit. `next 73.10`,
  `next 74-dev-0.0.10` and `check-explicit …-dev-0.0.10` are refused, matching the gate's FAIL.
- **F3.** `constitution_version()` in `ext_engine.py` and `wiring_ledger.py` now uses
  `git describe --exclude 'helixconstitution-v*-*'`. A checkout at `v74-pre-2` therefore reports the newest
  reachable release, `73.8`, not UNKNOWN. The UNKNOWN message now names the release form. Reporting the
  pre-release state itself is owed (R1 in `docs/findings/release_tag_readers_unfiled_2026-12-15.md`).
- **F4/F5.** The release-notes fallback uses `version_grammar.py prev`, which returns the grammar PREDECESSOR of
  `$TAG`. The log range ends at `$TAG` when that tag exists. Publishing v74 while v75 exists no longer picks v75.
  Cases N3–N5c assert which tag is chosen.
- **F6.** The r3 mutants RA, RB and RC are adopted (M34–M38). The changelog `_line_match` mutant is M5 in
  `test_release_changelog.sh`.
- **F7.** INTERPRETATION markers (CON-2027) are added to the worked-example row in `release_all.md` and to
  `next_of`. The changelog test comment now reads p-v3-pre-1.

## What was run

All runs are hermetic: `bwrap --dev-bind / / --unshare-net env -i PATH="$PATH" TMPDIR=<SCRATCH> …` (no network,
no HOME, no ambient credentials), with `nice -n 10` and fixtures under `mktemp -d`. No release, tag, push or
merge was made.

| Step | Command | Result (file) |
| --- | --- | --- |
| RED, shared table before the fixes | `bash tests/release/test_version_grammar_vectors.sh` | 9 FAIL: the tool accepts `74-dev-0.0.10`, `73.10`, `1.0.10`, `1.10.0`; the gate FAILs the 4 golden-FALSE tags; V3b 1516 disagreements (`red_vec_red.txt`) |
| RED, new gate meta-test on the r3 gate | `bash scripts/gates/cm_release_tag_carry_mutation_test.sh` against a copy of the r3 gate | rc=1: 4 MUST-PASS golden-FALSE and 4 table rows FAIL (`red_gatemut_red_on_r3.txt`) |
| RED, release suite before the fixes | `bash tests/release/test_release_pre_grammar.sh` | 25 FAIL (B14b, N4, N5, C11b, C16a, C23–C26b, C28–C28f, E14, V1) (`red_suite_red.txt`) |
| RED, changelog M5 on the r3 suite | the r3 suite against the `_line_match` `[0-9]*`→`*` copy | rc=0, the mutant survived (`red_changelog_m5_on_r3suite.txt`); the r4 suite kills it (`red_changelog_m5_on_r4suite.txt`) |
| RED, F3 | `bash tests/release/test_constitution_version_tags.sh` before the fix | F3a None, F3b `unknown`, F3g FAIL; control needles K1/K2 PASS (`red_cv_red.txt`) |
| F3 paired mutants | the same test with `--exclude` dropped, in each module separately | each killed by exactly its own case, F3a / F3b (`red_cv_mut_ext.txt`, `red_cv_mut_wl.txt`) |
| GREEN ×2, release suite | `bash tests/release/test_release_pre_grammar.sh` | 185/0, twice (`pre_grammar_1.txt`, `pre_grammar_2.txt`) |
| GREEN ×2, shared table plus corpus | `bash tests/release/test_version_grammar_vectors.sh` | 78/0, twice; V3b agrees on all 3106 ids (`vectors_1.txt`, `vectors_2.txt`) |
| GREEN ×2, carry gate meta-test | `bash scripts/gates/cm_release_tag_carry_mutation_test.sh` | 75 cases, all pass; 3 gate mutants killed, twice (`carry_gate_1.txt`, `carry_gate_2.txt`) |
| GREEN ×2, changelog | `bash tests/release/test_release_changelog.sh` | 66/0, twice (`changelog_1.txt`, `changelog_2.txt`) |
| GREEN ×2, F3 | `bash tests/release/test_constitution_version_tags.sh` | 9/0, twice (`constitution_version_1.txt`, `constitution_version_2.txt`) |
| Mutants | `bash tests/release/test_release_pre_grammar_mutants.sh` | M0 control passes; 39 killed, 0 survived, two runs (`mutants_run1.txt`, `mutants.txt`); M23 retired as equivalent |
| Regression, first run | `bash tests/release/test_release_all.sh` | 137/1: the carry mutant case expected the printed broken tag v9.9.10, but the engine now refuses its own next id (exit 2) — still a kill, a different symptom (`release_all_regression_before_fix.txt`) |
| Regression ×2 after widening that case to accept both symptoms | `bash tests/release/test_release_all.sh` | 138/0, twice (`release_all_regression_1.txt`, `release_all_regression_2.txt`) |

## Inventory of every tag-reading or tag-ordering site

Instrument: `git ls-files -z | xargs -0 grep -nE 'git( -C [^ ]+)? describe|tag -l|tag --list|sort -V|--sort=-?v:refname|--match|ls-remote --tags|for-each-ref refs/tags|vg (newest|prev|sort|check-explicit)'`.
`docs/`, `*.md` and test files are excluded. The instrument found 65 lines.

A second pass on `"describe"` caught the sites written as separate arguments (Go and Python lists).

- Positive control: the instrument finds `release_all.sh … vg newest` (1 hit).
- Negative control: a fabricated token gives 0 hits.

The table lists every site that actually reads tags. Lines the instrument matched that are not tag readers are
listed below the table:

- `--matcher` in `agent_ext_hooks_config.py` and `install_agent_extensions.sh`;
- `--match-head-commit` in `scripts/pr/lib`;
- comment-only lines in `helix-deps.yaml`, `release_prefix.sh` and `guard_paths.sh`;
- the `.html` exports and test fixtures.

| Site | What it does with tags | Verdict |
| --- | --- | --- |
| `scripts/release/release_all.sh` (also reached as `scripts/release.sh`, a symlink) — `vg newest`, `vg check-explicit`, `vg prev`, discovery `grep -E` | derives the current tag, validates `--tag`, and picks the notes predecessor | OK: one grammar tool, covered by the shared table and the 183-case suite |
| `scripts/release/version_grammar.py` | the grammar, ordering, `prev` and `code` | OK: the shared table plus a 3106-id corpus agree with the gate |
| `scripts/gates/cm_release_tag_carry.sh` | §11.4.235(E.5) check on every prefixed tag | OK: canon exactly; shared table plus 3 gate mutants |
| `scripts/gates/cm_version_increment_on_deploy.sh` (ledger carry check) | the same grammar on deploy-ledger ids | OK by canon, but the awk is duplicated (R2, owed) |
| `scripts/release/release_changelog.py:85-87` | `git describe --match <prefix><digit>*` on `end^`, line-scoped | OK: ancestry-based, so pre tags are walked in commit order (changelog suite 66/0) |
| `scripts/constitution_ext/ext_engine.py:1421` | `describe --match helixconstitution-v*` | was the F3 BUG (None on a pre tag); FIXED here with `--exclude 'helixconstitution-v*-*'`; the pre-release state itself is still unreported (R1) |
| `scripts/constitution_ext/wiring_ledger.py:345` | the same, giving `unknown` | the same F3 BUG, FIXED here (same test, paired mutant) |
| `scripts/constitution_cmd/constitution_cmd.sh:159` | `describe --tags --always` | OK: display only (`pinned:` line) |
| `scripts/constitution_cmd/constitution_cmd.sh:161` | release-only regex plus `sort -V` | pre tags are excluded, so OK for -pre-N; accepts no-carry `v73.10` (R3, minor) |
| `scripts/install_constitution.sh:543-550,917,1371,1462` | `ls-remote --tags`, then `HI_RELEASE_TAG_RE` plus `sort -V` | pre tags are excluded, so OK; the same no-carry acceptance (R3) |
| `scripts/update_constitution.sh:312,349,553` | the same as install | the same (R3) |
| `scripts/custody/guards/con300_release_facts_shallow_refusal_live.sh:99` | unscoped `describe --abbrev=0` | N/A: a shallow-clone refusal guard on its own fixture repo; the tag name is not ordered |
| `scripts/custody/guards/lib/guard_paths.sh:118` | `describe --tags --always` | N/A: identifies the checkout for a guard record, no ordering |
| `scripts/workable-items/cmd/workable-items/version_tags.go:150` | unscoped `describe --abbrev=0` for "opened in" | owed decision R4: a `-pre-N` (or foreign) tag can be reported |
| `scripts/release/derive_release_facts.sh:127,239,297` | `sort -V` | N/A: sorts item ids, not tags; PREV is passed in explicitly |
| `scripts/gates/cm_installer_no_push_no_force.sh:1384` | `ls-remote --tags` in an allow-list fixture | N/A: a command allow-list line, not a reader |
| `scripts/lumen/lumen_mcp.sh:72`, `scripts/lumen/lumen_verify.sh:34` | `sort -V` | N/A: plugin directory paths |

## Files

The `.txt` files are raw outputs, copied by `mask_and_hash.sh`. The scratch root is masked as `<SCRATCH>` and the
login name as `<U>`. `SHA256SUMS` covers them, the script and this README.

## Honest boundary

- The shared table and the corpus prove the gate and the tool agree on the ids they contain. They do not prove
  agreement on every possible id. The corpus is bounded (3106 ids), and it is stated as such.
- `constitution_version()` now names the last release on a pre-release checkout. Whether that is the right
  answer for `requires.constitution_version` is an operator decision (R1, UNCONFIRMED).
- The installer's and `constitution_cmd`'s release regexes still accept no-carry ids. No such tag exists today
  (0 of 18 local `helixconstitution-v*` tags), and the carry gate refuses one at release. Tracked as R3.
- Mutant M23 is retired as equivalent (see the runner header). Its retirement is a reasoned argument, not a run.
