# Mutants for `scripts/review/pre_review_checklist.sh`

Each `*.sed` file is one replayable mutation: `sed -f <file> scripts/review/pre_review_checklist.sh`. The suite
`tests/test_pre_review_checklist.sh` applies each to a copy of the script and prints a kill table (a bare run is the baseline only; the mutant replay is `PRC_MODE=mutants`, shards `tests/test_pre_review_checklist_mutants_1.sh` to `_6.sh`).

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
- `Z*` review round 5 mutants Z01..Z11 (e8 boundary classes, bounds, first-occurrence-only, case-insensitive): each MUST be
  killed by the generated e8 table. `K*` design-review (round 6) mutants K01..K10, K13..K16, K18, K20: each MUST be killed
  (K08 non-overlapping search and K16 sanitizer dropping CR only by the extension table with a second name `ab-ab` and
  control-byte neighbours). `Q*` review round 6 mutants Q01..Q21 (boundary classes, position/window Q14, name case Q15, needle Q19, Q20): each MUST be killed. `W*` review round 7 mutants W01..W08 and `V*` own class mutants V01..V07 (search windows 255/300/1000/4000, occurrence caps 2/3/4, first-and-last only, early exit, long paths skipped, name case folds, locale classes): each MUST be killed. `E03..E06` are K11, K12, K17, K19 registered as EQUIVALENT controls (MUST survive): K12 `"" !~
  class` is true; K17 `[[:alnum:]]` equals the class under `LC_ALL=C`; K19 the paths file is tab-free after sanitizing, so
  `$1` equals `$0`; K11 removes `LC_ALL=C` from the export line: the suite exports `LC_ALL=C` to the script, so its survival says nothing about the claim; the equivalence was measured ONCE by the round-6 reviewer (script run with LC_ALL unset and LANG=en_US.UTF-8, gawk 5.3.2, matches the oracle on all tables) and is UNCONFIRMED for other awks and locales. Y03 and Y04 are needle mutants and no table can kill them; Y03 is killed by the needle scenarios.
