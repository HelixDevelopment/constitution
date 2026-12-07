# v74 — LLM Catalog verification loop: re-verified state, the exact v74 commands, and the defect that must be fixed first

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-07 |
| Last modified | 2026-12-07T18:23:49Z |
| Status | active |
| Scope | read-only preparation. Nothing in `/mnt/DATA1TB/projects/llm_catalog` was modified and **its update was not run**. Measurements only; the two CI stage runs write solely to the project's own `/mnt/DATA7TB` cache. |
| Supersedes | the *status* (not the text) of `P7_llm_catalog_live_test.md` findings **I1**, **I5** and **I8** as of 2026-12-06. |

This is the operational runbook for making `llm_catalog` pick up the next release once we tag it, plus a
re-measurement of what that loop can and cannot prove.

**It does not re-derive the defects.** `P7_llm_catalog_live_test.md` (revision 3) already named them; this
document *cites* them, records which are still open **today**, and adds the post-tag command sequence and a
measured assessment of the consumer's own test suite (§11.4.227 extend-don't-restate; §11.4.214 links-not-mints).
Where the two disagree, this document is the newer measurement.

---

## 1. The loop, in one paragraph

`llm_catalog` consumes this constitution as a git submodule at `submodules/constitution`, pinned to a commit
recorded in the parent repository's gitlink. It advances that pin with **this submodule's own updater**,
`submodules/constitution/scripts/update_constitution.sh` (llm_catalog ships no updater of its own). The vendored
copy is byte-identical to `scripts/update_constitution.sh` at canonical HEAD `1cc641dc`:

```console
$ sha256sum <constitution>/scripts/update_constitution.sh \
            /mnt/DATA1TB/projects/llm_catalog/submodules/constitution/scripts/update_constitution.sh
3020ad025d1940d28311b54751d2ebe7f50e7f18bc7cf41a2b9a42dee0b833c9  <constitution>/scripts/update_constitution.sh
3020ad025d1940d28311b54751d2ebe7f50e7f18bc7cf41a2b9a42dee0b833c9  .../llm_catalog/submodules/constitution/scripts/update_constitution.sh
```

So the loop exercises the updater we ship: a defect in it is a defect in the loop, and a fix lands once in the
constitution and reaches the consumer on the next update.

---

## 2. Re-measured state (2026-12-07)

### 2.1 Four pin states

| # | Location | Commit | `git describe` |
| --- | --- | --- | --- |
| 1 | Committed gitlink (parent `HEAD`) | `d24ed403e6d42e489ac6c8bfa8f0afcfb1793823` | — |
| 2 | Index gitlink (staged) | `6880453a6b19398bf87fa25dd3ba67c89e2f2307` | `helixconstitution-v73.8-440-g6880453a6` |
| 3 | Applied (submodule checkout `HEAD`) | `6880453a6b19398bf87fa25dd3ba67c89e2f2307` | `helixconstitution-v73.8-440-g6880453a6` |

```console
$ git ls-tree HEAD submodules/constitution
160000 commit d24ed403e6d42e489ac6c8bfa8f0afcfb1793823	submodules/constitution
$ git ls-files -s submodules/constitution
160000 6880453a6b19398bf87fa25dd3ba67c89e2f2307 0	submodules/constitution
$ git -C submodules/constitution rev-parse HEAD
6880453a6b19398bf87fa25dd3ba67c89e2f2307
$ git status --short -- submodules/constitution
M  submodules/constitution
```

Pins (2) and (3) agree; pin (1) is older. The project carries an **uncommitted, staged** bump
`d24ed403 → 6880453a` — the same class recorded as **I8** on 2026-12-06, which is therefore **still open**.
The pin has meanwhile advanced from `52248269` (the value recorded in `P7_llm_catalog_live_test.md`, revision 3)
to `6880453a`, i.e. 162 further commits, while the *committed* gitlink moved too and still lags the index.

Consequences: `git status` is dirty, and a fresh clone gets `d24ed403` while this machine runs `6880453a` — the
applied pin is not the recorded pin (§11.4.299). It must be committed and pushed (§4 step 1).

Both recorded gitlinks are **ancestors** of the checkout (the "recorded-older" / safe class), so the updater
will not refuse with exit 3:

```text
d24ed403e6d42e489ac6c8bfa8f0afcfb1793823  date=2026-12-06 10:25:33 +0100  ANCESTOR-OF-CHECKOUT
6880453a6b19398bf87fa25dd3ba67c89e2f2307  date=2026-12-06 11:36:02 +0100  ANCESTOR-OF-CHECKOUT
```

### 2.2 The checkout is 22 commits behind `main`

```console
$ git -C submodules/constitution rev-list --count HEAD..origin/main   # in origin/main, not in HEAD
22
$ git -C submodules/constitution rev-list --count origin/main..HEAD   # in HEAD, not in origin/main
0
```

**22 behind, 0 ahead** — the earlier claim, confirmed.

### 2.3 The updater's target is the newest *release tag*: `v73.8`

```console
$ git tag --list 'helixconstitution-v*' | sort -V | tail -2
helixconstitution-v73.7
helixconstitution-v73.8
$ git rev-list --count helixconstitution-v73.8..HEAD
440
```

`v73.8` is an ancestor of the checkout by 440 commits. llm_catalog configures exactly **one** remote,
`origin = ssh://git@codeberg.org/HelixDevelopment/constitution.git` — not the constitution's ten.

### 2.4 `--check` re-run first-hand: it says "no" while 22 commits behind

```console
$ bash submodules/constitution/scripts/update_constitution.sh --check
[update-constitution] project: /mnt/DATA1TB/projects/llm_catalog
[update-constitution] submodule: submodules/constitution
[update-constitution] before: 6880453a6b19398bf87fa25dd3ba67c89e2f2307
[update-constitution] target: helixconstitution-v73.8 = 7fa68731e2bf9263973011f8c4a044c8d8c83518
UPDATE_AVAILABLE=no
[update-constitution] already up to date: current 6880453a... is ahead of helixconstitution-v73.8
    (exit 0)
```

**`UPDATE_AVAILABLE=no`, exit 0, while the pin is 22 commits behind `main`.** The earlier claim holds. Its
"applied = `5224826`" detail no longer does — the pin has moved to `6880453a` (§2.1), which is why this document
re-measured rather than quoting.

---

## 3. The defect to fix FIRST — I1, still open

`P7_llm_catalog_live_test.md` §I1 already named this on 2026-12-06
("`update_constitution.sh` targets a stale release tag and can never see upstream `main`"). **Re-measured
2026-12-07: it is unchanged and still open.** Naming it again would be a restatement; recording that it survived
a day, a 162-commit pin advance and a code review is the new fact.

### 3.1 The faulty code

Target resolution is **tag-only** (`scripts/update_constitution.sh`, lines 349 and 551–557):

```bash
349: HI_RELEASE_TAG_RE='^helixconstitution-v(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*))*$'
551: if [ -n "$REF" ]; then TARGET="$REF"
552: else
553:   TARGET="$(printf '%s' "$RTAGS" | awk '{ print $1 }' | grep -E "$HI_RELEASE_TAG_RE" | sort -u | sort -V | tail -n 1)"
554:   [ -n "$TARGET" ] || TARGET="origin/main"
556: RES="$(hi_resolve_ref_in "$SUB" "$TARGET" "$RTAGS")" || die 3 "target $TARGET not found after fetch"
557: TSHA="${RES#* }"
```

`origin/main` is consulted **only when no release tag exists at all**. Whenever any tag matches, the target is
the newest tag and `main` is never looked at. The staleness decision then compares the checkout to that tag and,
finding the tag an ancestor, declares the pair current (lines 618–621):

```bash
618: if [ -z "$RESUME" ] && hi_gx -C "$SUB" merge-base --is-ancestor "$TSHA" "$CUR"; then
619:   [ "$CHECK" = 1 ] && echo "UPDATE_AVAILABLE=no"
620:   say "already up to date: current $CUR is ahead of $TARGET"; exit 0
```

### 3.2 Why that is a lie about staleness

"current … is **ahead of** `helixconstitution-v73.8`" is *true*, and is printed as though it settled whether the
checkout is current. It does not. Between two tags `main` moves, so *"ahead of the newest tag"* and *"behind
`main`"* are both true at once in every active development window — exactly llm_catalog's state: 440 ahead of
`v73.8`, 22 behind `main`.

The updater's own header documents this as intended:

> `LIMITS: … a submodule HEAD that is AHEAD of the target with an older recorded gitlink is only reported
> (NOTE), never staged`

"Reported, never staged" is defensible. **Reporting it as `UPDATE_AVAILABLE=no` is not**, because that printed
line is the contract every wrapper, gate and human reads, and `no` reads as "nothing to do".

### 3.3 Why it blocks a trustworthy "zero issues" verdict

Any loop that calls `--check` and treats `UPDATE_AVAILABLE=no` as "consumer is current" is **structurally
incapable** of noticing this drift. It will report a clean zero-issue result for a consumer 22 commits — or,
after more work, arbitrarily many commits — behind. That is the §11.4 PASS-bluff shape at the loop layer: not a
failing check but a check whose *pass* means nothing. It is also self-concealing: the one moment the loop most
needs to fire (work on `main`, tag not yet cut) is precisely when `--check` answers `no`.

It also makes §11.4.299(H) ("the constitution submodule itself is always the latest upstream `main`")
unreachable through the sanctioned path.

### 3.4 Fix, and the interim workaround

Smallest correct change:

1. Resolve **both** candidates — newest release tag and the remote's `main` — and compare the checkout to each.
2. `UPDATE_AVAILABLE=yes` when the checkout is an ancestor of **either**, naming which.
3. Report behind-`main` separately from behind-tag, e.g.
   `UPDATE_AVAILABLE=no (ahead of helixconstitution-v73.8, behind origin/main by 22)`, so the two facts can
   never again collapse into one word.
4. Leave the refusal guards untouched (no force, no reset, the `main`-containment checks).

**Until that lands, the only correct invocation passes the target explicitly with `--ref`**, which bypasses the
faulty branch entirely (`if [ -n "$REF" ]`). That is why every command in §4 names a ref.

Note the sibling tool is *not* a substitute: **I2** (still open) records that
`scripts/sync/verify_constitution_latest.sh` reports `NOT-LATEST` for a provably-correct pin because it counts the
constitution's uninitialised nested submodules — a §11.4.201(1) false-positive refusal. Today neither the
updater's `--check` nor that verifier can be trusted alone; §4 step 3 measures the distance directly instead.

---

## 4. Exact command sequence once v74 is tagged

All commands run from `/mnt/DATA1TB/projects/llm_catalog`. Stop on the first non-zero exit. `--ref` is **always**
given (§3.4).

### Step 0 — prerequisite: the tag must exist **on codeberg**

`hi_remote_tags_of` reads tag truth from the remote with `ls-remote --tags`, so a local-only tag is invisible,
and `on_remote` refuses a commit no remote advertises:

```bash
hi_remote_tags_of() {
  HI_GX_TIMEOUT=60 hi_gx -C "$1" ls-remote --tags "$2" 2>/dev/null \
    | awk '$2 !~ /\^\{\}$/ { n = $2; sub(/^refs\/tags\//, "", n); print n, $1 }'
}
```

llm_catalog has one remote, `origin` = codeberg. **Publish the v74 tag to all ten upstreams and confirm codeberg
carries it** before step 1:

```bash
# in the constitution repo, not llm_catalog
git ls-remote --tags codeberg 'refs/tags/helixconstitution-v74'
```

Empty output means every later step silently re-targets `v73.8` again.

### Step 1 — settle the staged pin (I8, §2.1)

```bash
cd /mnt/DATA1TB/projects/llm_catalog
git status --short -- submodules/constitution       # expect: M  submodules/constitution
git add -- submodules/constitution                  # already staged; explicit for clarity
git commit -m "chore(constitution): record pin 6880453a (staged, previously uncommitted)" -- submodules/constitution
git push origin HEAD
git ls-remote origin refs/heads/main                # read back (§11.4.299)
```

llm_catalog has **no sanctioned commit wrapper** (recorded as I10), so a direct `git commit` is the only path
there — noted as a consumer-side gap, not solved here.

### Step 2 — confirm the consumer is clean and its checkout is on a remote

```bash
git -C submodules/constitution status --porcelain    # expect: empty (else exit 3)
git -C submodules/constitution rev-parse HEAD
```

### Step 3 — state the staleness honestly (never trust bare `--check`)

```bash
bash submodules/constitution/scripts/update_constitution.sh --check --ref helixconstitution-v74
# want: UPDATE_AVAILABLE=yes

# the measurement bare --check omits — run it yourself:
git -C submodules/constitution fetch --quiet --tags origin
git -C submodules/constitution rev-list --count HEAD..origin/main    # behind main
git -C submodules/constitution rev-list --count origin/main..HEAD    # ahead of main
```

Accept the loop only when `UPDATE_AVAILABLE=yes` **and** `behind-main` is the number you expect. A `yes` with a
surprising `behind-main` means the ref you passed is not the newest content.

### Step 4 — rehearsal

```bash
bash submodules/constitution/scripts/update_constitution.sh --dry-run --ref helixconstitution-v74
```

Prints the fast-forward plan, the commit count and whether the hook would run. Writes nothing (`--dry-run`
exits before `up_marker_set` / `checkout` / `add`).

### Step 5 — the real update

```bash
bash submodules/constitution/scripts/update_constitution.sh --ref helixconstitution-v74 --commit
```

With `--commit` and the hook enabled (the default) it performs, in order:

1. `git fetch --quiet --tags <remote>` per remote — **network required**; `--check` / `--dry-run` are **not**
   offline either (they fetch; they never move `HEAD`, a branch or the working tree).
2. Fast-forward guard: `merge-base --is-ancestor` from checkout → target **and** from each recorded gitlink →
   target. Any failure is `exit 3` and **nothing changes**.
3. Writes the marker `.git/helix-update-pending` (`"<target sha> <staged-before>"`).
4. `git -C submodules/constitution checkout --quiet --detach <TSHA>`.
5. Prints the log delta (≤20 lines) and the `CHANGELOG.md` headings added.
6. `git -C <root> add -- submodules/constitution` — **this is the pin bump**.
7. Runs `submodules/constitution/scripts/post_update_hook.sh` from the project root with `CONST_DIR`,
   `PROJECT_ROOT`, `CONSTITUTION_JEV_HOOK=off` (unless `--jev-hook`), and `--project-root` because the hook
   declares `HELIX_HOOK_CAPABILITIES: project-root` (verified).
8. `git -C <root> commit -m "chore(constitution): update submodules/constitution to <TARGET> (<sha12>)" -- submodules/constitution`
   — **locally only**; it prints `committed locally (not pushed)`.

Exit codes: `0` updated · `1` hook or checkout failed (**the update is kept**) · `2` usage · `3` blocked
(dirty, unpushed, diverged, network, not a submodule).

### Step 6 — publish the parent pin

The updater never pushes. §11.4.299 requires the parent's `main` on every declared upstream, read back:

```bash
cd /mnt/DATA1TB/projects/llm_catalog
git push origin HEAD
git ls-remote origin refs/heads/main          # must equal local HEAD
```

### Step 7 — prove the pin really moved

```bash
git -C /mnt/DATA1TB/projects/llm_catalog ls-tree HEAD submodules/constitution
git -C /mnt/DATA1TB/projects/llm_catalog ls-files -s submodules/constitution
git -C /mnt/DATA1TB/projects/llm_catalog/submodules/constitution rev-parse HEAD
git -C /mnt/DATA1TB/projects/llm_catalog/submodules/constitution rev-parse 'helixconstitution-v74^{commit}'
```

All four must agree. Anything else is the §2.1 three-pin split again.

`--no-hook` skips step 5.7 and `--jev-hook` sets `CONSTITUTION_JEV_HOOK=on`; neither changes the pin logic.
Do **not** use `--no-hook` to get past a failing gate — that is the bypass §11.4.234(D) forbids ("a recorded
deferral, not a bypass"). Run the hook and fix the finding.

---

## 5. What each command proves — and what it does not

| Command | Proves | Does **not** prove |
| --- | --- | --- |
| `--check --ref <tag>` → `yes` | the tag exists on a remote and contains the checkout | the checkout is current w.r.t. `main` |
| `rev-list --count HEAD..origin/main` | the true distance behind `main`, now | it will be zero after the update |
| `--dry-run` | the fast-forward is legal; commit count; whether the hook runs | that checkout or hook will succeed |
| real run `--commit` (exit 0) | checkout moved, gitlink staged, hook passed, commit created locally | that anything was pushed |
| the hook's gates | the ~17 constitution gates it names pass on this project | that llm_catalog's product works |
| `git push` + `ls-remote` read-back | the parent pin reached the upstream | that other upstreams have it |
| four-way SHA equality (step 7) | applied pin == recorded pin == tag | that the pin is *correct* for this project |
| `bash scripts/ci-local.sh` | §6 | §6 |

The key row: exit 0 from the update proves the **mechanism** worked. It proves nothing about whether the
consumer's code works — that needs its own suite, which has a gap (§6).

---

## 6. llm_catalog's own test suite: measured, and what a "zero issues" verdict is worth

The suite is `scripts/ci-local.sh` (`make ci` wraps it). **CI is local-only by operator decision** — there is no
hosted CI and none should be added. Nine stages:

```bash
readonly ALL_STAGES="fmt build vet test api-contract python-provider logo shellcheck phase1"
```

It is a genuinely anti-bluff-aware harness, and that matters for the verdict:

- `ST_PASS=0` and `ST_SKIP=78` are **different** statuses; the summary warns
  `SKIP means the check did not run; it is not evidence of a pass.`
- The verdict is worded `RESULT: PASS — every stage that ran passed.` — explicitly scoped to what **ran**.
- `stage_python_provider` **fails rather than skips** without `python3`, stating "a skipped stage proves nothing";
  it starts the real `provider.py` on a real Unix socket and runs `pkg/plugin` conformance against it.
- `stage_test` runs `go test ./... -count=1` (`-race` with `--race`); 59 `*_test.go` files.
- Disk safety is asserted before any Go command (`GOCACHE`/`TMPDIR`/`GOTMPDIR` redirected off the root
  filesystem, hard-fail if the redirect ever points at `/`).

### 6.1 Measured today on this host (pin `6880453a`)

`P7_llm_catalog_live_test.md` recorded `ci-local.sh` **exit 1**, with `go build`/`vet`/`test` failing, and traced
it to **I5** ("the constitution ships `package main` Go files that break every Go consumer's build" — four
tracked `.go` files under `docs/qa/proxy_eval_2026_12_05/`, no root `go.mod`, so `./...` descended into them).

**I5 is fixed.** At both the current pin `6880453a` and canonical HEAD `1cc641dc` there are **zero** tracked
`.go` files under `docs/qa/` (measured), and all eight non-`phase1` stages were re-run and pass:

| Stage | Result | Time |
| --- | --- | --- |
| gofmt | PASS | 0s |
| go build | PASS | 14s |
| go vet | PASS | 6s |
| go test (`./... -count=1`) | PASS | 32s |
| api contract drift | PASS | 3s |
| python reference provider conformance | PASS | 1s |
| readme logo (21/21 checks) | PASS | 5s |
| shellcheck | PASS | 1s |
| **phase1** | **SKIP** (off by default) | — |

So a default `make ci` today ends `RESULT: PASS — every stage that ran passed.` with `phase1` skipped.

### 6.2 Would a "zero issues" verdict be trustworthy?

**For what it covers: yes — measured, and better than the 2026-12-06 record.** **As a statement that the product
works end-to-end: no.** Four gaps, and they are structural, not incidental:

1. **The only live end-to-end test is off by default.** `phase1` drives a real multi-endpoint SMB scan needing
   live credentials and a reachable share; without `--phase1` it reports
   `SKIP: --phase1 was not given, so test_phase1.sh did NOT run` — "nothing was tested".
2. **`PASS` is scoped to stages that ran** — the harness says so itself, so "all stages green" composed from a
   default run silently drops `phase1`.
3. **No test-type breadth and no coverage floor** (§11.4.27 / §11.4.224): no load, chaos, security, performance,
   UI/UX suite, no HelixQA bank, no per-gate mutation pair, no measured coverage number. "Zero issues" here
   means unit + build + vet + one cross-language conformance + contract + logo + lint.
4. **Constitution-side gates cover only what is implemented**: 486 gate scripts exist and
   `scripts/gates/gate_ledger_deferrals.tsv` carries **633** registered deferral rows — honest, listed gaps
   (§11.4.227), but gaps, and no hook run closes them.

**Rule for the loop**: report `ci-local: PASS (8 stages ran, phase1 SKIPPED)` and never a bare `zero issues`.
A bare "zero issues" from `make ci` is a §11.4 PASS-bluff at the summary layer. To earn the stronger claim, add
`--phase1` with live credentials and state the remaining gaps as gaps.

---

## 7. Status of every precondition (2026-12-07)

| # | Precondition | Reference | State |
| --- | --- | --- | --- |
| 1 | §3.4 fix to tag-only target resolution | **I1** | **OPEN** — blocking; `--ref` is the workaround |
| 2 | Staged pin committed and pushed | **I8** | **OPEN** — still `M submodules/constitution`, now `d24ed403 → 6880453a` |
| 3 | Constitution `package main` Go files removed | **I5** | **FIXED** — 0 tracked `.go` under `docs/qa/`; all 8 stages PASS |
| 4 | Verifier usable as a second opinion | **I2** | **OPEN** — false-positive `NOT-LATEST` on a correct pin |
| 5 | Consumer commit wrapper | **I10** | **OPEN** — direct `git commit` is the only path |
| 6 | Pin advanced to v74 content (± §4 steps 3–7) | — | blocked on the v74 tag reaching codeberg |
| 7 | `--check` never trusted bare; `behind-main` measured directly | — | procedural; must be in the loop script |
| 8 | Verdict phrased with stage counts and `phase1` status | — | procedural |

Items 1, 2, 4 and 5 are constitution- or consumer-side and are why this is a **blocker report**, not a green
light. Item 3 is the one that closed since the previous audit.

---

## 8. What this document does not prove

- It does not prove any v74 release is good — it is a consumer-side intake plan.
- It does not prove llm_catalog's product works; §6 states that gap explicitly and does not close it.
- It did not execute the update, and modified nothing in `/mnt/DATA1TB/projects/llm_catalog`.
- The 22-commit distance and the eight stage results are **point measurements** (§11.4.273); re-measure them in
  the loop run rather than pasting these numbers into a later verdict.
