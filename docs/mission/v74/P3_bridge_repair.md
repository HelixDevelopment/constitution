# v74 P3 SPEC TOOLING — Speckit ↔ Superpowers bridge repair

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:09:35Z |
| Status | active |

## Table of contents

- [Verdict](#verdict)
- [Root cause of the headline 0/7 — the instrument, not the extensions](#root-cause-of-the-headline-07-the-instrument-not-the-extensions)
- [What I actually ran (the (A) half)](#what-i-actually-ran-the-a-half)
  - [On the question "do the speckit-* extensions ship from `submodules/superspec`?"](#on-the-question-do-the-speckit--extensions-ship-from-submodulessuperspec)
- [Before / after (verbatim)](#before-after-verbatim)
- [Instrument defects found and fixed (both observed RED first)](#instrument-defects-found-and-fixed-both-observed-red-first)
- [Remaining blockers — exact operator action + proving command](#remaining-blockers-exact-operator-action-proving-command)
  - [Check 6 — `superb` extension (BLOCKED-EXTERNAL, needs a decision, not just a command)](#check-6-superb-extension-blocked-external-needs-a-decision-not-just-a-command)
  - [Check 7 — Helix LLM Gateway on `https://localhost:8443` (BLOCKED-EXTERNAL)](#check-7-helix-llm-gateway-on-httpslocalhost8443-blocked-external)
  - [Check 8 — llama.cpp RPC backend (BLOCKED-EXTERNAL, host provisioning)](#check-8-llamacpp-rpc-backend-blocked-external-host-provisioning)
- [Findings recorded and deliberately NOT fixed](#findings-recorded-and-deliberately-not-fixed)
- [Evidence index](#evidence-index)
- [What this does NOT prove](#what-this-does-not-prove)

## Verdict

`validate_bridge.sh` went from **0/7 to 4/7** evaluable checks with the **same command, no flags**.
The headline `0/7` was **not** seven missing extensions: it was one instrument defect measuring a
directory that contains no project. Four checks are now wired and PASS; three remain genuinely
absent and are classified below, each with the exact operator action and the command that would
prove it.

| # | Check | Before | After | Class | Evidence |
| --- | --- | --- | --- | --- | --- |
| 1 | SuperBridge MCP health-check | DROPPED | DROPPED | not evaluable | L5 does not exist as software (T-B1.01/T-B3.01); a check that can never pass on any host is dropped, not failed |
| 2 | `speckit-specify` loads | FAIL | **PASS** | (A) wired now | `.claude/skills` carries a well-formed `SKILL.md` |
| 3 | `speckit-plan` loads | FAIL | **PASS** | (A) wired now | same |
| 4 | `speckit-tasks` loads | FAIL | **PASS** | (A) wired now | same |
| 5 | `superspec status` (scope-narrowed) | FAIL | **PASS** | (A) wired now | `commands/status.md` present; `specify extension list --json` → superspec `enabled: true` |
| 6 | `superb check` on constitution files | FAIL | FAIL | (B) BLOCKED-EXTERNAL | extension genuinely absent from the whole tree (control-needled); HIGH-risk third-party needing an operator vetting decision |
| 7 | Helix LLM Gateway reachable | FAIL | FAIL | (B) BLOCKED-EXTERNAL | nothing serves `:8443`; no gateway binary/unit/compose artifact anywhere in this repo |
| 8 | llama.cpp RPC backend | FAIL | FAIL | (B) BLOCKED-EXTERNAL (host provisioning) | source **is** vendored, but the binary must be built **and** run; also had an instrument defect, **fixed** below |

Score: **0/7 → 4/7**. Nothing below claims a check passes that does not.

## Root cause of the headline 0/7 — the instrument, not the extensions

`validate_bridge.sh` (and `probe_bridge_layers.sh`) derived the default root as a literal
`$SELF_DIR/../../..`. That assumes the **submodule** layout (`<consumer>/constitution/scripts/...`).
This repo is used **standalone**, so the literal resolved to `/home/milosvasic/Projects` — the
workspace directory that *holds* the repository. Measured on that directory:

```
$ git -C /home/milosvasic/Projects rev-parse --show-toplevel
fatal: not a git repository (or any of the parent directories): .git
$ ls -d /home/milosvasic/Projects/.claude /home/milosvasic/Projects/.specify
ls: cannot access ...: No such file or directory
```

No VCS, no `.specify`, no `.claude`, no skills — so checks 2–5 were failed for the absence of
skills in a directory that has none, and the run printed a confident `0/7`. The same validator at
the **real consumer** root (`/mnt/DATA1TB/projects/llm_catalog`, which carries
`submodules/constitution`) measured **4/7 all along**. This is a false null (§11.4.273): a zero
produced because the instrument could not see, reported as a finding.

**Fixed** by reusing the repository's existing resolver rather than inventing one (§11.4.74) —
`scripts/lib/default_scan_root.sh` → `cm_default_scan_root`, documented at
`docs/scripts/default_scan_root.md`, which answers exactly this question: the consumer superproject
when the canon is a submodule, else the canon repository itself. Verified at both sites:

```
standalone: /home/milosvasic/Projects/constitution
consumer:   /mnt/DATA1TB/projects/llm_catalog
```

An unresolvable root is now also announced on **stderr** (never suppressed by `--quiet`), so the
instrument cannot again present a null as a finding.

## What I actually ran (the (A) half)

All installs are of software that really exists — the `specify` CLI 1.0.7.dev0 is installed on the
host and scaffolds from templates bundled inside the package (offline), and superspec is the pinned
submodule already in the tree. No software was invented.

```bash
# 0. §9 safety: backup + control-needle hashes of the governance files
cp -a .claude /tmp/p3_bridge_backup_.../claude ; sha256sum Constitution.md CLAUDE.md AGENTS.md .claude/settings.local.json

# 1. spec-kit core → .specify/ + the 10 speckit-* skills (checks 2-5)
specify init --here --force --non-interactive --integration claude

# 2. superspec (L3) registered from the PINNED submodule, not from the network
specify extension add ./submodules/superspec --dev

# 3. replace the 14 MB copy the CLI writes with a reference to the pinned submodule
#    (.specify/extensions/superspec -> ../../submodules/superspec) — one source of truth (§11.4.177)
rm -rf .specify/extensions/superspec && ln -s ../../submodules/superspec .specify/extensions/superspec
```

**Non-destructive, proven in a sandbox before touching the repo.** `specify init` into a sandbox
that already had a symlinked skill and a `settings.local.json` left the symlink intact, left the
settings byte-identical, and created no `CLAUDE.md`/`.gitignore` edits:

```
alpha -> /tmp/specclob.../myskills/alpha        (unchanged after init)
{"enabledMcpjsonServers":["jev"]}               (unchanged after init)
```

On the real tree, the control needle passed after init: `sha256sum -c` → all four governance files
`OK` (Constitution.md, CLAUDE.md, AGENTS.md, `.claude/settings.local.json`).

**The multi-megabyte copy is not kept.** `specify extension add --dev` writes a 14 MB duplicate of
the submodule; replacing it with a relative symlink to the pinned checkout preserves a single source
of truth, and the CLI still reads it correctly:

```json
{"id":"superspec","name":"Superpowers Bridge","version":"1.0.2","enabled":true,
 "provides":{"commands":5,"templates":5,"scripts":0,"hooks":3}}
```

### On the question "do the speckit-* extensions ship from `submodules/superspec`?"

**No — and this matters for the next phase.** `submodules/superspec` provides the five
`speckit.superspec.*` commands (status, brainstorm, tasks, execute, review), five enhanced templates
and three hooks. It does **not** provide `speckit-specify` / `speckit-plan` / `speckit-tasks`; those
come from **spec-kit core** (frontmatter `author: github-spec-kit`, `source: templates/commands/*.md`)
— i.e. from the `specify` CLI, already vendored in `submodules/claude_toolkit/.claude/skills/`.

## Before / after (verbatim)

**BEFORE** — default invocation, `HEAD 3be2181c`, 2026-12-05T21:59:13Z:

```
   root: /home/milosvasic/Projects
   [FAIL] check 2: speckit-specify extension loads — no consumer directory (.claude/skills, .kimi-code/skills) has a speckit-specify/SKILL.md
   [FAIL] check 3: speckit-plan extension loads — no consumer directory ... has a speckit-plan/SKILL.md
   [FAIL] check 4: speckit-tasks extension loads — no consumer directory ... has a speckit-tasks/SKILL.md
   [FAIL] check 5: superspec status returns valid JSON ... — commands/status.md present=no; superspec enabled=false
   [FAIL] check 6: superb check passes on constitution files — superb is NOT installed on this host
   [FAIL] check 7: Helix LLM Gateway reachable — curl to https://localhost:8443/ did not complete a round-trip (rc=7, http_code=000)
   [FAIL] check 8: llama.cpp RPC backend health-check — rpc-server not running
   ─────────────────────────────────────────
   0/7 EVALUABLE CHECKS PASSED (1 check DROPPED — see check 1) — bridge NOT fully ready
== validate_bridge.sh: FAIL (0/7) ==
```

**AFTER** — same command, no flags, 2026-12-05T22:09:13Z:

```
   root: /home/milosvasic/Projects/constitution
   [PASS] check 2: speckit-specify extension loads — SKILL.md present + well-formed in: .claude/skills
   [PASS] check 3: speckit-plan extension loads — SKILL.md present + well-formed in: .claude/skills
   [PASS] check 4: speckit-tasks extension loads — SKILL.md present + well-formed in: .claude/skills
   [PASS] check 5: superspec status returns valid JSON ... — commands/status.md present; 'specify extension list --json' shows superspec enabled=true
   [FAIL] check 6: superb ... — superb is NOT installed on this host
   [FAIL] check 7: Helix LLM Gateway reachable — ... (rc=7, http_code=000)
   [FAIL] check 8: llama.cpp RPC backend health-check — rpc-server not running
   ─────────────────────────────────────────
   4/7 EVALUABLE CHECKS PASSED (1 check DROPPED — see check 1) — bridge NOT fully ready
== validate_bridge.sh: FAIL (4/7) ==
```

**Cross-check at the real consumer** (`--root /mnt/DATA1TB/projects/llm_catalog`): the same 4/7, the
same four checks passing — the two roots now agree, which is the point.

## Instrument defects found and fixed (both observed RED first)

Repairing the bridge meant repairing the two ways the *measuring device* lied about it. Both were
written test-first: the new case was observed failing before the fix, and the suite is the §1.1 pair.

**1. Default root measured a non-project.** New case `DEFAULT-ROOT` (run with no `--root` from a
foreign cwd; asserts the resolved root carries VCS + project scaffolding). RED:
`resolved root='/home/milosvasic/Projects', which has no .git and no project scaffolding`.
GREEN after the resolver change.

**2. Check 8 could not see the binary it is about.** The llama.cpp this repo vendors is
`submodules/llmctl/submodules/llama.cpp`, whose binary lands at `build/bin/rpc-server` — **seven**
components below the root. The check searched `-maxdepth 6`, so it was *structurally incapable* of
finding it. Proven with a fixture, not by reading:

```
=== depth from ROOT ===
ROOT/submodules/llmctl/submodules/llama.cpp/build/bin/rpc-server
=== validator's own predicate (-maxdepth 6) ===
found=''
=== with -maxdepth 10 ===
ROOT/submodules/llmctl/submodules/llama.cpp/build/bin/rpc-server
```

New case `check-8 DEPTH` plants that binary at exactly that depth **and starts a real process whose
command line carries the basename**, so only the search depth can decide the verdict. RED: `check 8
got 'FAIL'`. Fixed to `-maxdepth 10` (measured cost of the wider walk: 0.13 s → 0.23 s). GREEN.

Full suite after all fixes: **`validate_bridge.sh L4-uninstall mutation: PASS (8/8 cases)`**
(golden-good, M1 uninstall, negative control, REL-CWD, check-8 DEPTH, SKILL INTEGRITY, DEFAULT-ROOT,
real-host run).

**3. A defect I introduced, caught, and guarded — 5 dangling skill shims.** Registering superspec by
*reference* (a relative symlink to the pinned submodule) instead of the CLI's 14 MB copy is the right
shape (§11.4.177, one source of truth), but the CLI generates five `speckit-superspec-*` skill shims
*inside the copy* at `.specify-dev/agent-commands/claude/`, so swapping the copy for a symlink left
them **dangling** — a skill directory that exists while its `SKILL.md` cannot be read. Worse: **check
5 still reported PASS throughout**, so the validator could not see it. A broken skill is worse than an
absent one, because an agent is offered a capability that cannot load.

Measured, before the repair:

```
DANGLING speckit-superspec-brainstorm   DANGLING speckit-superspec-execute
DANGLING speckit-superspec-review      DANGLING speckit-superspec-status
DANGLING speckit-superspec-tasks
$ diff -rq <cli-copy> submodules/superspec
Only in <cli-copy>: .specify-dev          # 20 K, 5 generated SKILL.md — the whole difference
```

The copy differed from the pinned submodule by **exactly those 20 K of generated shims**, so the fix
keeps the reference *and* materialises the output: the 20 K is re-homed under
`.specify/generated/agent-commands/claude/` and the five skill shims point there.

```
resolving=15 dangling=0        # 10 spec-kit core + 5 superspec, all loadable
```

New case `SKILL INTEGRITY` guards the class: the sandbox half plants a dangling link and requires it
to be reported (the assertion discriminates), the real half requires every existing skill directory
under `.claude/skills` to resolve. This one was found by walking into it, not by inspection — which is
why it is now a case rather than a note.

## Remaining blockers — exact operator action + proving command

### Check 6 — `superb` extension (BLOCKED-EXTERNAL, needs a decision, not just a command)

`superb` is **genuinely absent**, and that is not a guess: an `extension.yml` id search returns
**zero** hits across the repo and every submodule, while the *same query* finds `superspec` twice —
the instrument can see an extension id, so the zero is real (§11.4.273(7)(b)). The earlier
`grep -l superb` hits were **false carriers** (llama.cpp `.gguf` vocab files, one Go file), a
reminder that a substring match is not a match of the thing.

It is not installable autonomously and should not be: it is a **HIGH-risk** third-party extension
and the installer defaults to refusing it without an explicit operator vetting record (§11.4.66 /
T-B2.02.4–.5). Its upstream is real and reachable — probed read-only:

```
$ git ls-remote --heads https://github.com/RbBtSn0w/spec-kit-extensions
249dea7bd13e1c92d9b08f5eff9e4d17b20c99f1	refs/heads/main
```

- **Operator action:** record the §11.4.66 vetting decision for `RbBtSn0w/spec-kit-extensions`, then
  add the extension pinned to an immutable commit (the installer's own text records the
  `--from <url>@<commit>` syntax as **UNVERIFIED** — so verify the syntax against the CLI first;
  `249dea7bd13e1c92d9b08f5eff9e4d17b20c99f1` is the commit measured above):

  ```bash
  specify extension add superb --from https://github.com/RbBtSn0w/spec-kit-extensions@249dea7bd13e1c92d9b08f5eff9e4d17b20c99f1
  # syntax UNCONFIRMED — the form the CLI accepts for a pinned commit has never been exercised here
  ```

- **Proving command:** `specify extension list --json` shows `superb` with `"enabled": true`, then
  `bash scripts/extensions/validate_bridge.sh` prints `[PASS] check 6`. **Check 6 flips 4/7 → 5/7.**

### Check 7 — Helix LLM Gateway on `https://localhost:8443` (BLOCKED-EXTERNAL)

Not startable from this repository, and no artifact for it exists here: no gateway binary, no
tracked systemd unit (`scripts/systemd/*.service` — **0** files), no service definition for `:8443`
in `submodules/containers` (the only `8443` mentions there are Go **test** files), and no listener:

```
$ ss -ltn | grep 8443        → no output
$ podman images | grep -i helix
localhost/hrdiso-helix-server  1380cb7  137 MB    # exposes {"8080/tcp","8080/udp"} — NOT the gateway
```

The local helix image exposes **8080 only**, so running it would not satisfy the check; standing up a
new 8443 listener would mean inventing a deployment this repo does not define.

- **Operator action:** start the HelixLLM gateway deployment (its own service/unit, outside this
  repo) so it serves on `https://localhost:8443/internal/health`. Per §11.4.291 the constitution may
  not enable or start a model server on its own: that needs an operator decision plus a capacity
  verdict and a lease.
- **Proving command:** `curl -k -sS -o /dev/null -w '%{http_code}\n' https://localhost:8443/`
  returning anything but `000` (any real HTTP status proves the process answered), then the
  validator prints `[PASS] check 7`. **Check 7 flips → 5/7 (or 6/7 with check 6).**

### Check 8 — llama.cpp RPC backend (BLOCKED-EXTERNAL, host provisioning)

**Not "software that does not exist":** the source *is* vendored at
`submodules/llmctl/submodules/llama.cpp` (third-party, pinned). What is missing is a build and a
running server, which is a heavyweight provisioning step owned by the conductor, not by this
SPEC-tooling repair (§11.4.89(G)/§11.4.235: heavy builds are the conductor's to run). I did **not**
build it, and I am not claiming otherwise.

- **Operator/conductor action:**

  ```bash
  cd submodules/llmctl/submodules/llama.cpp
  cmake -B build -DGGML_RPC=ON && cmake --build build --target rpc-server -j"$(nproc)"
  ./build/bin/rpc-server --host 127.0.0.1 --port 50052   # register as a §11.4.232 long-op
  ```

- **Proving command:** `pgrep -af rpc-server`, then the validator prints `[PASS] check 8` — which it
  now genuinely *can*, because the depth defect no longer hides the binary.

## Findings recorded and deliberately NOT fixed

1. **`.claude/` is gitignored in this repository** (`.gitignore:63`, 0 tracked files under it). So
   the speckit skills are **machine-local**: checks 2–4 pass on this host but a fresh clone must
   re-run `specify init`. This is not portable reproducibility, and I am not claiming it is. The
   durable fix is a bootstrap step (§11.4.228(D) auto-wiring style) that runs
   `specify init --here --force --non-interactive --integration claude` + the superspec link; the
   identical layout *is* tracked in `llm_catalog`, which is the precedent to copy if tracking is
   wanted here.
2. **superspec's enhanced templates are not applied by the CLI.** `.specify/templates/*` remain
   spec-kit core (`brainstorm` mention count 0; byte-compare against
   `submodules/superspec/templates/*` → differ). This is the CLI's uniform behaviour, **not** a
   mis-wire on my part: the prototype consumer `llm_catalog` (4/7 for a month) has core templates
   too, and the superspec README prescribes no template-copy step. Applying them is a product
   decision, so I did not silently diverge from either the tool or the upstream.
2b. **A future `specify extension add`/`update` may write into the pinned submodule.** Because
   `.specify/extensions/superspec` is now a symlink into `submodules/superspec`, any CLI command that
   regenerates extension-local state could write inside a pinned third-party-owned checkout. `extension
   list` does not (verified: no `.specify-dev` appeared in the submodule), but I did not exercise
   `update`, so treat `specify extension update` as **UNCONFIRMED** here and check
   `git -C submodules/superspec status` afterwards. If that turns out to write, the copy layout (as in
   `llm_catalog`) is the safer choice and this trade-off should be revisited.
3. **`validate_report.json` does not record the root it measured.** Consequence measured here: the
   two AFTER runs at *different* roots produced byte-identical reports
   (`sha256 594de1f37279154e…`), so a verdict cannot be tied to a root from that file alone — the
   paired `bridge_layers/<run>/report.json` carries `repo_root` and is what I cite instead. Cheap fix
   (add `"repo_root": ROOT` to the assembly + one assertion); **not done**, flagged here.
4. **Check 5 remains scope-narrowed by design** (the script says so in its own output and header): it
   verifies "command file present + extension enabled", it does **not** run `superspec status`.
   Driving an LLM turn inside a non-interactive validator is exactly what §11.4.98 forbids as
   *primary* validation. I did not widen it and I am not reporting it as verified behaviour.
5. **A concurrent track committed part of this work.** `HEAD` moved `3be2181c → cbe9b56d` while I
   worked; commit `cbe9b56d` swept my `probe_bridge_layers.sh` change and part of the
   `validate_bridge.sh`/mutation-test edits into itself. The check-8 depth fix and its test case
   remain uncommitted. Nothing was lost, but the attribution is not mine to make clean, and a
   reviewer should read the two commits together.

## Evidence index

| What | Path | sha256 (16) |
| --- | --- | --- |
| BEFORE report (0/7, phantom root) | `/home/milosvasic/Projects/qa-results/hxc159/bridge_validate/20261205T215913Z/validate_report.json` | `82e69c4dda6c7400` |
| AFTER report (4/7, canon root) | `qa-results/hxc159/bridge_validate/20261205T220913Z/validate_report.json` | `594de1f37279154e` |
| AFTER report (4/7, consumer root) | `/mnt/DATA1TB/projects/llm_catalog/qa-results/hxc159/bridge_validate/20261205T220913Z/validate_report.json` | `594de1f37279154e` |
| Layer probe report (canon root, carries `repo_root`) | `qa-results/hxc159/bridge_layers/20261205T220913Z/report.json` | — |
| Backup of pre-change `.claude/` + `.gitignore` | `/tmp/p3_bridge_backup_20261205T220556Z/` | — |

Files changed by this repair: `scripts/extensions/validate_bridge.sh`,
`scripts/extensions/probe_bridge_layers.sh`, `scripts/extensions/validate_bridge_mutation_test.sh`,
their three `docs/scripts/*.md` companions, the new `.specify/` wiring (`init-options.json`,
`extensions.yml`, `.registry`, `integrations/`, `.gitignore`), the 20 K of CLI-generated superspec skill
shims re-homed under `.specify/generated/`, and the `speckit-*` skills under `.claude/skills/`
(gitignored, finding 1).

## What this does NOT prove

Per §11.4.6 and §11.4.289: a green check here proves the *shell-verifiable preconditions* of the
bridge (skills present and well-formed, extension registered+enabled, hosts reachable), **not** that
`/speckit-specify → /speckit-plan → /speckit-tasks` produces a good spec. That remains the job of
the P3 work itself, with live evidence at each step. Four of seven checks now pass; three do not,
and are named above rather than papered over.
