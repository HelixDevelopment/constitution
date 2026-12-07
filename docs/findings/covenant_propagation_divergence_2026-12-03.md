# CM-COVENANT-114-N-PROPAGATION — the ONE root cause

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-03 |
| Last modified | 2026-12-03T00:00:00Z |
| Status | active |
| Repo | `/home/milosvasic/Projects/constitution` |
| HEAD at investigation | `f489be50f2d6585251f9d686b383c896c8200bce` |
| HEAD at re-verification | `c1b82eac` (a parallel worker committed during the investigation; every core claim below re-confirmed identical at this HEAD) |
| Investigation mode | read-only (no commit, no fix applied, no force-push) |

## Verdict (read this first)

**The reported premise — "131 CM-COVENANT-114-N-PROPAGATION gates FAIL" — is FALSE at HEAD.**

Measured, every wrapper executed: **116 covenant propagation gates exist; 115 PASS; 1 FAIL.**

The single failure is `cm_covenant_114_167_propagation.sh`, and its root cause is **not** mirror
divergence. It is the last surviving **hand-rolled inline fork** of the gate family that never
adopted the shared engine `scripts/gates/lib/covenant_propagation_engine.sh`.

Re-confirmed at `c1b82eac`: 167 still `4 PRESENT, 43 POINTER-INHERITANCE-SKIP, **51 MISSING**` → FAIL;
231 still PASS; the fork is still 135 lines and still the only non-engine wrapper; 167 still has 0
data-pack rows. The root cause is stable across both HEs.

| Measurement | Value |
| --- | --- |
| Gate wrapper scripts matching `cm_covenant_*_propagation.sh` | **116** |
| — of which `cm_covenant_114_*_propagation.sh` | 115 |
| — of which `cm_covenant_12_9_propagation.sh` (§12.9 family) | 1 |
| **PASS (exit 0)** | **115** |
| **FAIL (exit 1)** | **1** → `cm_covenant_114_167_propagation` |
| Engine-backed wrappers (61 lines, delegate to the engine) | 114 |
| Non-engine-backed wrappers | **1** (`cm_covenant_114_167_propagation.sh`, **135 lines**) |
| Data-pack rows in `covenant_propagation_anchors.tsv` | 114 |
| Data-pack rows for 167 | **0 (absent)** |

## The ONE root cause

`scripts/gates/cm_covenant_114_167_propagation.sh` is a 135-line **standalone inline
implementation** (self-documented as "Modeled verbatim on `cm_covenant_114_162_propagation.sh`")
that does **not** source the shared engine. Every one of its 114 siblings is a 61-line thin wrapper
that ends in:

```
. "$_engine"
covenant_propagation_main "$GATE" "$@"
```

Proof of the fork — the only wrapper not sourcing the engine:

```
$ for f in scripts/gates/cm_covenant_114_*_propagation.sh; do
    grep -q "covenant_propagation_engine.sh" "$f" || echo "  $f"
  done
  scripts/gates/cm_covenant_114_167_propagation.sh  (lines=135)

$ wrapper line-count distribution
    114 61
      1 135
```

That single divergence produces **three** downstream defects, all one cause:

### Defect 1 — it ignores the consumer exclusion catalogue (this is the FAIL)

The engine reads `config/covenant_propagation_exclusions.tsv` (17 justified exclusion globs,
§11.4.224(E) fence) and folds each row into its `find … -prune` set. The 167 fork has a hardcoded
prune list only (`node_modules .git out build dist prebuilts external vendor target`) and never
reads the TSV.

Consequence — the two runs audit **materially different fleets**:

| | Carriers audited | MISSING |
| --- | --- | --- |
| `cm_covenant_114_231_propagation.sh` (engine) | **47** + 17 `⊘ EXCLUDED` rows | **0** |
| `cm_covenant_114_167_propagation.sh` (fork) | **99** | **51** |

```
$ bash scripts/gates/cm_covenant_114_167_propagation.sh | tail -2
CM-COVENANT-114-167-PROPAGATION: 4 PRESENT, 43 POINTER-INHERITANCE-SKIP, 51 MISSING (anchor 11.4.167) under /home/milosvasic/Projects/constitution
❌ CM-COVENANT-114-167-PROPAGATION: FAIL — 51 owned carrier(s) missing §11.4.167 anchor

$ bash scripts/gates/cm_covenant_114_231_propagation.sh | tail -2
CM-COVENANT-114-231-PROPAGATION: 4 single-block-PRESENT, 43 POINTER-INHERITANCE-SKIP, 0 MISSING/DUPLICATED, 0 DIVERGENT (anchor 11.4.231) under /home/milosvasic/Projects/constitution
✅ CM-COVENANT-114-231-PROPAGATION: PASS — every owned carrier carries exactly one byte-identical §11.4.231 block
```

**Attribution of all 51 misses — every one is a declared vendored/third-party exclusion:**

```
MISSING_total=51
explained_by_exclusion=51
UNEXPLAINED=0
```

Instrument self-validated with control needles (§11.4.273), because the exclusion globs are written
for **absolute** paths (`*/submodules/…`), which a first, relative-path attempt silently failed to
match — the classic false-null:

```
POS_control=[*/submodules/agentic-validation/*]     ← known-excluded path, matched
NEG_control=[]                                       ← fabricated path, correctly not matched
```

Representative misses, all inside excluded trees: 15× `submodules/open_design/*`, 5×
`submodules/claude_toolkit/submodules/ccusage/*`, 4× `submodules/verfix/*`, 2×
`submodules/llmctl/submodules/llama.cpp/*`, plus `agentic-validation`, `claude-video`, `donespec`,
`repo-proof`, `skill-doctor`, `verify`, `watch-skill`, `verification`, `superspec/examples`.

### Defect 2 — it matches a bare substring, not a block-start (a FALSE PASS that hides a real defect)

The fork's only test is `grep -qF "$ANCHOR" "$f"`. §11.4.227(B) requires counting **block-starts**
(structural), never a bare literal, and the engine implements exactly that plus a negative control
proving a mid-body citation must not match.

Measured per-file for anchor 167 in the four root mirror carriers:

| Carrier | literal `11.4.167` occurrences | **block-starts** | Fork's verdict | Engine's verdict would be |
| --- | --- | --- | --- | --- |
| `AGENTS.md` | 19 | **0** | ✅ PRESENT | ❌ MISSING |
| `CLAUDE.md` | 19 | **0** | ✅ PRESENT | ❌ MISSING |
| `GEMINI.md` | 19 | **0** | ✅ PRESENT | ❌ MISSING |
| `QWEN.md` | 19 | **0** | ✅ PRESENT | ❌ MISSING |
| `Constitution.md` (canon, not a scanned carrier) | 43 | **1** (line 10074, `### §11.4.167 — …`) | n/a | n/a |

The literal appears in the mirrors only inside **other** anchors' text (e.g. the §11.4.176 /
§11.4.187 / §11.4.195 blocks cite `§11.4.167` in their composes lists). **The §11.4.167 block was
never propagated to the four mirrors.** The fork's four green ticks are a §11.4.227(B) violation
hiding a genuine propagation gap — it fails for the wrong reason while passing for a wronger one.

### Defect 3 — no lockstep, no control needle, no duplication detection

The fork has no sha256 block comparison, no control-needle self-test, no `>1 block` duplication
detection, and no `2`-exit BLIND path for an unreadable environment. All are present in the engine.

Its paired §1.1 mutation test does pass — but it is a tautology: it plants and asserts the **bare
literal** ("a carrier MISSING the `11.4.167` literal"), so it validates the fork against its own
wrong definition, never against §11.4.227(B). It would keep passing if the block-start requirement
were deleted entirely (§11.4.115(F) unvalidated-instrumentation class).

## Hypothesis tested: "the mirrors DIVERGED, so every wrapper fails at once"

**Refuted.** Divergence would have to show as DIVERGENT lines and would hit all 115 wrappers
simultaneously. Measured:

1. **All 115 wrappers do not fail** — 114 pass.
2. **No gate reports a single DIVERGENT carrier.** The engine's summary line is
   `… 0 MISSING/DUPLICATED, 0 DIVERGENT` on every passing run.
3. **The full-block sha256 is identical across all four mirror carriers** for the anchors named in
   the brief, and for the other 112.

Anchor 231 — full-block sha256 per carrier (the engine's lockstep key):

| Carrier | block lines | sha256 |
| --- | --- | --- |
| `AGENTS.md` | 26 | `1403e52db295519e6c721dd7b7660722904337d945d3728d3e6c3085c8200019` |
| `CLAUDE.md` | 26 | `1403e52db295519e6c721dd7b7660722904337d945d3728d3e6c3085c8200019` |
| `GEMINI.md` | 26 | `1403e52db295519e6c721dd7b7660722904337d945d3728d3e6c3085c8200019` |
| `QWEN.md` | 26 | `1403e52db295519e6c721dd7b7660722904337d945d3728d3e6c3085c8200019` |

Anchor 287 — full-block sha256 per carrier:

| Carrier | block lines | sha256 |
| --- | --- | --- |
| `AGENTS.md` | 22 | `34db0953c999cb444cb6e5b1bc4d42a118f69b9a0d3463b520e08e48662e26fa` |
| `CLAUDE.md` | 22 | `34db0953c999cb444cb6e5b1bc4d42a118f69b9a0d3463b520e08e48662e26fa` |
| `GEMINI.md` | 22 | `34db0953c999cb444cb6e5b1bc4d42a118f69b9a0d3463b520e08e48662e26fa` |
| `QWEN.md` | 22 | `34db0953c999cb444cb6e5b1bc4d42a118f69b9a0d3463b520e08e48662e26fa` |

Anchor 167 — the divergence-free but genuinely absent block:

| Carrier | block lines | sha256 |
| --- | --- | --- |
| `AGENTS.md` | **0** | *(EMPTY — no block)* |
| `CLAUDE.md` | **0** | *(EMPTY — no block)* |
| `GEMINI.md` | **0** | *(EMPTY — no block)* |
| `QWEN.md` | **0** | *(EMPTY — no block)* |

Note on scope: `Constitution.md` is **not** a scanned carrier — it is the canon. The engine's
lockstep comparison is **4-way among the mirrors** (`AGENTS/CLAUDE/GEMINI/QWEN`), each carrying a
compact restatement of the canonical anchor. So "byte-identical" is required across mirrors only,
never mirror-vs-canon (whose head forms legitimately differ: `### §11.4.N` in the canon vs
`**§11.4.N` in the mirrors).

## Where the "131" figure cannot come from

- 116 wrappers exist, not 131.
- 115 pass; only 1 fails.
- The failure count is `51`, not `131`.
- The behaviour is **cwd-independent** — running from `/tmp` with absolute paths gives the identical
  51-MISSING result, so it is not a default-scan-root artifact.
- `config/covenant_propagation_exclusions.tsv` **is git-tracked** (`git ls-files` resolves it,
  introduced in `a0609ec2`), so a clean clone at HEAD reproduces 115 PASS / 1 FAIL. The "all gates
  fail" state cannot be produced by a missing exclusions file at HEAD.

*(A stale-carrier-list mode exists — `COVENANT_PROPAGATION_CARRIERS` — but it fails closed with
exit 2 / BLIND, never as 131 exit-1 FAILs, so it is not the source either.)*

## Recommended fix: **(c) BOTH** — and the order matters

Neither "regenerate mirrors" alone nor "fix the engine" alone is correct. The engine is sound and
needs no change; 167 never uses it, and 167's block is genuinely missing from the mirrors.

**Step 1 — eliminate the fork (§11.4.251 / §11.4.227(A)).**
Replace `scripts/gates/cm_covenant_114_167_propagation.sh` (135 lines) with the standard 61-line
delegating wrapper, byte-pattern-identical to its 114 siblings:

```
ANCHOR="11.4.167"  →  GATE="CM-COVENANT-114-167-PROPAGATION"
…
. "$_engine"
covenant_propagation_main "$GATE" "$@"
```

**Step 2 — add the missing data-pack row.** The engine hard-errors (exit 2) on a gate name absent
from the pack, and **167 has no row** (`grep -c '114-167' covenant_propagation_anchors.tsv` → `0`,
against 114 existing rows). Add:

```
CM-COVENANT-114-167-PROPAGATION<TAB>11.4.167
```

**Step 3 — regenerate the mirror blocks (this is the "regenerate mirrors" half, and it is REAL).**
Author the §11.4.167 compact block into `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`, `QWEN.md`, in the
same `**§11.4.167 — …**` compact form the other 114 anchors use, byte-identical across the four —
sourced from the canonical block at `Constitution.md:10074` (`### §11.4.167 — Big-work-item feature
work-stream lifecycle …`). No generator currently writes these mirror blocks (checked:
`scripts/anchors/constitution_generate.py` writes per-group `docs/anchors/*` files and the YAML
index, **not** the four root carriers), so this step is authored once and thereafter enforced by the
engine's lockstep.

**Step 4 — fix the 167 mutation test's fixtures** to plant/assert a **block-start** rather than the
bare literal, so the §1.1 proof stops being a tautology (§11.4.115(F)).

### Expected outcome after the fix

Step 1+2 alone will **still FAIL 167**, but correctly: with the engine's block-start semantics the
four root mirrors report `0 block-starts` → `4 MISSING` and `0 MISSING` on the excluded vendor
trees (replacing today's 51 false misses). Only after Step 3 does 167 PASS. That is the right
schedule: adopt the correct instrument first, then satisfy it.

| State | 167 verdict | MISSING |
| --- | --- | --- |
| Today (fork) | FAIL | 51 — all vendored/third-party false positives; 4 real mirror gaps **masked as PASS** |
| Steps 1+2 (engine) | FAIL | 4 — the genuine §11.4.227(B) mirror gaps |
| Steps 1–3 | **PASS** | 0 |

### Non-fixes rejected

- **Adding vendor globs to the fork's hardcoded prune list** — entrenches the fork; the exclusions
  are consumer DATA per §11.4.35 and must stay in the TSV, and 114 siblings already honour them.
- **Deleting the 51 third-party carriers** — destroys upstream repositories' own agent guidance.
- **Changing the engine** — no evidence of an engine defect. All 114 engine-backed gates and the
  §12.9 sibling pass, and the engine's own control needles fire correctly.
- **Lowering 167 to a pointer-inheritance skip** — the four root mirrors are authored governance
  carriers, not `## INHERITED FROM` pointer consumers, so the skip predicate correctly refuses them.

## Reproduction (verbatim commands, all read-only)

```bash
cd /home/milosvasic/Projects/constitution

# 1. The two gates named in the brief
bash scripts/gates/cm_covenant_114_231_propagation.sh; echo "EXIT=$?"   # PASS,  EXIT=0
bash scripts/gates/cm_covenant_114_287_propagation.sh; echo "EXIT=$?"   # PASS,  EXIT=0

# 2. Full family sweep (116 gates)
for f in scripts/gates/cm_covenant_*_propagation.sh; do
  b=$(basename "$f" .sh); out=$(bash "$f" 2>&1); rc=$?
  printf '%s\t%s\n' "$b" "$rc"
done | awk -F'\t' '{t++; if($2==0)p++; else{print "FAIL: "$1; f++}} END{print "TOTAL="t" PASS="p" FAIL="f+0}'
# → TOTAL=116 PASS=115 FAIL=1   (FAIL: cm_covenant_114_167_propagation)

# 3. The fork
for f in scripts/gates/cm_covenant_114_*_propagation.sh; do
  grep -q "covenant_propagation_engine.sh" "$f" || echo "NOT-ENGINE: $f"
done
# → NOT-ENGINE: scripts/gates/cm_covenant_114_167_propagation.sh

# 4. Block-start vs bare literal for 167 in the mirrors
for f in AGENTS.md CLAUDE.md GEMINI.md QWEN.md; do
  printf '%-12s literals=%s blockstarts=%s\n' "$f" \
    "$(grep -oF '11.4.167' "$f" | wc -l)" \
    "$(grep -cE '^(\*\*§11\.4\.167([^0-9]|$)|### §11\.4\.167([^0-9]|$)|- §11\.4\.167([^0-9]|$))' "$f")"
done
# → every carrier: literals=19 blockstarts=0

# 5. Data-pack binding
grep -c '114-167' scripts/gates/covenant_propagation_anchors.tsv   # → 0
```

## Honest boundary (§11.4.6)

- This investigation is **read-only**. No fix was applied, nothing was committed, no branch was
  published, nothing was force-pushed.
- Findings are for **this HEAD** (`f489be5`, re-verified at `c1b82eac`) on **this checkout**. A checkout with a
  partially-initialised submodule tree, or a divergent working tree, can produce a different carrier
  set — but not 131 exit-1 failures, per the fail-closed analysis above.
- The "131" premise could not be reproduced by any of the modes tested (repo root, foreign cwd, full
  sweep, tracked-exclusions check). I record it as **UNCONFIRMED: the origin of the number 131** — I
  did not find a measurement that yields it, and I will not guess one.
- Vendor-exclusion attribution was verified with positive **and** negative control needles after an
  initial relative-path attempt produced 49 false "unexplained" paths; that first result was an
  instrument error (§11.4.201(6) false-null), corrected before drawing any conclusion.
- `Constitution.md`'s 43 literal occurrences and 1 block-start were measured directly; the canon's
  `### §11.4.N` heading form is intentionally not scanned as a carrier.
