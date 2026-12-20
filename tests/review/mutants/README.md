# Mutants for `scripts/review/pre_review_checklist.sh`

Each `*.sed` file is one replayable mutation: `sed -f <file> scripts/review/pre_review_checklist.sh`. The suite
`tests/test_pre_review_checklist.sh` applies each to a copy of the script and prints a kill table.

- `M*` own mutants, `R*` the review round 1 mutants R01..R15 (ported from patch form to sed against the current
  script): each MUST be killed by a scenario.
- `N*` review round 2 mutants N01..N10 (N07 and N10 are positive controls): each MUST be killed.
- `E*` equivalent (comment-only) control: MUST survive. If it is reported killed, the kill accounting is broken.
- `X*` review round 3 mutants X01..X05 (needle rule-set comparison, bad-case isolation, e8 case list, g-manifest
  coverage, e8 boundary class): each MUST be killed. X04 is adapted to the round-4 form of its target line. `E02`
  is the round-3 equivalent mutant X06 (spacing only): MUST survive. The suite also GENERATES per-rule scenarios
  from the script header, so a new rule without a needle case, or a needle that stops covering a rule, fails.
- `Y*` review round 4 mutants: Y01 (e8 right boundary `/` treated as a name character), Y02 (e8 `&&` turned into `||`),
  Y03 (the extra e8 needle cases dropped, adapted to the round-5 line): each MUST be killed. Y04 (the good e8 path
  needle case dropped) is still a follow-up.
