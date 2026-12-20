ok   T1 clean tree -> PASS (rc=0)
ok   T2 planted orphan -> FAIL (rc=1): the gate SEES an unreachable doc
ok   T3 orphan removed -> PASS again (the verdict tracks the tree)
ok   T4 absent root -> rc=2 (BLIND/SKIP), never PASS
ok   T5 ARTEFACT-CONTROL baseline honoured (clean tree, baseline 0 -> PASS; NOT proof of detection)

5 passed, 0 failed, 0 blind
