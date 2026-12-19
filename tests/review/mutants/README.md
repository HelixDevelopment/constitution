# Mutants for `scripts/review/pre_review_checklist.sh`

Each `*.sed` file is one replayable mutation: `sed -f <file> scripts/review/pre_review_checklist.sh`. The suite
`tests/test_pre_review_checklist.sh` applies each to a copy of the script and prints a kill table.

- `M*` own mutants, `R*` the review round 1 mutants R01..R15 (ported from patch form to sed against the current
  script): each MUST be killed by a scenario.
- `N*` review round 2 mutants N01..N10 (N07 and N10 are positive controls): each MUST be killed.
- `E*` equivalent (comment-only) control: MUST survive. If it is reported killed, the kill accounting is broken.
