# Git And Data Safety

### 2.1 Multi-upstream push is the norm

Every project hosted on multiple Git providers (GitHub primary,
GitLab / GitFlic / GitVerse / Bitbucket / Gitea mirrors) MUST push every
commit to ALL configured upstream remotes. A commit that lives on only
one remote is a future operational risk: when that one provider has an
outage, the project is unreachable.

The constitution submodule itself ships an `install_upstreams.sh`
helper (and an `Upstreams/` directory with one declaration script per
remote). Running it from the submodule root configures all the remotes
locally. Consuming projects SHOULD do the same for their own multi-
remote topology.

---

## 3. Submodule changes propagate through submodule commits first

When a change lands in any submodule of the project:

1. **Commit inside the submodule first** (the submodule's own
   `git add` + `git commit`), since the parent project's commit
   wrapper does not commit submodule source — it only captures the
   updated submodule pointer.
2. **Push the submodule commit** to **all** remotes of that submodule.
3. **Then** run the parent project's commit wrapper to capture the
   updated submodule pointer in main and push main.

Skipping step 1 produces parent commits / tags that point at old
submodule HEADs without the actual source.

---

## 4. Every tag on the main repo MUST be mirrored on every owned submodule

When a version tag is created on the main repo at a specific commit,
the same tag MUST be created on **every owned submodule** at that
submodule's currently-pointed-to HEAD, and pushed to **every remote**
of every owned repo. Third-party submodules (libraries not under the
project's control) are excluded. The consuming project's Constitution
declares its owned-submodule set explicitly.

---

## 5. Changelog discipline and multi-format export

Every tagged release MUST ship:

1. A new `docs/changelogs/<tag>.md` entry describing user-visible
   changes, developer-visible changes, and known caveats.
2. Exports of that entry to `docs/changelogs/<tag>.{html,json,txt}`
   so external tooling (release portals, ticketing systems, package
   indices) can consume without needing a Markdown parser. **Amended
   2026-10-26:** these exports are produced ONLY while the formats-export
   switch is explicitly on (`formats_export`, shipped `false`; see §11.4.65
   as amended) — by default the `.md` entry IS the changelog.
3. An update to a cumulative `docs/changelogs/CHANGELOG.md` (reverse
   chronological).

The project SHOULD provide a script (`scripts/testing/export_changelog.sh
<tag>` or equivalent) that wraps `pandoc` + `jq` + plain-text Markdown
strip.

---

## 6. Documentation up to the nano-details

Every new feature, fix, or infrastructure change MUST update:

1. The project's CLAUDE.md / AGENTS.md Applied Fixes table (one row,
   one commit, one release tag).
2. `docs/guides/` for any user-visible or developer-reachable
   behaviour change.
3. Architecture diagrams, flowcharts, and any reference docs that
   touch the changed subsystem.
4. The per-version changelog (§5).

Documentation drift after a fix is itself a Constitution violation:
undocumented behaviour change is the same defect class as un-tested
behaviour change.

---

## 7. Making false-success results literally impossible

All validation output MUST satisfy the following invariants:

1. Every gate reports concrete PASS / FAIL / SKIP with explicit
   reason text. A gate that just says "ok" is non-compliant.
2. Every SKIP reason MUST be mechanically distinguishable from a PASS.
   Summary counters track them separately.
3. FAILs are counted towards exit status. A script that hides FAILs
   in logs and returns 0 is a bug.
4. Meta-tests (§1.1) catch any gate that always PASSes regardless of
   condition.
5. Runtime results MUST be cross-referenced against host-side
   evidence (capture rig, screen recording, log analyzer, or
   equivalent) when the system's own introspection cannot directly
   verify the behaviour.

### §9.1 Mandatory safety protocol for destructive operations

Every destructive operation MUST execute, in strict order:

1. **Full backup before touching anything.** Hardlinked mirror of
   `.git` to a sibling backup directory:
   ```
   cp -al .git <backup>/<repo>.git.mirror
   ```
   This is near-instant on the same filesystem and uses zero
   additional disk. If `.git` is small, also create
   `git bundle create <backup>/main.bundle --all`.
2. **Record critical metadata into the backup dir**:
   - `git show-ref > refs.txt`
   - `git tag > tags.txt`
   - `git submodule status > submodules.txt`
   - `git rev-parse HEAD > head.txt`
   - `git rev-parse HEAD^{tree} > head_tree.txt`
   - `git ls-tree -r HEAD --full-tree | sha256sum > head_tree_content.sha256`
   - `git ls-tree -r HEAD --full-tree > head_tree_listing.txt`
3. **Identify the target state**: the expected HEAD commit, tree
   hash, and tree content hash after the operation completes. The
   operation MUST preserve these unless it is explicitly changing
   HEAD content.
4. **Run the operation** (filter-repo, rebase, etc.). NEVER use
   `--no-verify` / bypass-hooks flags. NEVER auto-force on failure.
5. **Post-operation verification gate** (all MUST pass):
   - HEAD tree hash matches pre-op target (content identical for
     non-content-changing rewrites)
   - HEAD tree content sha256 matches pre-op sha256
   - All tags from `tags.txt` are preserved and resolve to valid
     commits
   - All submodule pointers from `submodules.txt` match current state
   - Project's pre-build / pre-merge gates pass with zero FAIL and
     zero unclassified WARN
6. **Only if every check in §9.1.5 passes** may the operation be
   considered successful. Otherwise: restore from backup
   immediately (`rm -rf .git && mv <backup>/<repo>.git.mirror .git`).
7. **Then and only then** may a force-push proceed — and still not
   without explicit user authorization per §9.2.

### §9.2 Force-push requires explicit user authorization every time

Force-pushing (including `push --force`, `push --force-with-lease`,
or any divergence-recovery code path inside an automated wrapper)
overwrites the remote's view of history. On any shared branch this
is irreversible.

Rules:
- Automated push wrappers MUST NOT auto-force-push as a fallback to
  any kind of failure (size rejection, divergence, server error,
  anything). The historical divergence-recovery code that silently
  force-resets the remote is forbidden and must be removed or gated
  behind an explicit flag.
- A human must affirmatively say "force-push" (or equivalent) in the
  session to authorize each force-push.
- Force-push to `main` (and any equivalent primary branch on owned
  submodules) is only authorized after the §9.1.5 gate has passed.
- Every force-push event is recorded in `docs/changelogs/<tag>.md`
  under a "Force-push audit" section (target refs, backup location,
  validation gate output).

### §9.3 Hardlinked backup is the standard — there is no excuse

Because hardlinked `.git` copies are near-instant and use zero
additional disk (same-filesystem inodes), the cost of making a backup
is trivial. Any destructive operation without a fresh hardlinked
backup is a Constitution violation regardless of how small the repo
is or how confident the operator.

### §9.4 Commit-message audit trail for history rewrites

After any `git filter-repo` run (or equivalent), commit a record
under `docs/changelogs/` (or `docs/history-rewrites/`) containing:
- What was stripped and why
- Pre-op `.git` size vs post-op `.git` size
- Pre-op HEAD commit vs post-op HEAD commit
- Pre-op HEAD tree hash vs post-op HEAD tree hash (MUST match for
  non-content-changing rewrites)
- Backup location

---

## §10. Enforcement

Any commit, tag, or release that violates §1–§9 is non-compliant.
The fix is to amend/revert and re-land with compliance. No
exceptions for speed pressure. Data-safety violations (§9) and
host-session-safety violations (§12) are treated as catastrophic
and block the entire release cycle until fully remediated.

---

## §11. End-user quality covenant

### §11.4.10 — Credentials-handling mandate

**Forensic anchor — direct user mandate:**

> "Credentials or any secret and sensitive data MUST NOT leak! This
> MUST BE added as the mandatory constraint into all Submodules and
> main project's Constitution, CLAUDE.MD and AGENTS.MD."

All credentials, secrets, API tokens, passwords, phone numbers,
OAuth refresh tokens, signing keys, encryption keys, and any other
authentication-or-authorization-bearing data used by test scripts,
build automation, or any project tooling MUST be handled per the
following rules without exception:

1. **No tracked-file storage.** Credentials NEVER live in any file
   that git tracks. Placeholder templates with `<replace ...>` or
   `EXAMPLE_VALUE_DO_NOT_USE` placeholders ARE allowed in `.example`
   files committed to show operators what keys to populate.
2. **Repository-wide ignore.** `.gitignore` MUST exclude all
   credential-bearing paths:
   - `.env`, `.env.*`, `*.env`, `.<service>.env`, `*.<service>.env`
   - `scripts/testing/secrets/*` with `.example` + `README.md`
     exception
3. **Runtime-load-only.** Tests load credentials AT EXECUTION TIME
   from operator-populated files under `scripts/testing/secrets/`
   (or per-project equivalent). If the file is missing, the test
   SKIPs with "credentials not configured for <service>" — it does
   NOT proceed without credentials and does NOT use defaults.
4. **No echo / no log.** Test scripts MUST NEVER print, log, or
   include credentials in error paths, stack traces, screen
   recordings, or output artifacts.
5. **Per-service file separation.** One file per service keeps
   blast radius small.
6. **Filesystem permissions.** `.env` files are `chmod 600`,
   parent directory is `chmod 700`.
7. **Rotation on suspected leak.** Rotate at provider, update local
   files, audit captured artifacts.

The consuming project's `.gitignore` MUST be verified before every
commit: `git ls-files --cached | grep -E "\\.env$"` MUST show no
real `.env` files (only `.env.example`).

*Amended 2026-11-30 by §11.4.303 (operator mandate of 2026-11-30, verbatim in §11.4.303: "make sure that sensitive data goes into PRIVATE nested Git Submodule! This RULE MUST be applied / followed everywhere and part of our root Constitution (Submodule)"). This amends the earlier mandate quoted above; the precedence is operator-confirmed 2026-11-30 (§11.4.66). Rules (1) and (2) and the `.gitignore` check above do not apply inside the declared private submodule of §11.4.303 (an own-org repository whose every upstream reads back `PRIVATE`) to the sensitive data §11.4.303 places there, encrypted at rest per §11.4.303(D); in every other repository, the private submodule's parent included, they apply unchanged. Rule (3) may load values from the initialised private submodule, decrypted at run time per §11.4.303(D). Rules (4) to (7) apply everywhere unchanged.*

### §11.4.10.A — Pre-store credential leak audit (User mandate, 2026-05-17)

**Forensic anchor — verbatim user mandate (2026-05-17):**

> "Us these for all future testing (full automation testing) and make
> sure they are not leaking anywhere or get git versioned!"
>
> [Discovered during execution: the operator-provided test credentials
> ALREADY existed in 5 tracked files dating to prior project cycles.
> §11.4.10 + §11.4.30 catch new commits but did not detect the
> pre-existing leak when the operator re-provided the same values
> for a new use.]

When an operator provides credentials, API tokens, signing keys, or
any other secret material to be stored in the project's gitignored
configuration (.env, scripts/testing/secrets/*, secrets/*, etc.),
the agent or human storing them MUST FIRST execute a repo-wide
audit for prior leaks of THOSE specific values BEFORE storing.

The audit MUST:

1. **Grep every tracked file** for the literal credential value(s).
   `git ls-files | xargs grep -l <value>` is the canonical form.
   Search MUST cover all file types — `.md`, `.json`, `.yaml`,
   `.kt`, `.go`, `.py`, `.sh`, `.sql`, build configs, docs.
2. **Grep the entire git history** for the literal credential
   value(s). `git log -S<value> --all --source --remotes` reveals
   historical commits even if the current tree is clean. A
   history-only leak is a §11.4.10 violation of equal severity to
   a tree-leak — anyone who pulled an older commit still has the
   value in their working copy of any branch they cloned.
3. **Report findings to the operator BEFORE storing the new value
   in any operator-controlled location.** The operator may then
   decide whether to (a) rotate the credential at the upstream
   provider before reusing, (b) accept the historical leak as a
   known-compromise and proceed, or (c) abort the storage. Storing
   the value without surfacing the audit is itself a §11.4 PASS-
   bluff at the security layer.
4. **If a leak is found:** open a forensic incident record per the
   project's §6/§7 sixth-law-incidents discipline (or equivalent),
   redact the literal values from all tracked files in-place (replace
   with `<redacted-per-§11.4.10>` placeholders), and record an
   OPERATOR ACTION REQUIRED for rotation per §11.4.10 sub-clause 7.
   The redaction commit lives on master IMMEDIATELY; the history-
   purge follow-up (git-filter-repo / BFG / equivalent + force-push
   to every upstream) requires explicit per-operation operator
   authorization per §9.2.

   *Amended 2026-11-30 by §11.4.303(H) (operator mandate of 2026-11-30, quoted in §11.4.303; operator-confirmed 2026-11-30 (§11.4.66)); §11.4.113 (2026-06-03) had already removed the force-push it relies on. The history-purge follow-up with a force-push named in the sentence above is CLOSED for any value that reached a remote: no filter-repo, no BFG, no non-fast-forward overwrite of a remote ref, with or without authorization. The remedy is rotation (§11.4.10 rule (7)) plus the in-place redaction commit, per §11.4.303(H)(1); a value that cannot be rotated follows §11.4.303(H)(3). A value present only in local commits that never reached any remote is removed from them before the push per §11.4.303(H)(2).*
5. **Strengthen pre-push hook detection** when a previously-undetected
   class of literal credential is discovered. The pre-push hook's
   credential-pattern grep MUST be extended to catch the specific
   pattern class that escaped (literal usernames matched with literal
   passwords in the same file, well-known credential SHA-256 hashes,
   org-specific naming conventions for service accounts, etc.). The
   extension MUST land in the same commit as the redaction.

Pre-build gate (recommended) `CM-PRE-STORE-CREDENTIAL-AUDIT` (when
implemented in consuming project) checks the commit message body of
any commit that touches `.env`, `.env.example`, `scripts/testing/
secrets/`, or equivalent for an `Audit-Pre-Stored:` stamp citing the
audit's outcome. Paired mutation (§1.1) strips the stamp and asserts
gate FAILs.

Composes with §11.4.10 (the core credentials mandate this extends),
§11.4.30 (.gitignore + no-versioned-artifacts — overlapping enforce-
ment surface), §11.4.6 (no-guessing — audit findings stated as fact
or as PENDING_FORENSICS), §11.4.7 (demotion-evidence — "I think it's
not leaked" without grep evidence is a guess). Classification:
universal (per §11.4.17). No escape hatch.

### §11.4.30 — .gitignore + No-Versioned-Build-Artifacts Mandate (User mandate, 2026-05-15)

**Forensic anchor — verbatim user mandate (2026-05-15):**

> "every project module, every Submodule, every servcie and
> apolication MUST HAVE proper .gitignore file! We MUST NOT git
> version build artifacts, cache files, tmp files, main .env
> file(s) or any files containing sensitive data, API keys or
> token! Any build derivate which we can recreate by executing
> proper mechanism for generating MUST NOT be versioned! We MUST
> pay attention what is going to be commited every time we are
> preparing to execute commit! If any violetion is detected it
> MUST be fixed before commit is executed!"

**Operative rule.** Every project module, owned-by-us submodule,
service, and application under this Constitution MUST ship a
proper `.gitignore` covering its full set of forbidden-from-version-
control patterns. The following file/directory classes MUST NEVER
appear in version control:

1. **Build artefacts** — anything produced by a build / compile /
   package step that can be regenerated from sources:
   - Binaries (`/bin/`, `/build/`, `/dist/`, `/out/`, `target/`,
     `*.exe`, `*.dll`, `*.so`, `*.dylib`, `*.a`, `*.o`, `*.class`,
     `*.pyc`).
   - Generated source files where the generator is committed (e.g.
     protobuf `.pb.go` may be checked in OR ignored — project
     decides — but never both).
   - Bundled assets where the bundler is committed.

2. **Cache files** — anything a tool regenerates on demand:
   - `__pycache__/`, `.pytest_cache/`, `.mypy_cache/`,
     `.ruff_cache/`, `node_modules/`, `.next/`, `.nuxt/`,
     `.cache/`, `.gradle/`, `.idea/cache/`, `.vscode-test/`,
     `target/`, `.terraform/`, language-server caches.

3. **Temp files** — `*.tmp`, `*.swp`, `*.swo`, `*~`, `.DS_Store`,
   `Thumbs.db`, IDE backup files, `*.orig`, `*.rej`.

4. **Sensitive-data files** — anything containing credentials,
   tokens, keys, or personal data:
   - `.env`, `.env.*` (allow `.env.example` / `.env.sample` /
     `.env.template` with placeholder values only — never real
     secrets even as examples).
   - `*.pem`, `*.key`, `*.crt`, `*.p12`, `*.pfx`,
     `id_rsa*`, `id_ed25519*`, `*.kdbx`, `.netrc`,
     `secrets/` directory trees.
   - `api_keys.sh`, any file containing `BEGIN PRIVATE KEY`,
     credential tokens, or session cookies.

   *Amended 2026-11-30 by §11.4.303 (operator mandate of 2026-11-30, verbatim in §11.4.303: "make sure that sensitive data goes into PRIVATE nested Git Submodule! This RULE MUST be applied / followed everywhere and part of our root Constitution (Submodule)"). This amends the verbatim mandate of 2026-05-15 quoted above; the precedence is operator-confirmed 2026-11-30 (§11.4.66). Class (4) and the matching part of `CM-GITIGNORE-PRECOMMIT-AUDIT` do not apply inside the declared private submodule of §11.4.303 (an own-org repository whose every upstream reads back `PRIVATE`) to the sensitive data §11.4.303 places there, encrypted at rest per §11.4.303(D). Everywhere else, the private submodule's parent included, class (4) applies unchanged; the parent tracks only the private submodule's gitlink, at a path no `.gitignore` pattern matches (§11.4.303 Terms; the `secrets/` pattern above matches a submodule path `secrets`). Classes (1) to (3) and (5) to (7) bind the private submodule like any repository.*

5. **Generated reports / logs** — `*.log`, `coverage.out`,
   `*.coverage`, `htmlcov/`, `*.gcda`, `*.gcno`, screenshots/
   recordings that aren't reference assets.

6. **OS / IDE / personal-state files** — `.idea/`, `.vscode/`
   (except shareable `.vscode/settings.json` etc. if explicitly
   project-shared), `.history/`, `.svn/`, editor-state files.

7. **Test playback artefacts** (§11.4.14) — every test's runtime
   capture goes under an ignored evidence directory unless the
   capture IS the reference asset.

**Anti-bluff invariant.** Per CONST-035 / §11.4 the presence of a
`.gitignore` line alone is not sufficient — the project MUST also
verify that no file matching the forbidden patterns is currently
tracked. A `.gitignore` that lists `*.log` while `app.log` sits
tracked in the repo is a §11.4.30 violation of equal severity to
no `.gitignore` at all.

**Pre-commit attention.** Every commit author (human OR agent)
MUST inspect `git diff --staged` and `git status` BEFORE executing
the commit. If a staged path matches any forbidden class, the
commit MUST be aborted and the issue fixed (un-stage the path,
add to `.gitignore`, scrub if already-tracked). Gate
`CM-GITIGNORE-PRECOMMIT-AUDIT`: pre-commit hook (or commit wrapper
in §2) inspects every staged path against the forbidden-pattern
matrix; hits abort the commit with a directed error pointing the
operator at the specific offending path and the canonical fix.
Paired mutation (§1.1): stage a `*.log` → gate FAILs.

**Cascade reach.** This rule applies recursively to every owned-by-
us submodule per CONST-047 and to every owned-submodule's nested
non-owned trees within their working copy. The `.gitignore` files
themselves are project-specific in their concrete patterns but
universally bound to the rule's normative force.

**Secret-leak intersection.** §11.4.30 composes tightly with
§11.4.10 (Credentials-handling mandate / CONST-042) and §12.1.
A `.env` leak is BOTH a §11.4.30 violation (build/sensitive file
versioned) AND a §11.4.10 violation (credential leak). The
combined severity is **release-blocker requiring rotation +
post-mortem** per §11.4.10.

**Coverage of "recreatable" content.** When in doubt about
whether something is a build derivative: if there exists a
documented, scripted, or automated mechanism that recreates the
file from sources, the file is a build derivative and MUST be
ignored. The committed sources MUST include the generator
(Makefile target, npm script, codegen invocation), so any
downstream consumer regenerates the artefact on demand.

**Classification:** universal (per §11.4.17). No escape hatch
beyond the explicit exceptions enumerated above (e.g., `.env.example`
placeholder files). Severity-equivalent to a §11.4 PASS-bluff at
the repository-hygiene layer — a tracked build artefact silently
drifts vs. its source over time, producing the same class of
"works-on-my-machine" surprise that the §11.4 anti-bluff covenant
forbids at the test layer.

**Composition.** §11.4.30 composes with §1 (test coverage —
ignored files don't get spuriously included in coverage stats),
§2 (commit-wrapper enforces the pre-commit gate), §9.1
(destructive-operation safeguards — never `git clean` an
operator's working tree to "fix" a violation), §11.4.10
(credentials-handling), §11.4.12 (auto-generated docs sync —
generators committed, outputs ignored only if recreatable on
demand from the same generator),  §11.4.17 (universal —
applies to every consuming project), §11.4.18 (script docs —
generator scripts documented), §11.4.20 (subagent delegation
for cross-submodule .gitignore audit sweeps), §11.4.25
(coverage ledger lists `.gitignore` presence per submodule),
§11.4.26 (constitution-update workflow — the constitution
submodule's own `.gitignore` complies), §11.4.27 (no-fakes:
test fixtures that ARE the reference asset are tracked; runtime
captures are ignored), §11.4.28 (submodules-as-equal-codebase:
each submodule's `.gitignore` audited on equal basis), §11.4.29
(the renamed paths in the lowercase migration MUST also be
properly ignored where applicable), CONST-047 (recursive
governance reach).

### §11.4.36 — Mandatory install_upstreams on clone/add Mandate (User mandate, 2026-05-15)

**Forensic anchor — verbatim user mandate (2026-05-15):**

> "Every Submodule or Git repository we add or clone MUST BE
> upstreams installed using Upstreamable utility which MUST BE
> available through exported paths of the host system (in .bashrc
> or .zhrc) using install_upstreams command executed from the root
> of the cloned (added) repository - only if in it is Upstreams or
> upstreams directory present with bash script files (recipes) for
> all repository's upstreams!"

**Operative rule.** Every time an operator or agent adds or
clones a Git repository (`git clone`, `git submodule add`,
`incorporate-submodule` per §11.4.31, etc.) under any consuming
project of this Constitution, the post-clone procedure MUST be:

1. `cd` into the newly-cloned (or newly-added submodule's)
   working tree.
2. If the working tree contains an `upstreams/` directory (or
   legacy `Upstreams/` per the §11.4.29 transition) populated
   with one or more `*.sh` recipe files declaring upstream Git
   SSH URLs (the canonical declaration format defined by this
   constitution submodule's `Upstreams/*.sh` shape), the operator
   or agent MUST invoke `install_upstreams` from that directory.
3. `install_upstreams` is a host-system utility installed on
   the operator's `PATH` via `.bashrc` or `.zshrc` export.
   Implementation lives in the constitution submodule
   (`install_upstreams.sh`); operators alias / symlink it onto
   `PATH` once per host setup. The utility reads the recipe files,
   configures every declared upstream as a named git remote, and
   fans out `origin` push URLs across all declared upstreams.
4. If no `upstreams/` directory is present, no `install_upstreams`
   invocation is required.
5. If `upstreams/` is present but `install_upstreams` is not on
   `PATH`, the operator MUST install it (per the constitution
   submodule's setup docs) BEFORE making the clone usable.
6. Skipping step 2 when an `upstreams/` directory IS present is a
   §11.4.36 violation — the next push from that working tree will
   land on only one upstream, breaking §2.1 (Multi-upstream push
   is the norm).

**Pre-commit attention.** Before the first commit lands inside
the newly-cloned working tree, the operator MUST verify that
`install_upstreams` has been executed (when applicable). The
quickest check: `git remote -v | grep -c push` reports the
expected upstream count. If it reports `1` while
`upstreams/*.sh` declares more, abort the commit and run
`install_upstreams` first.

**Automation.** The constitution submodule's tooling (the future
`incorporate-submodule` per §11.4.31, the existing
`scripts/init-submodules.sh` patterns in consuming projects) MUST
auto-invoke `install_upstreams` as part of any clone / add
operation when the target tree has an `upstreams/` directory.
Operator-explicit manual invocation remains supported.

**Gate `CM-INSTALL-UPSTREAMS-ON-CLONE`.** Pre-merge gate inspects
every owned-by-us submodule pointer commit and verifies that:
(a) if `upstreams/` (or legacy `Upstreams/`) is present in the
submodule's tree, (b) the submodule's local checkout has at least
as many configured push URLs as the declared recipe count.
Paired mutation (§1.1): remove one upstream from local
`origin --push` config → gate FAILs.

**Composition.** §11.4.36 composes with §2 (single-entrypoint
commit/push wrapper), §2.1 (multi-upstream push is the norm — this
rule is its setup-time complement), §3 (submodule changes propagate
through submodule commits first — requires multi-upstream parity),
§9.2 / CONST-043 (no force-push — the multi-upstream wrap-up makes
unforced parity easy), §11.4.17 (universal — every consuming
project's clone procedure), §11.4.20 (subagent delegation when
batch-cloning), §11.4.28 / CONST-051 (owned-submodule discipline),
§11.4.29 / CONST-052 (`Upstreams/` → `upstreams/` transition is
exactly this rule's scope), §11.4.30 / CONST-053 (`.gitignore`
ignores `upstreams/` only if the project explicitly decides not to
track recipes, which is unusual — recipes ARE source of truth and
SHOULD be tracked), §11.4.31 / CONST-054 (submodule-dependency-
manifest works alongside upstreams recipes: helix-deps.yaml lists
WHAT to add at parent root, upstreams/ recipes list WHERE to push
the resulting clones).

**Classification:** universal (per §11.4.17). No escape hatch.
Severity-equivalent to §2.1 multi-upstream-push-violation at the
clone-time setup layer — without the post-clone install, the
working tree silently has a single-upstream blind spot.

---

### §11.4.37 — Fetch-before-edit mandate (User mandate, 2026-05-15)

**Forensic anchor — verbatim user mandate (2026-05-15):**

> "Make sure that feedback_fetch_before_edit memory rule is part of
> our constitution Submodule - the root Consitution, AGENTS.MD and
> CLAUDE.MD. Validate and verify that Proejct-Toolkit and all
> Submodules do inherit all of them! Follow the constitution
> Submodule documentation for details."

**Background.** In multi-agent / multi-upstream codebases — where
parallel Claude Code, Cursor, Aider, Codex, Gemini CLI, or human
operator sessions may operate on overlapping scope — the local
working tree's state can lag behind the canonical upstream state by
the time any given agent receives a task. Acting on stale local
state produces three failure modes documented in the originating
session (2026-05-15):

1. **Redundant work** — the agent re-does what a parallel session
   already finished, wasting tokens and operator review time. (In
   the originating incident, "Gitee removal" had already been
   committed upstream by a parallel agent 25 minutes earlier; the
   second agent's `git remote remove gitee` was a no-op echo of
   work already done.)
2. **False confidence** — the agent reports completion of work that
   was already done by someone else, with no mechanical signal that
   their commit duplicates upstream history.
3. **Divergent history** — if the agent commits a parallel
   "completion" of already-done work, the result is two siblings of
   the same change, doubling the conflict surface for the next push
   attempt to multi-upstream remotes (§2.1).

**The mandate.** The FIRST git-touching action of any session, on
any consuming project that participates in this constitution, MUST
be:

```bash
git fetch --all --prune
git log --oneline HEAD..@{u}              # parent
git submodule foreach --recursive 'git fetch --all --prune --quiet'
```

If `HEAD..@{u}` is non-empty, the agent MUST integrate (ff-merge,
rebase, or — if non-fast-forward — surface to operator per §11.4.4)
BEFORE issuing any local edit, scanner run, or test cycle. The
fetch step is non-negotiable even when the operator's directive is
phrased as "do X immediately" — the 30-second check prevents
hour-long conflict reconciliation later.

**Scope.** Applies to:

1. The consuming project root.
2. Every owned submodule (per §11.4.28) — recursive.
3. The constitution submodule itself (§11.4.26 step 1 makes this
   explicit for constitution-side edits; §11.4.37 generalises it
   to ANY edit on the consuming project, not only constitution
   edits).
4. Any dependency cloned via `incorporate-submodule` (§11.4.31) or
   `git submodule add` (§11.4.36).

**Anti-bluff invariant.** The fetch+log check MUST produce captured
evidence — the actual `HEAD..@{u}` output, even if empty. Skipping
the check on the basis of "I just fetched" or "nothing could have
changed in the last N minutes" is a §11.4.6 (no-guessing)
violation: the remote state is not knowable without a fetch.

**Composition.** Composes with §2.1 (multi-upstream push — without
the fetch, the agent can't know which upstream has the canonical
ref), §11.4.4 (test-interrupt-on-discovery — newly-fetched commits
that contradict the planned work are exactly the "freshly
discovered defect" that triggers cycle interruption), §11.4.6
(no-guessing — remote state requires fetch, not assumption),
§11.4.20 (subagent delegation — parallel subagents MUST coordinate
through fetched state, never assumed-local state), §11.4.26
(constitution update workflow — this rule generalises §11.4.26 step
1 to ALL edits, not only constitution-file edits), §11.4.32
(post-constitution-pull validation — fetch-before-edit happens
BEFORE the constitution-pull sweep §11.4.32 mandates).

**Gates.** Pre-build gate `CM-FETCH-BEFORE-EDIT-AUDIT` (when
implemented in the consuming project) audits the most-recent commit
range against the upstream HEAD at the commit's parent — if the
parent ref was not the upstream HEAD at the time the commit was
authored, FAIL. Paired mutation (§1.1): synthetic commit whose
parent is N commits behind the then-current upstream HEAD — gate
must FAIL.

**Classification:** universal (per §11.4.17). The rule has no
project-specific assumptions — it applies to any multi-upstream /
multi-agent codebase. No escape hatch. Severity-equivalent to a
§11.4 PASS-bluff at the planning layer — acting on stale local
state is the operational analog of asserting truth from unverified
premises.

### §11.4.41 — Pre-Force-Push Merge-First Mandate (User mandate, 2026-05-17)

**Forensic anchor — verbatim user mandate (2026-05-17):**

> "make sure we bring everything from branches to our side before
> forc push is done! Afer everything is safely and fully merged
> and all potential conflicts (if any) resolved, then do force
> push! make sure nothing isnlost, broken or corrupted on bith
> sides! add these rules in our root Constitution, CLAUDE.MD,
> AGENTS.MD (constitution Submodule) if itnis not added already!
> Extremely important rules and mandatory constraints we MUST
> HAVE and fully respect!"

**Operative rule.** Any force-push (`git push --force`,
`git push --force-with-lease`, `git push +<ref>`, equivalent
history-rewriting operation on any remote) authorised under
§9.2 / CONST-043 MUST be preceded by a mechanical 4-step merge-
first pipeline that brings every remote-side commit into the
local tree, resolves every conflict carefully, and verifies
nothing is lost or corrupted on EITHER side BEFORE the
overwriting push is executed.

**The 4-step pipeline (mandatory, in order):**

1. **Fetch every remote-side reference.** Run
   `git fetch --all --prune --tags` against every configured
   remote (origin + every upstream). Capture the output.
2. **Integrate every divergent commit locally.** Compute
   `git log --oneline HEAD..<remote>/<branch>` for every
   remote. For every non-empty range, integrate the remote
   commits into the local tree via the appropriate strategy:
   - **`git rebase <remote>/<branch>`** when the local divergent
     work is a strict superset that should land on top, OR
   - **`git merge <remote>/<branch>`** when the local + remote
     histories are independent additions that both deserve
     preservation, OR
   - **operator-confirmed cherry-pick** when remote contains a
     subset of commits already present locally in different form.
3. **Audit the integrated tree.** Verify (a) no conflict markers
   anywhere in the working tree (`grep -rn '^<<<<<<< \|^=======$\|^>>>>>>> ' .`
   returns empty across all governance + source + test files —
   third-party docs containing the markers as illustrative
   content excepted), (b) no file silently dropped (`git diff
   --stat HEAD@{1} HEAD` shows only expected additions), (c)
   every previously-passing test still passes on the integrated
   tree (per §11.4.4 + §11.4.40 baseline), (d) every captured-
   evidence artifact from the pre-merge state still validates.
4. **Execute force-push.** Only after steps 1-3 produce captured
   evidence of clean integration: `git push --force-with-lease
   <remote> <ref>` (NEVER `--force` without `--with-lease`
   unless explicitly authorised per §9.2 sub-clause 6 for a
   specific remote where lease semantics are unavailable). One
   force-push event per CONST-043 authorisation — no batch
   authorisation across multiple force-pushes.

**Three failure modes prevented:**

(a) **Remote-side content loss.** Force-push without prior fetch
silently overwrites commits a parallel session, sibling agent, or
co-developer landed on the remote. The lost work is recoverable
from the remote's reflog only within its TTL window — typically
30-90 days — but the audit trail (PR comments, CI evidence,
governance signatures) is lost permanently.

(b) **Stale-state act on remote.** Force-push from a divergent
local state that was branched from a remote tip N hours ago
treats the remote-side N hours of work as nonexistent. The
operator's `--force-with-lease` safety check catches the literal
SHA mismatch but ONLY when invoked AFTER a fetch that updated
the lease reference; without step 1, the lease check is reading
stale local refs.

(c) **Conflict-driven corruption.** A merge that completes with
unresolved markers in the tree (one half kept, other dropped
silently because the marker was inside a comment block, OR
markers committed verbatim as in CONST-049-prerequisite
incidents observed 2026-05-17 on helix_qa + containers) lands
broken governance / source on the force-push target. Step 3's
explicit conflict-marker grep is the mechanical guard.

**Two-gate composition with CONST-043.** §11.4.41 does NOT
relax CONST-043's operator-approval requirement — it adds a
SECOND gate on top:

- **Gate A (CONST-043).** Operator types explicit per-operation
  force-push authorisation in the conversation.
- **Gate B (§11.4.41).** Agent executes the 4-step merge-first
  pipeline, captures evidence of clean integration, presents
  evidence to operator BEFORE the force-push.

Both gates required. CONST-043 alone authorises a force-push
that loses remote work; §11.4.41 alone risks force-pushing
without operator awareness. The two together produce a
force-push that is BOTH operator-authorised AND remote-safe.

**Verification artefact.** Every §11.4.41-governed force-push
emits a `docs/changelogs/<tag>.md` "Force-push merge-first
audit" section containing: (i) `git fetch` output, (ii) per-
remote `HEAD..<remote>/<branch>` log before integration, (iii)
integration strategy chosen per remote with rationale, (iv)
post-integration conflict-marker scan output (must be empty),
(v) post-integration test suite delta (must show only expected
changes), (vi) the `--force-with-lease` push output with lease
SHA evidence, (vii) CONST-043 authorisation quote from the
conversation.

**Cascade requirement** (per CONST-047). This anchor (verbatim
or by `§11.4.41` / `CONST-061` ID reference) MUST appear in
every owned submodule's `CONSTITUTION.md`, `CLAUDE.md`, and
`AGENTS.md`. Severity-equivalent to a §11.4 PASS-bluff at the
remote-data-integrity layer. Gate `CM-FORCE-PUSH-MERGE-FIRST`
walks `docs/changelogs/<tag>.md` "Force-push" entries for the
7 audit elements; paired mutation strips any element and
asserts gate FAILs.

**Classification:** universal (per §11.4.17) — every owned
project executes force-pushes against its remotes; the merge-
first discipline is reusable verbatim. No escape hatch — the
operator-pressure escape ("just force-push, we'll fix it
later") is the exact failure mode this anchor closes.

**Composes with:** §9.2 (data-safety hardlinked backup), §11.4.4
(test-interrupt-on-discovery — broken integration triggers
rollback), §11.4.6 (no-guessing — every step's outcome captured,
not assumed), §11.4.26 (constitution-submodule update pipeline —
that mandate is the per-submodule specialisation of §11.4.41 for
governance-files-only commits), §11.4.32 (post-pull validation —
the audit step's mechanical companion), §11.4.37 (fetch-before-
edit — step 1 enforces it for the force-push specifically),
§11.4.40 (full-suite retest — step 3's test-evidence
prerequisite), CONST-043 (per-operation operator approval),
CONST-047 (recursive cascade).
### §11.4.71 — Pre-Push Fetch + Investigate + Integrate Mandate (User mandate, 2026-05-20)

**Forensic anchor — direct user mandate (verbatim, 2026-05-20):**

> "before pushing changes to any upstream for any repository - main repo or Submodule, we MUST fetch and pull all changes. Once these are obtained WE MUST investigate what is different compared to head position we were on last time before fetching and pulling new changes! We MUST understand what is done and for what purpose, easpecially how that does affect our project and our System in general! Any mandatory changes or improvements required by fresh changes we just have brough in MUST BE incorporated, covered with all supported types of the tests which will produce as a result of its success execution REAL PROOFS of working for all componetns and functionalities covered and work fully in anti-bluff manner!"

This anchor is the **everyday-push variant** of §11.4.41 (Pre-Force-Push Merge-First). §11.4.41 governs the destructive force-push case; this anchor governs EVERY push including ordinary fast-forwards. The complementary discipline closes the regression-via-stale-baseline gap: a project committing against a HEAD that's behind any upstream's main risks pushing changes that conflict with, regress, or fail to incorporate accepted work landed in parallel by other consumers (Catalogizer and other consuming projects on the constitution submodule; sibling projects on other shared submodules).

**The mandatory 5-step pre-push cycle (every push, every repository — main + every submodule):**

1. **Fetch all remotes** — `git fetch --all --prune --tags` (or per-remote loop if `--all` is unavailable). Capture stdout for the audit trail.
2. **Pull all upstream branches** — `git pull --no-rebase <remote> <branch>` for each configured remote whose tip differs from the local branch. Resolve any merge conflict per §11.4.41 step 2 (rebase / merge / cherry-pick per consumer judgment, NOT auto-`--ours` or `--theirs`).
3. **Investigate the diff vs OUR previous HEAD** — `git log --oneline <previous-head>..HEAD` + `git diff --stat <previous-head>..HEAD` + read EVERY commit's body. For each foreign commit understand: (a) what changed, (b) why (forensic anchor + cited user mandate or §-anchor), (c) how it affects OUR project + OUR System (does it touch surfaces we ship? does it introduce constraints we now MUST honor? does it deprecate or supersede patterns we use?).
4. **Integrate mandatory changes + cover with full anti-bluff test coverage** — if the pulled-in work mandates anything (new §-anchor, new gate, new propagation requirement), implement it per §11.4.4(b) four-layer coverage (pre-build gate + post-build inspection + on-device test + HelixQA Challenge) + §11.4.43 TDD-fix RED-test-first discipline. Every PASS MUST carry §11.4.5 captured-evidence (REAL PROOFS — not metadata-only).
5. **Then push** — only after Steps 1–4 land. Push to every configured remote in the per-repo cascade order (canonical first, then mirrors). Verify the push landed with `git ls-remote <remote> <branch>` post-push.

**Composition** with §11.4.26 (constitution-submodule update pipeline — per-submodule specialisation) + §11.4.32 (post-pull validation) + §11.4.37 (fetch-before-edit) + §11.4.40 (full-suite retest before tag) + §11.4.41 (pre-force-push merge-first — the force-push case of this anchor) + §11.4.42 (iteration discipline) + §11.4.43 (TDD-fix-discipline) + §11.4.4(b) (four-layer coverage) + §11.4.5 (audio + video quality analysis comprehensiveness) + §11.4.6 (no-guessing — every integration decision cites the foreign commit by SHA, not "we think it does X").

**No escape hatch** — there is no `--skip-fetch`, `--no-investigate`, `--fast-push`, `--trust-upstream` flag. The discipline exists because:

- Pushing-without-fetching produces silent stale-baseline regressions (consumer A's PR diverges from consumer B's PR; neither saw the other; both merge; resulting tree corrupts).
- Pulling-without-investigating destroys the foreign work's traceability (we now carry someone else's code without understanding it; future debugging crosses the §11.4.6 no-guessing line).
- Integrating-without-testing reproduces the §11.4 PASS-bluff pattern (we adopt a change but don't prove it works in OUR system).
- Pushing-after-integration-without-evidence reproduces §11.4 itself (untested integration = release-blocker by definition).

**Per-repository scope:** this anchor applies to (a) the parent consuming project's repo, (b) the constitution submodule (across all 6 remotes), (c) every owned submodule (presenter, vlc-player, nova-player, mpv-player, gramophone-player, rhythm-player, strep-player, smarttube-player, torrserve, lampa), (d) every nested submodule (smarttube-player/SharedModules / smarttube-player/MediaServiceCore / smarttube-player/MediaServiceCore/SharedModules), (e) every HelixQA dependency (Challenges, Containers, DocProcessor, LLMOrchestrator, LLMProvider, VisionEngine, HelixQA).

**Audit-trail requirement:** every push event MUST be reconstructable post-hoc from `docs/changelogs/<tag>.md` + the per-repo `git log` evidence. Operators auditing a release MUST be able to: (1) see what each repo's `HEAD..@{u}` was BEFORE this push, (2) see what foreign work was pulled in, (3) see what new tests + captured-evidence were generated by the integration. Anchor enforcement may be partially automated by extending `scripts/commit_all.sh` to refuse pushes without an audit-trail log entry.

**Pre-build gate `CM-COVENANT-114-71-PROPAGATION`** enforces this anchor literal across the consumer fleet (parent + 10 owned submodules + nested + HelixQA). Paired mutation strips the anchor literal → gate FAILs. Paired meta-test also asserts the audit-trail-log file produced by a recent push exists + lists the foreign-commit SHAs that were pulled in.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.71.

Non-compliance is a release blocker regardless of context.

### §11.4.84 — Working-tree quiescence rule for subagent commits (User mandate, 2026-05-22)

**Short tag:** `working-tree quiescence`.

**The mandate.** No subagent commit may proceed while any concurrent mutation gate, paired-mutation experiment, or other in-flight mutation is live in the same checkout. Before `git add`, the committing agent MUST grep its own working tree for mutation markers (`MUTATED for paired`, `// always pass`, `return json.Marshal` shortcut paths, `// MUTATION` / `# MUTATION` annotations, `_mutated_*` filename suffixes, etc.) and explicitly account for every modified file in the staging area. Any unexplained file in the staging area triggers ABORT.

**Forensic anchor (verbatim user mandate, 2026-05-22):**

> "no subagent commit may proceed while any concurrent mutation gate is in flight in the same checkout. Before `git add`, the committing agent MUST `grep` its own working tree for mutation markers (`MUTATED for paired`, `// always pass`, `return json.Marshal` shortcut paths, etc.). Any unexplained file in the staging area triggers ABORT."

**Lesson (forensic case study).** A consuming project's logo-fix subagent (Herald commit `72e81ab`, 2026-05-21) ran in a checkout where a paired §1.1 mutation gate had temporarily introduced an `// always pass` shortcut into `commons_auth/middleware.go` (JWT-bypass mutation, intended to be reverted by the same gate). The subagent's `git add` + `git commit` swept the mutation residue into the same commit as the unrelated logo fix, and the resulting commit was pushed to all four mirrors before any other agent caught it. The fix (Herald `d5bd360`, "SECURITY FIX: restore commons_auth/middleware.go JWT verify") landed within the hour, but the window during which production-equivalent binaries shipped with a bypassed JWT verify is a real security-defect window — small but non-zero — and is the canonical example of why this rule exists.

**Operative rule.**

1. Subagent (and main-thread) commit flows MUST run a pre-`git add` quiescence check that:
   - Greps the working tree for mutation markers (canonical list above; the consuming project MAY extend with project-specific markers).
   - Lists every modified / untracked / staged file and matches each one against the subagent's declared scope. Any file outside the declared scope → ABORT.
   - Cross-checks `git status --porcelain` against the subagent's task description; unaccounted entries → ABORT.
2. Any active mutation gate (paired-mutation experiment in progress, AVR/AVI mutation cycle, manual `// always pass` patch, etc.) MUST be serialised — the gate runs to completion (mutate → assert FAIL → restore → assert PASS) and the working tree is verifiably clean BEFORE any unrelated commit may proceed in the same checkout.
3. Concurrent subagents working in the SAME checkout (single working tree, no `git worktree add`) MUST coordinate through a lockfile or marker file (e.g. `.git/MUTATION_IN_PROGRESS`) so a logo-fix subagent cannot race a JWT-mutation subagent. The constitution submodule's `scripts/quiescence_check.sh` (when implemented) is the universal lock helper.
4. When parallel work is necessary, the §11.4.20 / §11.4.70 subagent-driven mandate SHOULD be combined with `git worktree add` to give each subagent an isolated working tree — eliminates the cross-mutation race by construction.
5. Post-commit, an automated `mutation-residue-scanner` (consuming project's `scripts/mutation_residue_audit.sh`) MUST run before push. Any commit containing a mutation marker → push BLOCKED, commit MUST be reverted or amended before mirrors are updated.

**Composes with** §1.1 (mutation-paired gates — quiescence rule protects the mutation cycle from concurrent contamination), §11.4.20 / §11.4.70 (subagent-driven-by-default — quiescence rule is what makes parallel subagent dispatch safe), §11.4.27 (no-fakes-beyond-unit — a mutation residue swept into a commit IS a fake-pass surface in production), §11.4.10 (credentials handling — same class of "do not let unrelated content leak into a commit"), §107 (a security-bypass mutation that ships to production is the gravest §107 PASS-bluff: tests pass against the mutated codebase, but the end user loses an entire security property), §11.4.71 (pre-push fetch + investigate — quiescence check is the pre-push companion).

**Classification:** universal (per §11.4.17). Every project under this Constitution carries this rule.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.84.

Non-compliance is a release blocker. No `--allow-residue`, `--skip-quiescence`, `--mutation-cleanup-later` flag exists. A mutation marker that lands in a tagged commit is a critical defect regardless of how briefly it persisted.

---

### §11.4.88 — Background-push mandate: commit-lock release immediately after commit, push runs detached (User mandate, 2026-05-26)

**Forensic anchor — verbatim User mandate (2026-05-26):**

> "Make sure all these pushes are being done ALWAYS in backgroubd in parallel with main work stream so we do not loose time waiting. Everything is commited anyway? If we can do this add this as mandatory rule / constraint that we must respect and follow ALWAYS! ... We MUST ensure that main work stream has always something to do, or wait for the results only when that is absolutely required! We have enormous amount of work in front of us, short deadlines and we MUST DELIVER!"

**Forensic incident.** 2026-05-26 between 14:35Z and ≥19:30Z (~5 hours observed), a single `commit_all.sh` invocation held its `.git/.commit_all.lock` flock the entire time — the COMMIT had succeeded within seconds at `63d307234ce`, but the synchronous `do_push` call kept the flock while `git push vasicdigital_gitlab` did a large initial-mirror upload. **Every subsequent commit_all.sh invocation in that window was BLOCKED** — 21 submodule pointer bumps + parent §11.4.87 propagation work + §KA Critical audio quality matrix artifacts all sat staged in the working tree waiting for the push to finish. This is the exact anti-pattern §11.4.87 (zero-idle) prohibits at the project-execution layer.

**The mandate.**

**(A) Flock release IMMEDIATELY after commit lands.** Once `git commit` returns 0 (commit object recorded in the local repo), the `.git/.commit_all.lock` MUST be released BEFORE `do_push` is invoked. The commit is durable on local disk regardless of push outcome — there is no correctness reason to gate further local work on a remote-push round-trip.

**(B) Push runs detached.** After flock release, the push step is spawned via `nohup ./push_all.sh ... > <log> 2>&1 &` then `disown` so the orchestrator's exit does not propagate SIGTERM. The orchestrator's exit code reports COMMIT success, NOT push success (push success is logged separately and reconciled by §11.4.71 fetch-before-edit on the next interactive turn).

**(C) Push concurrency control: per-remote serialization, multi-remote parallelism.** `push_all.sh` MUST acquire a per-remote flock (`.git/.push.<remote>.lock`) so two concurrent invocations targeting the same remote serialize (avoid push-race / non-fast-forward), but invocations targeting DIFFERENT remotes run in parallel. This converts the prior 5-hour serial-stall pattern into a multi-stream pipeline where the operator's main work stream never blocks on the slowest mirror.

**(D) Failure surface.** Backgrounded push failures land in `qa-results/push_failures/<timestamp>_<remote>.log`. The next interactive autonomous-loop tick MUST check that directory (per §11.4.87(A) "no external dependency is in-flight" check) and surface failures — re-push attempted automatically, or operator notified if auth/quota issue. Silent push-failure is a §11.4 PASS-bluff at the distribution layer.

**(E) Synchronous-push escape.** An explicit `--sync-push` CLI flag on `commit_all.sh` preserves the legacy synchronous behaviour for `--force-with-lease` paths (per §11.4.41 force-push merge-first audit) where the push outcome MUST gate the next step. This is the ONLY escape — without it, every push is backgrounded.

**Composes with** §2.1 (multi-upstream push norm — §11.4.88 makes it non-blocking), §9.2 (data safety — backgrounded push still uses hardlinked-backup pre-op), §11.4.41 (force-push merge-first — uses `--sync-push` escape), §11.4.42 (iteration discipline — endless-loop ticks no longer waste budget on remote-network latency), §11.4.71 (fetch-before-push merge-first — applies before background push spawns), §11.4.87 (endless-loop / zero-idle — §11.4.88 is the implementation seam that makes §11.4.87(B) genuinely zero-idle for the dominant blocker class).

**Pre-build gate** `CM-COVENANT-114-88-PROPAGATION` enforces this anchor literal in every CLAUDE.md / AGENTS.md / QWEN.md across the canonical fleet. Pre-build gate `CM-BACKGROUND-PUSH-WIRED` verifies `commit_all.sh` releases flock before `do_push` AND spawns push via `nohup ... &` AND `push_all.sh` acquires per-remote flock. Paired §1.1 meta-test mutations strip the load-bearing literals → gates FAIL.

**Canonical authority:** this Constitution.md §11.4.88 in the HelixConstitution submodule (`git@github.com:HelixDevelopment/HelixConstitution.git`).

**Non-compliance is a release blocker.** Synchronous push (without `--sync-push` flag) is severity-equivalent to a §11.4 PASS-bluff at the project-execution layer. No escape hatch beyond `--sync-push` for §11.4.41 force-push events.

---

### §11.4.113 — Absolute no-force-push + merge-onto-latest-main mandate (User mandate, 2026-06-03)

**Short tag:** `absolute-no-force-push`.

**Forensic anchor — verbatim user mandate (2026-06-03):**

> "Any force-push is strictly forbidden! We must for every Submodule take as a base latest commit on Submodule's main (or master) branch, then on top of it carefully to merge all changes that have to be pushed! Once all merging is carefully done we perform commit and push to all Submodule's upstreams!"

**The mandate — force-push is STRICTLY FORBIDDEN, with NO exception.** Any force-push — `git push --force`, `git push --force-with-lease`, `git push +<ref>`, or any history-rewriting operation that overwrites a remote ref non-fast-forward — is forbidden against every repository this Constitution governs (every consuming project's main repo, this constitution submodule, every owned submodule, every nested submodule, every upstream of each). There is no escape hatch, no operator-approval path, no "after a merge-first audit" path. The merge-onto-latest-main procedure below is ALWAYS available, so a force-push is NEVER necessary; eliminating the need eliminates the operation.

**The mandated 6-step integration procedure** (for every repo/submodule whose local has commits to publish OR whose mirrors have diverged):

1. **Fetch all remotes** — `git fetch --all --prune --tags` against `origin` + every configured upstream; capture the output as evidence.
2. **Set the base to the LATEST commit on the canonical `main`/`master` branch** — the most-advanced mirror tip across all upstreams. The integration target is that tip, never a stale local branch point.
3. **Carefully MERGE every change that must be published on top of that base** — a union merge that preserves BOTH sides (local commits AND every remote-side commit). NEVER `-s ours` (it silently discards the remote side), NEVER a rebase/reset/`--allow-unrelated-histories` that could drop commits (per §9 no-commit-loss). The merge commit MUST descend from every mirror tip so that every subsequent push is a clean fast-forward.
4. **Resolve every conflict carefully** so nothing is broken, lost, or corrupted on either side — no conflict markers anywhere (`grep -rn '^<<<<<<< \|^=======$\|^>>>>>>> '` returns empty across governance + source + test files), no file silently dropped, every previously-passing gate/test still passes on the integrated tree (per §11.4.4 + §11.4.40), every captured-evidence artefact still validates.
5. **Commit the merge** — stage only the intended files (NEVER `git add -A` inside a submodule with untracked build content per §11.4.30), commit the carefully-resolved merge.
6. **Push the result to ALL upstreams** — each push is a fast-forward because the merge commit descends from every mirror tip, so NO force is ever needed. If an upstream still reports non-fast-forward (a sibling landed work between step 1 and the push), do NOT force — return to step 1 for that upstream, fetch its new tip, MERGE it (union, preserve both), re-validate step 4, and re-push.

**Tightens §11.4.41 / §11.4.71 / §9.2 / CONST-043 — force-push escape hatch REMOVED.** §11.4.41 (Pre-Force-Push Merge-First Mandate), §11.4.71 (Pre-Push Fetch + Investigate + Integrate), §9.2 (Force-push requires explicit user authorization), and CONST-043 previously PERMITTED a force-push after a merge-first pipeline + per-operation operator approval. §11.4.113 supersedes that permitting stance: even WITH operator approval, even AFTER a clean merge-first audit, a force-push is forbidden — because the merge-onto-latest-main path in this clause is always available and always sufficient, force is never necessary and therefore never authorised. Those clauses' merge-first/fetch-first machinery REMAINS in force as the integration discipline; only their terminal "...then force-push" step is struck. §9.2's destructive-operation §9 backup discipline still applies to any non-push history operation, but a history-rewriting *push* is simply not performed.

**No escape hatch.** No `--force`, no `--force-with-lease`, no `+<ref>` push, no `--no-verify` to slip a forced ref past a hook, no "operator authorised the force-push" path, no "lease semantics unavailable so plain --force is OK" path. A force-push that lands on any remote is a critical defect regardless of how briefly it persisted, severity-equivalent to a §11.4 PASS-bluff at the data-safety layer (per §9).

**Classification:** universal (§11.4.17) — an absolute-no-force-push + merge-onto-latest-main integration discipline is platform-neutral and reusable across every repository in every consuming project; nothing here references a particular project, vendor, hardware, or region.

**Composes with** §2.1 (multi-upstream push is the norm — step 6 fans out to all), §9 / §9.2 (absolute data safety — §11.4.113 is the no-loss push discipline that makes force-push unnecessary), §11.4.4 (test-interrupt + clean-baseline retest — step 4 audit), §11.4.6 (no-guessing — remote state is not knowable without the step-1 fetch), §11.4.26 (constitution-submodule update workflow — its conflict-resolution step is this procedure), §11.4.37 (fetch-before-edit — step 1 generalised to fetch-before-push), §11.4.40 (full-suite retest authority for the integrated tree), §11.4.41 (force-push merge-first — TIGHTENED: merge-first stays, the force-push step is removed), §11.4.71 (pre-push fetch + integrate — TIGHTENED the same way), §11.4.88 (background-push — the detached push still follows this fast-forward-only discipline), CONST-043 (per-operation authorization — TIGHTENED: no force-push is authorisable).

**Propagation.** Propagation gate `CM-COVENANT-114-113-PROPAGATION` enforces the literal anchor `11.4.113` across the consumer fleet; paired §1.1 meta-test mutation strips the literal → the gate FAILs. Recommended per-family gate `CM-NO-FORCE-PUSH-ABSOLUTE` (scans tracked scripts + hooks for any `push --force` / `push --force-with-lease` / `push +<ref>` invocation and rejects it; a §11.4.109-class PreToolUse guard blocks the force-push command class at the tool-call boundary); paired §1.1 mutation injects a `git push --force` into a tracked script → the gate FAILs. (Gate-code implementation lands as a separate work item; this anchor defines the contract.)

**Canonical authority:** this Constitution.md §11.4.113 in the HelixConstitution submodule. All consuming projects restate + cite via §11.4.35 inheritance.

Non-compliance is a release blocker regardless of context. No escape hatch — no `--force`, `--force-with-lease`, `--allow-force-push`, `--force-push-authorised`, `--skip-merge-onto-main` flag exists.

---

### §11.4.121 — No-commit-while-build-writes-tracked-artifacts mandate (1.1.8-dev remediation, 2026-06-03)

**Short tag:** `no-commit-during-artifact-write`.

**Forensic anchor (genericised, 2026-06-03).** The build pipeline's per-component build steps write produced artifacts (forked-app APKs) INTO tracked directories that are under version control (`prebuilt_apps/`). Running `git add -A` / a commit while those steps are mid-write stages a PARTIAL or stale artifact — a race between the build writing the file and git reading it — so the commit captures a half-written or pre-rebuild artifact. The remediation deferred the commit to BUILD-COMPLETION: the tree is quiescent (no build step writing tracked files) AND the freshly-built artifacts are captured whole (no stale prebuilt in git). This is the artifact-write analogue of §11.4.84 (no commit while a mutation gate is in flight) at the build-output layer.

**The mandate.** A commit (especially `git add -A` / any broad stage) MUST NOT run while a build / packaging / generation step is actively writing artifacts INTO tracked directories. Doing so races the writer and stages a partial or stale artifact — the commit captures bytes that are mid-write or pre-rebuild, a §11.4.108 SOURCE→ARTIFACT integrity failure landed in version control. The commit MUST be deferred until the build step that writes tracked artifacts has COMPLETED, so that: (1) the working tree is quiescent at the artifact layer (no step writing a tracked file); (2) the committed artifacts are the FRESH, whole outputs of the completed build (no stale pre-rebuild artifact, no half-written file). Before committing tracked build outputs, the committer MUST verify the writing step finished (process exit, completion marker, or per-artifact mtime ≥ build-start) — a build still in flight that writes tracked dirs is a HOLD on the commit, not a race to win.

**Composition with §11.4.84.** §11.4.84 forbids committing while a mutation gate is in flight in the checkout (mutation residue). §11.4.121 is the BUILD-OUTPUT analogue: forbid committing while a build is in flight WRITING TRACKED ARTIFACTS (partial/stale artifact residue). Both close the same class of defect — a commit captures transient, non-final tree state — at two different write-sources (mutation experiments vs build outputs). Where build outputs land OUTSIDE version control (gitignored `out/` / `dist/`), the race does not apply; the mandate binds specifically to build steps writing into TRACKED directories.

**Honest boundary (§11.4.6).** "The build probably finished" is not "the build finished" — verify with a completion signal (exit code / marker / mtime), not an assumption, before committing tracked artifacts. Committing source changes that DON'T touch the build's tracked-artifact directories is fine mid-build (those files are not being written by the build); the hold applies only to the tracked dirs the in-flight build writes.

**Classification:** universal (§11.4.17) — deferring commit until a tracked-artifact-writing build completes is a platform-neutral commit-integrity discipline reusable by ANY project whose build writes produced artifacts into version-controlled directories; the consuming project supplies which build steps write which tracked directories and its completion-signal mechanism per §11.4.35. The PROJECT-SPECIFIC instance (which tracked directory — e.g. a prebuilt-apps directory — and which build steps write it) is recorded in the consuming project's own governance per §11.4.35.

**Composes with** §11.4.6 (no-guessing — verify build completion, never assume), §11.4.30 (no-versioned-build-artifacts — artifacts that ARE legitimately tracked, like signed prebuilts, are the exact case this mandate protects from partial commit; gitignored build outputs are exempt), §11.4.58 / §11.4.103 (parallel-development — the commit/merge stage is serialized AFTER the build stage for this reason), §11.4.84 (working-tree quiescence — §11.4.121 is its build-output analogue), §11.4.88 (background-push — commit timing is decoupled from push, but the commit itself still waits for artifact-write completion), §11.4.108 (four-layer fix-verification — a partial/stale committed artifact is the ARTIFACT-layer integrity failure this prevents from entering version control), §11.4.96 (safe-parallel-work-with-long-build — committing tracked build outputs mid-build is an UNSAFE operation in its catalogue).

**Propagation.** Propagation gate `CM-COVENANT-114-121-PROPAGATION` enforces the literal anchor `11.4.121` across the consumer fleet; paired §1.1 meta-test mutation strips the literal → the gate FAILs. Recommended per-family gate `CM-NO-COMMIT-DURING-ARTIFACT-WRITE` (the commit wrapper refuses to stage tracked build-artifact directories while a build step writing them is in flight — checks a build-in-progress lock / completion marker); paired §1.1 mutation removes the build-in-flight check from the commit wrapper → the gate FAILs. (Gate-code implementation lands as a separate work item; this anchor defines the contract.)

**Canonical authority:** this Constitution.md §11.4.121 in the HelixConstitution submodule. All consuming projects restate + cite via §11.4.35 inheritance.

Non-compliance is a release blocker regardless of context. No escape hatch — no `--commit-during-build`, `--stage-partial-artifact-OK`, `--assume-build-finished`, `--skip-build-completion-check` flag exists.

---

**§11.4.179 — Corruption-isolated parallel git streams (own-.git independent clones, not shared-common-dir worktrees) (User mandate, 2026-07-04).** When corruption-isolation is a requirement, parallel git work streams MUST each be an isolated repository with its OWN `.git` (own object store, own index, own lock namespace), NOT `git worktree` checkouts sharing one common `.git`. A shared common-dir is a single point of failure: one stale `index.lock` / `.commit_all.lock` / `.push_all.lock` freezes EVERY stream at once (the observed 9-h all-track freeze, 2026-07-04), and one corrupted object store loses every stream. Each stream's `git rev-parse --git-common-dir` MUST resolve INSIDE the stream's own tree; a common-dir resolving to a shared parent is a violation. Where CoW/reflink disk-feasibility is the constraint, use the §11.4.167 reflink-clone-with-own-`.git` path — a btrfs/XFS/ZFS/APFS reflink shares extents on disk while keeping a per-stream `.git`, so isolation and disk-feasibility are BOTH satisfied. Honest boundary (§11.4.6): own-`.git` isolation contains lock/corruption blast radius — it does NOT remove the need for per-repo stale-lock reaping (§11.4.180) nor for ff-only no-force integration (§11.4.113). Composes §11.4.167 (feature work-stream lifecycle / CoW clone) / §11.4.119 (single-resource-owner) / **§11.4.176** (the multi-track work-division + exactly-once-claim + device-lock arbitration anchor) / §9.2 (data safety) / §11.4.58 (parallel PWU). Classification: universal (§11.4.17) — the consuming project supplies its reflink mechanism + clone layout per §11.4.35. Propagation gate `CM-COVENANT-114-179-PROPAGATION` (literal `11.4.179`) + recommended gate `CM-GIT-STREAMS-OWN-COMMON-DIR` (every registered parallel stream's `git rev-parse --git-common-dir` resolves inside its own tree, never a shared parent) + paired §1.1 meta-test mutation (register a stream whose common-dir points to a shared parent → gate FAILs; strip the literal → propagation gate FAILs; gate-code = separate work item). **Precedence note (2026-10-26, §11.4.288, relayed operator decisions (1) and (3), not verbatim).** Where this anchor assumes a per-feature or per-track branch as the standing place of work, read it under §11.4.288: work is made on `main` by default; a branch, worktree or clone is a vehicle only when strictly necessary and is landed fast-forward-only and retired before the item counts done; the claim, label, track and device-lock mechanics here apply unchanged to work on `main`. Own-`.git` per-track clones are vehicles: kept only for the necessity recorded under §11.4.288(B)(2) and retired after landing under §11.4.288(B)(4); they are not a standing state. Where this anchor and §11.4.288 differ, §11.4.288 governs. **Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.179. Non-compliance is a release blocker. No escape hatch — no `--shared-common-git`, `--worktree-when-isolation-required`, `--skip-git-isolation` flag.

**§11.4.180 — Commit/push (single-writer) wrappers MUST auto-reap provably-stale locks before acquiring (User mandate, 2026-07-04).** Every commit / push / single-writer wrapper MUST, before acquiring its own lock, auto-reap any PROVABLY-stale git lock — a lock whose recorded holder PID is DEAD (`kill -0` fails), OR (no PID recorded) older than a defined threshold AND with no live wrapper/git process holding that repo. The reap covers the wrapper's own lock plus the git-internal existence-based locks (`index.lock`, `HEAD.lock`, `refs/**/*.lock`) that git does NOT auto-release on holder death. It MUST NEVER remove a lock whose holder is ALIVE (removing a live-held lock corrupts a concurrent writer — §9.2). Each reap decision (REAPED / KEPT + reason) is logged as captured evidence (§11.4.6 — liveness PROVEN via `kill -0`, never assumed). A wrapper that blocks indefinitely on a dead-holder lock (the observed 9-h freeze, 2026-07-04) is a violation. Honest boundary (§11.4.6): reaping clears dead-holder deadlock — it does NOT substitute for the own-`.git` isolation of §11.4.179 (which shrinks the blast radius from all-streams to one). Composes §11.4.84 (working-tree quiescence) / §11.4.88 (commit-lock-release-immediately + detached push) / §11.4.6 (no-guessing) / §9.2 (data safety) / §11.4.116 (evidence stream) / §11.4.179 (own-`.git` isolation companion). Classification: universal (§11.4.17) — the consuming project supplies its concrete wrapper + reap helper + stale-age threshold per §11.4.35. Propagation gate `CM-COVENANT-114-180-PROPAGATION` (literal `11.4.180`) + recommended gate `CM-WRAPPER-STALE-LOCK-AUTO-REAP` (every single-writer wrapper reaps provably-stale locks before acquiring, never removes a live-held lock, and logs each REAPED/KEPT decision) + paired §1.1 meta-test mutation (make the reaper remove a live-held lock, OR skip the reap-before-acquire step → gate FAILs; strip the literal → propagation gate FAILs; gate-code = separate work item). **Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.180. Non-compliance is a release blocker. No escape hatch — no `--skip-stale-lock-reap`, `--force-remove-live-lock`, `--block-on-dead-holder` flag.

**§11.4.181 — Consistent controlled feature-branch naming: one feature/logic-group ⇒ exactly ONE canonical branch name across the main repo + all owned submodules (User mandate, 2026-07-05).** **Forensic anchor — verbatim user mandate (2026-07-05):** "System MUST pay attention not to create multiple feat. branches with different names for one same feature or group of workable items / features! Naming MUST BE consistent and carefully controlled! This MUST BE part of the constitution too and carefully risk-free handled! No mistakes can happen! There MUST NOT be any false results, mis-alignments, inconsistency or bluff of any kind anywhere!" One feature / logical group of workable items MUST map to EXACTLY ONE canonical branch name, used IDENTICALLY on the main repo AND on every owned submodule the group touches — NEVER two (or more) differently-named branches for the same feature/group, NEVER a per-repo naming drift. The mandate (ALL hold): (1) **Single canonical name per group.** For each feature/logical-group a single canonical branch name is minted ONCE (per the §11.4.167 D scheme: `feature/<slug>` on the branch axis + `<prefix>-<base>-feat-<slug>` on the tag axis, `<slug>` lowercase snake/kebab per §11.4.29). That exact string is the branch name on the main repo AND on every touched owned submodule; an untouched submodule stays on its base branch (it is NOT force-branched), but any submodule that IS branched for this group MUST use the identical canonical name. (2) **Single source of truth for branch names — look up, never re-invent.** The canonical name is recorded ONCE in a tracked registry and every subsequent branch creation for that group LOOKS IT UP rather than re-deriving/re-typing it. Bind this to the §11.4.176 exactly-once claim registry / the §11.4.93 workable-items DB `logic_group → branch` mapping (a `branch_name` field on the group/claim record): the claim that reserves a feature/group ALSO reserves its canonical branch name, so a second stream working the same group reads the same name instead of minting a divergent one. Creating a branch whose name does NOT match the registry's canonical name for that group — OR minting a SECOND canonical name for a group that already has one — is a §11.4.181 violation (a §11.4.6 no-guessing violation: the branch name is a looked-up FACT, never an ad-hoc re-invention). (3) **Mechanical enforcement (§11.4.75).** A pre-build/commit gate `CM-BRANCH-NAME-CONSISTENCY` verifies that every live feature branch (main repo + each owned submodule) maps to a registered feature/logical-group AND carries the identical registered canonical name across the main repo and every touched submodule; it FAILs on (a) an unregistered feature-branch name, (b) two differently-named branches bound to the same group, (c) a submodule branch whose name diverges from the group's main-repo canonical name. Paired §1.1 mutation: register a single group under two divergent branch names (or point a submodule branch at a name ≠ the group's canonical name) → the gate FAILs; restore → PASS. (4) **Risk-free reconciliation — no force, no loss (§9.2 / §11.4.113 / §11.4.84).** When a mis-named / duplicate branch is discovered, reconciling it to the canonical name MUST preserve every commit: create/checkout the canonical branch at the merge-base, MERGE the mis-named branch's commits onto it (union, no `-s ours`/rebase/reset that drops commits per §11.4.113 step 3), verify no commit lost (`git log <canonical>..<misnamed>` empty after merge) + no conflict markers, push fast-forward to all upstreams (NEVER force-push — the canonical branch descends from the mis-named tip), THEN retire the mis-named branch only after the merge is confirmed on all mirrors; delete-before-merge is forbidden. Honest boundary (§11.4.6): "the branches are probably the same feature" is NOT a determination — bind the branch to a group via the registry (claim id / logic-group id), never guess two branches are "the same feature" without the registry record. Classification: universal (§11.4.17) — a platform-neutral naming-discipline reusable across any multi-repo/multi-submodule project; the consuming project supplies its concrete registry (claim registry / workable-items DB), branch/tag scheme, and owned-submodule set per §11.4.35. Composes §11.4.167 (feature work-stream lifecycle / D branch+tag scheme) / §11.4.176 (exactly-once claim registry — the branch-name reservation rides the claim) / §11.4.178 (track-qualified identity — a track-qualified session/lock key is distinct from the shared cross-track feature-branch name; both hold) / §11.4.179 (own-`.git` streams still share ONE canonical feature-branch name across their independent repos) / §11.4.28 (owned-submodule set) / §11.4.29 (lowercase snake/kebab slug) / §11.4.93 (workable-items DB `logic_group`) / §11.4.113 (no-force merge-onto-latest) / §11.4.84 (quiescence) / §9.2 (no-loss) / §11.4.6 (branch name is a looked-up fact) / §11.4.75 (mechanical enforcement). Propagation gate `CM-COVENANT-114-181-PROPAGATION` (literal `11.4.181` across the consumer fleet) + recommended gate `CM-BRANCH-NAME-CONSISTENCY` + paired §1.1 meta-test mutation (register one group under two divergent branch names → gate FAILs; strip the literal → propagation gate FAILs; gate-code = separate work item). **Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.181. Non-compliance is a release blocker. No escape hatch — no `--allow-divergent-branch-names`, `--skip-branch-registry`, `--rename-branch-freely`, `--per-repo-branch-name-OK`, `--two-names-one-feature-OK` flag. **[Precedence note, 2026-10-26: §11.4.288 (all work on `main`) governs where new work lands; a feature branch named under this anchor is a short-lived vehicle (§11.4.288(B)), and the naming rule applies to whatever vehicle exists.]**

**§11.4.188 — Regular main→feature merge cadence: every track / feature-branch MUST FREQUENTLY merge canonical `main` into itself DURING the work, never only at the end (User mandate, 2026-07-09).** Compact summary: every long-lived feature branch AND every parallel-development track (§11.4.58/§11.4.103 parallel streams; §11.4.167 feature work-streams; §11.4.176/§11.4.178/§11.4.179 multi-track) MUST regularly `git merge origin/main` (the canonical trunk/master) INTO its own branch THROUGHOUT the work — NOT only at the end — so no branch ever drifts far from main and the eventual back-merge stays a small, low-conflict, low-risk operation. GENERALISES §11.4.167(D) (trunk-merged-INTO-every-BIG-feature-STREAM, at minimum after every trunk tag / daily, `git merge` never rebase, stale-if-not-synced) from the big-work-item feature-stream lifecycle to EVERY feature branch on EVERY track — a small/medium feature branch, or any `git worktree`/CoW track that never earned a full §11.4.167 stream, is STILL bound to this cadence (the §11.4.167(D) discipline promoted to the general standalone rule; §11.4.167(D) remains its big-item specialisation). (1) **WHAT** — fetch the latest canonical `main`/`master` and merge it INTO the working branch, keeping the branch continuously close to trunk; a branch that has NOT integrated trunk within the cadence is flagged STALE (the exact long-lived-branch conflict-storm + integration-risk anti-pattern this forbids). (2) **CADENCE** — merge trunk in FREQUENTLY: after EVERY trunk tag, at minimum DAILY while the branch is live, AND before starting any significant new chunk of work on the branch — MANY SMALL merges, never one big deferred end-of-branch merge (small frequent merges minimise the divergence + conflict surface). (3) **HOW (safe-by-construction)** — MERGE, NEVER rebase a shared/tagged/pushed branch (no commit-loss, no history rewrite — §9/§11.4.113); FETCH-FIRST every remote before the merge (§11.4.37/§11.4.71 — remote state is unknowable without a fetch, §11.4.6); take a §9.2 hardlinked pre-op backup before any LARGE / conflict-heavy / risky merge; resolve every conflict CAREFULLY — ZERO conflict markers committed, ZERO file silently dropped, union of both sides preserved (§11.4.41 step 3 / §9 no-loss); integrate ONLY when the branch is QUIESCENT (§11.4.84 — no in-flight mutation gate, no unaccounted uncommitted work); prefer running the merge + its verification in the BACKGROUND parallel to the main stream so it never stalls other work (§11.4.88/§11.4.89/§11.4.103); NEVER force-push the merged result (§11.4.113 — the merged branch fast-forwards its own mirrors). (4) **CONSISTENCY + ANTI-BLUFF** — after EVERY merge the branch MUST be PROVEN consistent, never ASSUMED: a pre-build smoke gate runs post-merge (§11.4.42 step-3 smoke) and is GREEN, a `git grep` for conflict markers (`<<<<<<<` / `=======` / `>>>>>>>`) returns EMPTY, and no commit present pre-merge on either side is lost — captured evidence per §11.4.5/§11.4.69; a merge claimed "clean" without the post-merge smoke + marker-scan + no-lost-commit check is a §11.4/§11.4.1 bluff at the integration layer. (5) **HONEST BOUNDARY (§11.4.6)** — regular trunk-integration keeps the branch MERGEABLE + low-conflict; it does NOT by itself prove the branch's own work is correct (each change still crosses §11.4.108 runtime-signature + §11.4.40 retest), and it is NOT the approval-gated back-merge TO trunk (that stays §11.4.167(C)/§11.4.40/§11.4.41 no-merge-until-approved). Classification: universal (§11.4.17) — the consuming project supplies its canonical-trunk ref name, cadence unit, post-merge smoke-gate command, and per-track worktree/CoW mechanism per §11.4.35. Composes §9/§9.2/§11.4.6/§11.4.17/§11.4.37/§11.4.41/§11.4.42/§11.4.71/§11.4.84/§11.4.88/§11.4.89/§11.4.103/§11.4.113/§11.4.167/§11.4.176/§11.4.178/§11.4.179/§11.4.181. Propagation gate `CM-COVENANT-114-188-PROPAGATION` (literal `11.4.188`) + recommended gate `CM-REGULAR-MAIN-MERGE-INTO-FEATURE` (every live feature branch / track has integrated the canonical trunk within the declared cadence; its last integration is a real `git merge` not a rebase; the post-merge smoke + zero-conflict-marker + no-lost-commit checks passed) + paired §1.1 mutation (let a live branch go stale past the cadence, OR record a rebase of a shared branch in place of a merge, OR commit a conflict marker → the gate FAILs; gate-code = separate work item). **Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.188. Non-compliance is a release blocker. No escape hatch — no `--skip-main-merge`, `--merge-only-at-end`, `--rebase-shared-branch`, `--defer-trunk-sync`, `--no-post-merge-smoke`, `--force-push-after-merge`, `--big-items-only-trunk-sync` flag. **[Precedence note, 2026-10-26: under §11.4.288 new work is made on and merged to `main`, so the merge cadence applies to a vehicle branch that still exists; `main` into branch merges remain governed here, and the direction of landing is governed by §11.4.288(C.5).]**

### §11.4.195 — Branch-structure governance: taxonomy + merge-after-live-QA + flavor/product non-merge (User mandate, 2026-07-14)

**Forensic anchor — verbatim operator rules (2026-07-14):**

> 1. Branch taxonomy: `feat/<NAME_OF_FEATURE>`, `product/<NAME_OF_PRODUCT>`, `flavor/<NAME_OF_FLAVOR>` (extends §11.4.181 / §11.4.167(D)).
> 2. Tracks on FEATURE branches or `main` MUST — after full confirmation + validation + verification + full LIVE MANUAL TESTING (§11.4.185) — MERGE their work to `main` COMPLETELY (all submodules + main repo), ff-only, NEVER force-push (§11.4.113), no commit lost (§9.2) (extends §11.4.167(I) [sic: clause (C); see §11.4.288(C.4)] / §11.4.188).
> 3. Tracks with an entirely-new FLAVOR/PRODUCT do ALL work on a flavor branch AND/OR product branch (both may exist) — this product-line work does NOT merge to `main` the same way.
> 4. Commit + push ALL branches to ALL upstreams (§2.1), ff-only.

Every controlled branch in a governed repository MUST belong to one of THREE canonical taxonomy classes, and each class carries a distinct integration lifecycle:

**(A) Taxonomy (extends §11.4.181 / §11.4.167(D)).** A branch's PREFIX declares its class and its lifecycle:

| Prefix | Class | Integration lifecycle |
| --- | --- | --- |
| `feat/<NAME_OF_FEATURE>` | FEATURE | merges to `main` after full live-manual-QA (clause B) [Amended 2026-10-26 by §11.4.288(C.5): a `feat/*` vehicle lands on `main` at its source-correctness GO; live manual QA tests builds cut from `main`; see clause (E)] |
| `product/<NAME_OF_PRODUCT>` | PRODUCT line | does NOT merge to `main` the standard way (clause C) [Amended 2026-10-26 by §11.4.288(C.5): merges to `main` as a §11.4.251 data pack; see clause (E)] |
| `flavor/<NAME_OF_FLAVOR>` | FLAVOR line | does NOT merge to `main` the standard way (clause C) [Amended 2026-10-26 by §11.4.288(C.5): merges to `main` as a §11.4.251 data pack; see clause (E)] |

The `<NAME_*>` slug is lowercase snake/kebab (§11.4.29). The canonical branch NAME for a feature / logical group is minted ONCE and used IDENTICALLY across the main repo AND every touched owned submodule (§11.4.181) — recorded once in the §11.4.176 exactly-once claim registry / the §11.4.93 workable-items `logic_group → branch` mapping and LOOKED UP, never re-invented (§11.4.6). An untouched submodule stays on its base branch. The prefix STRINGS above are the operator-canonical form; a project already using a different feature-prefix convention (e.g. `feature/…`) is compliant so long as that convention is the ONE canonical name for the group per §11.4.181 — reconciling an inconsistent set of names is the §11.4.181 risk-free MERGE-onto-canonical path (ff-only, no commit lost, NEVER a rename that drops commits), never a silent rename (§11.4.6).

**(B) FEATURE / main tracks — MERGE-TO-MAIN-AFTER-LIVE-QA.** A track working on a `feat/*` branch (or on `main` directly) MUST, before merging its work to `main`, satisfy IN ORDER: full confirmation + validation + verification (automated four-layer per §11.4.4(b) + §11.4.40 full-suite retest) THEN full **LIVE MANUAL TESTING** by the QA team (§11.4.185 — the FINAL human sufficiency gate; automated GREEN is necessary but NOT sufficient). Only after §11.4.185 confirmation may the merge proceed, and it MUST be COMPLETE — the main repo AND every touched owned submodule — integrated **ff-only** onto the latest `main` (§11.4.113 merge-onto-latest-main), **NEVER force-push** (§11.4.113), with **NO commit lost / NO history rewrite** (§9.2 / §11.4.41 step 3: union, zero conflict markers, zero dropped files), pushed to **ALL upstreams** (§2.1, ff-only). This is §11.4.167(C) (no-merge-until-approved) + §11.4.188 (regular trunk-integration keeps the branch mergeable) — §11.4.195 binds the §11.4.185 live-manual-QA gate as an explicit precondition of the approval-gated back-merge. *[Amended 2026-10-26 by §11.4.288(C.5), operator decision 2026-10-26: a `feat/*` vehicle lands on `main` at its source-correctness GO; the §11.4.185 live manual QA tests builds cut from `main` and confirms the release or tag, not the landing; see clause (E).]*

**(C) FLAVOR / PRODUCT lines — DO-NOT-MERGE-TO-MAIN-THE-SAME-WAY.** A track producing an ENTIRELY-NEW flavor and/or product line (a distinct downstream product, not a feature destined for the trunk) does ALL its work on a `product/<NAME>` AND/OR `flavor/<NAME>` branch (BOTH may exist for one line — a product line may carry a product branch AND a flavor branch simultaneously). This product-line work does NOT flow back into `main` via the clause-B merge — it is a divergent line with its own release lifecycle. It STILL obeys §11.4.113 (no force-push), §9.2 (no commit lost), §2.1 (push all branches to all upstreams, ff-only), and §11.4.188 (it MAY still merge `main` INTO itself to stay close to trunk — trunk-into-line is permitted and encouraged; it is the line-into-trunk direction that clause B gates and clause C withholds for product/flavor lines). *[Amended 2026-10-26 by §11.4.288(C.5), operator decision 2026-10-26: `product/*` and `flavor/*` lines merge to `main` and become §11.4.251 data packs on `main`; see clause (E).]*

**(D) Push discipline (§2.1 / §11.4.113).** Commit + push ALL branches (feature, product, flavor) to ALL configured upstreams, ff-only, NEVER force-push. New branch creation is inherently ff (a new ref loses nothing, §9.2). Branch creation from an existing HEAD (`git branch <name> <sha>`) is non-disruptive (does not touch the working tree / index / other refs) and MAY proceed even in a dirty working tree under §11.4.84 provided no commit is in-flight (`.git/index.lock` absent, no live `git-commit`/`pack-objects`).

**(E) Amendment of 2026-10-26 (§11.4.288, operator decisions (1) and (2), i.e. questions D-1 and D-3, relayed by the conductor, not verbatim).** Under §11.4.288 all work lives on `main`. Clause (B): a `feat/*` branch is a vehicle (§11.4.288(B)); its work lands on `main` fast-forward-only as soon as it holds its source-correctness GO, and the §11.4.40 full-suite retest plus the §11.4.185 live manual QA are preconditions of the RELEASE TAG cut from `main`, not of the landing; unfinished work stays latent on `main` (§11.4.230(D.2)). Clause (C): `product/*` and `flavor/*` lines merge to `main`; what made a variant distinct becomes a §11.4.251 data pack on `main` (one code copy, per-variant configuration, assets and capability descriptors as data), and a variant build is cut from `main` with its data pack selected; migrating an existing line is tracked work (§11.4.197). Clauses (A) (naming, now for vehicles) and (D) (push discipline) stay. The recommended gate `CM-BRANCH-TAXONOMY-CLASS` keeps its name and now reads: a release tag on `main` cites a §11.4.185 confirmation, and no own repository holds a long-lived `feat/`, `product/` or `flavor/` branch with unique commits. Where this clause and §11.4.288 differ, §11.4.288 governs.

Honest boundary (§11.4.6): this anchor governs branch STRUCTURE + integration DIRECTION; it does NOT by itself prove any branch's work correct (each change still crosses §11.4.108 runtime-signature + §11.4.40 retest + §11.4.185 manual-QA).

Classification: universal (§11.4.17) — a platform-neutral branch-structure discipline reusable across any multi-track project; it references no project-specific hardware / vendor / region / asset, and is a strict generalisation of §11.4.181 (one-feature-one-canonical-branch-name) + §11.4.167(C)/(D) (feature work-stream lifecycle) + §11.4.188 (regular main→feature merge cadence) + §11.4.185 (manual-QA final confirmation). Composes §2.1 / §9 / §9.2 / §11.4.6 / §11.4.17 / §11.4.29 / §11.4.35 / §11.4.40 / §11.4.41 / §11.4.84 / §11.4.93 / §11.4.113 / §11.4.167(C)/(D) / §11.4.176 / §11.4.178 / §11.4.181 / §11.4.185 / §11.4.188 / §11.4.191. Propagation gate `CM-COVENANT-114-195-PROPAGATION` (literal `11.4.195` across the consumer fleet) + recommended gate `CM-BRANCH-TAXONOMY-CLASS` (every controlled branch's prefix is one of `feat/` | `product/` | `flavor/` | the reserved bases `main`/`master`; a `product/`|`flavor/` branch is NOT the source of a merge onto `main`; a `feat/`|`main` back-merge cites a §11.4.185 manual-QA confirmation) + paired §1.1 mutation (a `product/*` branch merged onto `main`, OR a `feat/*` back-merge with no §11.4.185 citation → gate FAILs; strip the literal → propagation gate FAILs; gate-code = separate work item).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.195.

Non-compliance is a release blocker regardless of context. No escape hatch — no `--any-branch-prefix-OK`, `--merge-product-to-main`, `--skip-live-qa-before-merge`, `--force-push-branch`, `--partial-submodule-merge` flag.

### §11.4.234 — Dedicated hook-validation script: hook checks run as an explicit stage of a dedicated commit/push script, and the commit/push mechanism is ALWAYS unblocked (operator mandate, 2026-07-26)

Forensic anchor (genericised): a consumer project wired its full local CI gate as an automatic git `pre-push` hook (`core.hooksPath` → hook → multi-minute build/test/sweep stage on EVERY push). The result, captured 2026-07-26: routine pushes took many minutes each, and when one gate stage inside the hook failed or stalled, the push was rejected outright — the commit/push mechanism itself became blocked, with pending commits stranded locally and no operator-usable path forward short of a forbidden `--no-verify` bypass. The gate logic was sound; wiring it as an uninterruptible implicit hook on the commit/push code path was the architectural flaw — an edge-triggered enforcer (§11.4.233) placed directly on the operator's only forward path, violating the §2 single-entrypoint discipline by making the entrypoint unusable.

The mandate, ALL of which hold:

**(A) DEDICATED SCRIPT AS THE SINGLE COMMIT/PUSH ENTRYPOINT.** Every consumer MUST ship a dedicated, executable, idempotent script (Lava binding: `scripts/commit-push-all.sh`; consumers bind their own path as DATA per §11.4.35) that runs, in order: (1) submodule/workspace sync, (2) commit of all pending state, (3) the hook validations as an EXPLICIT stage — the unmodified hook logic fed the real push range, Layer-cheap checks always, long gates stage-separated, (4) push to ALL configured upstreams (§2.1), (5) a closing green/clean verification (clean status + zero unpushed commits, recursive over submodules). The script prints per-stage evidence and is safe to re-run; direct `git commit`/`git push` on the main repo ceases to be the routine workflow (§2).

**(B) HOOKS MUST NOT BLOCK THE MECHANISM.** Automatic git hooks wired via `core.hooksPath` MUST NOT gate routine commit/push in a way that can leave the repository uncommittable or unpushable. Disconnecting means: `core.hooksPath` unset, the hook file itself preserved UNMODIFIED in the repo, and `--no-verify` NEVER used as the routine path. Validation relocates from the implicit hook to the explicit script stage (A) and to tag/release-time gates — it is never deleted.

**(C) NO GATE IS LOST.** Every check the disconnected hook performed MUST remain executed — by the dedicated script's validation stage, by the tag/release gate, or by a documented scheduled run. Dropping a check silently because the hook no longer fires is a §11.4 PASS-bluff at the process layer ("the gate still exists" while nothing invokes it); the script's stage list MUST name every check it runs and every check it defers, with the deferral target recorded.

**(D) ALWAYS-UNBLOCKED INVARIANT.** The commit/push mechanism MUST always be able to complete. A failing validation yields a clear per-check report plus a documented remediation path — never an opaque hung or rejected push. Long gates (multi-minute build/test/sweep stages) MUST be separable from the cheap checks and skippable via an explicit, documented flag (Lava binding: `LAVA_SYNC_SKIP_CI=1`), with every skip recorded in the commit message or evidence pack so the deferred gate is tracked, never forgotten. The escape hatch is a recorded deferral, not a bypass: the skipped gate remains owed and is caught at the next full run or tag gate.

**Honest boundary (§11.4.6).** This anchor relocates WHERE validation executes (implicit hook → explicit script stage + release gates); it does NOT weaken any substantive gate — the Sixth/Seventh-Law-equivalent anti-bluff covenant, the tag-time full gate, and §11.4.32's sweep-after-constitution-pull all still bind at their own seams. It does NOT mandate deleting hooks (the hook file is preserved), does NOT authorise `--no-verify` as routine practice, and does NOT make a failing gate pass — it makes the mechanism reachable while the failure is remediated. Composes §2 / §2.1 (single entrypoint + all-upstreams push — this anchor keeps that entrypoint usable), §11.4.32 (sweep still runs, now as a named stage), §11.4.113 (no force-push history-rewrite — the unblocked path never rewrites), §11.4.201 (the script is a guard: a false GREEN verification is a FAIL-bluff), §11.4.227 (amendment discipline), §11.4.233 (the commit/push path is a gated transition the anti-mess control plane reconciles).

Classification: universal (§11.4.17) — no hardware/vendor/project literal; consumers supply their script path, upstream-remote list, cheap-vs-long gate split, and skip-flag name as DATA per §11.4.35. Propagation gate `CM-COVENANT-114-234-PROPAGATION` (literal `11.4.234`) + recommended mechanism gates `CM-DEDICATED-HOOK-VALIDATION-SCRIPT` (A) / `CM-HOOKS-NEVER-BLOCK-PUSH` (B) / `CM-NO-GATE-LOST-ON-HOOK-DISCONNECT` (C) / `CM-COMMIT-PUSH-ALWAYS-UNBLOCKED` (D) + paired §1.1 mutations (wire the full gate back as an automatic blocking pre-push hook → (B) FAILs; disconnect the hook AND drop a check from every stage → (C) FAILs; a validation failure that strands commits with no remediation report → (D) FAILs; strip the literal → propagation FAILs; gate-code = separate work item, NOT claimed shipped §11.4.6/§11.4.227). No escape hatch beyond the recorded (D) deferral — no `--no-verify-routine`, `--skip-all-gates-silently`, `--delete-blocking-hook`, `--push-without-any-validation` flag.

### §11.4.252 — Fail-closed-on-dangerous-combination for mutating / credential surfaces (research-derived, 2026-08-15)

Full anchor per Phase 3 landing brief §11.4.252. Every code path COMBINING ≥ 2 dangerous capabilities MUST FAIL CLOSED — refuse operation unless every capability's precondition verifiably satisfied — NEVER fail open on ambiguous/missing/unresolvable input. Security-engineering generalisation of §11.4.201 guard-honesty applied to code paths where false-negative blast radius dwarfs operator inconvenience of false-positive. DANGEROUS-COMBINATION TAXONOMY: (1) MUTATION of shared resource (DB / filesystem / container state / config), (2) UNTRUSTED INPUT (user string / network bytes / external env var / unverified file), (3) CREDENTIAL ACCESS (secret read / authenticated API call / signing key use), (4) EXTERNAL SIDE EFFECT (email / webhook / MQ publish / payment endpoint), (5) SHELL / EXEC (subshell / binary with user-influenced args / template eval with user values), (6) IRREVERSIBLE (delete / drop / truncate — §11.4.113 force-push already absolutely forbidden). Any path combining ≥ 2 = dangerous-combination, MUST fail closed. INVARIANT: (1) VERIFY every precondition (authorization + input shape + credential presence + target identity); (2) REFUSE when ANY unverifiable with ERROR EXIT naming specific unresolved precondition; (3) EMIT captured evidence per §11.4.5 of refusal; (4) NEVER default to allow/proceed/retry-with-relaxed on ambiguity — §11.4.101 conservative-safe default = REFUSE. FAIL-OPEN ANTI-PATTERNS refused: `catch { /* ignore */ }`, `credential = credential || default`, `if (!valid) { log("warn"); return proceed(input); }`, `target = user_input || default_target`, unbounded `retry { dangerous(); }`. Distinct from graceful degradation. [MATERIAL-THIN: 6-class dangerous-combination taxonomy is a §11.4.17 generalisation of the fail-closed pattern's shape applied to specific dangerous surfaces; closed-set formalisation, not literal per-class enumeration.] Composes §11.4.5 / §11.4.6 / §11.4.10 (credentials specialisation) / §11.4.66 (operator escalation when refuse stuck) / §11.4.101 / §11.4.113 (max instantiation) / §11.4.194 / §11.4.201 / §1.1. Classification: universal (§11.4.17). Propagation gate `CM-COVENANT-114-252-PROPAGATION` (literal `11.4.252`) + recommended gate `CM-DANGEROUS-COMBINATION-FAIL-CLOSED` + paired §1.1 mutation.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.252. Non-compliance is a release blocker. No escape hatch — no `--fail-open-on-error`, `--swallow-exception`, `--default-missing-credential`, `--proceed-on-ambiguous-input`, `--retry-until-succeeds` flag.

---

### §11.4.253 — Idempotency under retry + DB-level durable uniqueness guard (research-derived, 2026-08-15)

Full anchor per Phase 3 landing brief §11.4.253. Every retryable operation (network calls with auto-retry, at-least-once MQ consumers, cron with overlapping schedules, HTTP endpoints with client-retry, DB transactions with retry-on-serialisation-failure, deploy pipelines with rerun capability) MUST BE IDEMPOTENT: N executions produce same observable end state as one. Idempotency ENFORCED at LOWEST LAYER where "same end state" is durably provable — typically DATABASE UNIQUENESS CONSTRAINT on caller-supplied idempotency key, NEVER only application-layer check-then-insert (races). Prevents DOUBLE-CHARGE / DOUBLE-EMAIL / DOUBLE-DELETE / DOUBLE-EFFECT bugs. IDEMPOTENCY-KEY DISCIPLINE: every retryable op accepts (or generates + passes forward) unique identifier naming THIS logical op; persistence layer has UNIQUE INDEX / CONSTRAINT on key column; second attempt REFUSED by DB at durable level not application logic reading-then-writing; refusal caught by caller as "duplicate — already succeeded" = SUCCESS. ANTI-PATTERNS: (i) check-then-insert without unique index races; (ii) app-level dedup table read without spanning-transaction; (iii) key scoped to app instance (in-memory not shared); (iv) effect persisted BEFORE key (crash between = double-effect on retry); (v) no key at all + "the effect is 'set X to V' so redoing is fine" (safe for pure sets, NOT for INSERTs / MQ emissions / external-system side effects); (vi) idempotency-key expires — converts to time-bounded-idempotent = §11.4.6 mis-labelling if caller expects unbounded. CHAOS VERIFICATION per §11.4.85: (1) SIMULTANEOUS RETRIES (same key from 2 concurrent callers), (2) MID-OPERATION CRASHES (kill receiver between "check exists" and "insert effect"), (3) RETRY AFTER APPARENT SUCCESS (caller believes fail, receiver persisted, retry MUST recognise duplicate). External-system side effects (Stripe/PayPal charging card + local DB write): idempotency key MUST pass through to external; if external does not support, op is not fully idempotent — label honestly per §11.4.6. Composes §11.4.5 / §11.4.6 / §11.4.85 / §11.4.201 / §11.4.252 / §1.1. Classification: universal (§11.4.17). Propagation gate `CM-COVENANT-114-253-PROPAGATION` (literal `11.4.253`) + recommended gates `CM-IDEMPOTENCY-DB-LEVEL-UNIQUE-GUARD` + `CM-IDEMPOTENCY-CHAOS-VERIFIED` + paired §1.1 mutation.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.253. Non-compliance is a release blocker. No escape hatch — no `--check-then-insert-OK`, `--application-dedup-suffices`, `--skip-idempotency-chaos-test`, `--claim-idempotent-without-key`, `--expire-idempotency-marker-silently` flag.

---

### §11.4.288 — All work on `main`, recursively: every current and future change in the project root and in every own-org submodule and constitution hub engine it uses is made on `main` and lands on `main` as soon as it holds its source-correctness GO (fetch, merge onto the latest `main`, fast-forward push to every upstream, never force); manual QA tests builds cut from `main` and gates the release tag, not the landing; product and flavor variants live on `main` as data packs; a branch, worktree or clone is a vehicle used only when strictly necessary, fast-forwarded into `main` and retired before the work is reported done; a submodule commit is followed in the same wave by the parent pointer bump on `main` (User mandate, 2026-10-26)

**Forensic anchor (operator mandate, 2026-10-26, `CRITICAL`), verbatim as typed:** "All work MUST BE merged into main and all change we do and will be doing also all done on main for main repo and all submodules we use fully recursively!" and "Make sure this our mandatory constraint and the part of our constitution Submodule and always followed and respected!"

**Operator decisions (2026-10-26, relayed by the conductor, not verbatim; they resolve the five questions D-1 to D-5 the first draft of this anchor left open).** (1) Work lands on `main` as soon as it holds its source-correctness GO; §11.4.185 manual QA tests builds cut from `main` and is a confirmation gate on releases and tags; this AMENDS §11.4.195(B) and §11.4.167(C). (2) `product/` and `flavor/` branches merge to `main`; variants become data packs on `main` (§11.4.251 role-as-data-pack); this AMENDS §11.4.195(C). (3) Temporary vehicles (branches, worktrees) are allowed ONLY when strictly necessary, are merged fast-forward-only into `main` and are retired after the merge is confirmed on every upstream, before the item counts done; direct work on `main` is the default. (4) Existing off-`main` branches are merged to `main` now and retired (UNCONFIRMED as a separately stated operator decision: it was not in the decision list the independent reviewer received; it follows from the verbatim mandate that all work is on `main` and from the project memory note of 2026-10-26). Mapping to the questions: decision (1) resolves D-1 and D-2, (2) resolves D-3, (3) resolves D-4, (4) resolves D-5.

**Measured state when this anchor was drafted (2026-10-26, read-only).** The constitution clone the draft was written against had its working tree on `feat/destructive-path-safeguard`, 3 commits ahead of `origin/main`, with 44 further files modified and uncommitted; a second local branch `fix/jev-mcp-template` held 1 commit not on `origin/main`; `origin/feat/jev-decision-layer` held 0 commits not on `origin/main` (already merged, not retired). In the consuming project at the same moment, the root was on `main` and all 31 checked-out submodules were on a detached HEAD (the normal state of a submodule checkout, which this anchor does not forbid; see clause (D)). Work that lives only on a side branch is invisible to every clone of `main`, to every build cut from `main`, and to every agent that starts from `main`; it is the shape this anchor removes. Under decision (4) those refs are merged onto `main` and retired as a separate integration step; this anchor text does not perform or claim that merge.

**Terms (named once).** `main` is the canonical trunk of a repository (`main`, or `master` where that is the declared trunk; §11.4.113). An OWN REPOSITORY is the project root, every own-org submodule (organisation in the consumer's own-org list, §11.4.31 / §11.4.79(6)) at any depth, and every constitution hub engine (§11.4.28(C)). A THIRD-PARTY SUBMODULE is any submodule that is not an own repository (`third_party: true` in `helix-deps.yaml`). A VEHICLE is any branch, `git worktree`, scratch clone or copy-on-write project copy created to isolate a piece of work (subagent scratch clones, `isolation: "worktree"` agent runs, review sandboxes and §11.4.167(A) sibling copies included). INTERPRETATION (the author's reading, not an operator decision, UNCONFIRMED by the operator): the operator decisions name branches and worktrees; including scratch clones and copy-on-write copies is the author's extension, because such a copy holding a commit that is not on `main` is the same loss hazard; a scratch clone or copy that never holds a commit that is not on `main` (a read-only review sandbox, for example) is not a vehicle for the necessity and retirement duties of clause (B)(2) to (4). UNIQUE COMMITS of a ref are the commits reachable from it and not from the upstream `main` tip (`git rev-list --count origin/main..<ref>` greater than 0). SOURCE-CORRECTNESS GO is the independent review verdict of §11.4.235(A) / (D) on the §11.4.209 substrate, iterated to GO under §11.4.134 and bounded by §11.4.276. *Amended 2026-10-30 by §11.4.276(G) (operator mandate, `CRITICAL`, verbatim: "Make sure we do not have more than 5 rounds unless absolutely needed! Minor issues can stay but to be tackled in next iterations."): a `GO-with-follow-ups` verdict under §11.4.276(G.2), where every open finding is minor-class and is a tracked follow-up item, counts as a source-correctness GO for landing on `main`; it is never reported as a zero-finding GO.*

**(A) Scope: all work, current and future, in every own repository, recursively.** Every change to an own repository (code, tests, gates, documents, configuration, governance text, generated artefacts that are tracked) is made on `main` and lands on `main`. This applies to the project root and to every own repository at every depth of the submodule tree. INTERPRETATION (UNCONFIRMED): the relayed mandate says "all submodules we use"; excluding third-party submodules from the commit-on-`main` duty is the author's reading, since we cannot land commits in a repository we do not own. A THIRD-PARTY SUBMODULE is consumed at a pinned ref and is never committed to by us (a needed change goes upstream to its owner or into a fork that becomes an own repository by recorded operator decision, §11.4.66); bumping its pin is a commit on the PARENT'S `main`. "Future" is literal: the rule binds every change made after this anchor lands, by any agent, subagent, track, script or human operating under this constitution.

**(B) Integration procedure and vehicles.** (1) DIRECT WORK ON `main` IS THE DEFAULT. A change lands on `main` the moment it holds its source-correctness GO; nothing else (no manual-QA wait, no approval wait, no open hardening item) holds a GO'd change off `main`, except the named quiescence waits of §11.4.84 (working-tree quiescence for commits) and §11.4.121 (no commit while a build writes tracked artifacts), which delay the landing only until their condition clears. Landing is the §11.4.113 procedure, unchanged: fetch every remote (§11.4.37 / §11.4.71), take the latest `main` tip across all upstreams as the base, integrate onto it with no `-s ours`, no rebase or reset that drops a commit, zero conflict markers and zero dropped files (§11.4.41 step 3), and push to EVERY upstream as a fast-forward (§2.1). Force-push of any kind stays forbidden (§11.4.113); no commit is lost (§9.2). (2) A VEHICLE IS PERMITTED ONLY WHEN STRICTLY NECESSARY: parallel agents that would otherwise write the same working tree (§11.4.20 / §11.4.70 / §11.4.84), a review or test sandbox that must not touch the live tree, or a destructive experiment kept away from `main`. Convenience, habit, or waiting for a later gate are not necessity. The vehicle's creator records which necessity applies. (3) A VEHICLE LANDS FAST-FORWARD-ONLY. The vehicle first merges the latest `main` into itself (merge, never rebase, the §11.4.188 mechanics), passes its source-correctness GO, and then `main` is advanced to it with `git merge --ff-only` and pushed fast-forward to every upstream. A vehicle whose landing would need a non-fast-forward step on `main` merges `main` into itself again first; `main` is never rewritten to make it fit. (4) RETIREMENT BEFORE DONE. Before the work item a vehicle carries is reported done (§11.4.15 / §11.4.33 closure, a §11.4.197 completion claim, a subagent hand-back, or a release), the vehicle's unique commits MUST be on `main` on every upstream (`git rev-list --count <upstream>/main..<ref>` equals 0 for every upstream), and only then is the vehicle retired: the branch deleted locally and on every upstream, the worktree removed, the scratch clone deleted (with `safe_rm_rf` or a `${VAR:?}`-guarded path, §11.4.287). Deleting a vehicle that still holds unique commits is forbidden (§9.2, §11.4.122). (5) There is no long-lived feature, release, product or flavor branch in an own repository; clause (C) states how the existing branch anchors read under this rule. (6) A subagent that works in a vehicle reports in its hand-back the vehicle, the necessity that justified it, its unique-commit count and whether it was landed and retired; a hand-back that leaves a vehicle with unique commits is a crash-class incomplete result under §11.4.147, never a completion. This hand-back duty is the author's mechanism for enforcing (B)(4) on subagents, not an operator decision.

**(C) Reconciliation with the existing branch rules (operator decisions of 2026-10-26).** Read against the current text of each anchor; what §11.4.288 supersedes and what stays. Where an older anchor and this one conflict, this anchor governs.

(C.1) §11.4.113 (no force-push, merge onto latest `main`): STAYS in full. §11.4.288 makes `main` the only integration target and adds no new path.

(C.2) §11.4.188 (regular `main` into feature branch merge cadence): STAYS for any vehicle that lives long enough to need it. Its mechanics (merge never rebase, fetch first, post-merge smoke, marker scan) are the mechanics clause (B)(3) uses before a vehicle is fast-forwarded into `main`.

(C.3) §11.4.181 (one canonical branch name per feature or group across root and submodules): STAYS for vehicles. A vehicle that spans several repositories still uses one canonical name, so its landing and retirement in clause (B) is one auditable unit. Its premise of a live feature branch per group is SUPERSEDED as a standing state.

(C.4) §11.4.167 (big-work-item feature work-streams), AMENDED by operator decisions (1) and (3). Clauses (A) and (B) (sibling copy-on-write project copies) are vehicles: permitted only when strictly necessary, landed and retired under clause (B). Clause (D) (trunk merged into every stream) STAYS as §11.4.188. Clause (E) (feature branch and tag cascade to every touched submodule) STAYS only for the life of the vehicle. Clause (C) ("The feature branch is NEVER merged to the trunk until the operator manually approves after testing") is AMENDED: the work lands on `main` at its source-correctness GO; the operator approval, the §11.4.40 full-suite retest and the §11.4.185 live manual QA become preconditions of a RELEASE TAG cut from `main`, and unfinished work is kept latent on `main` (§11.4.230(D.2): complete slices, latent paths, tracked release toggles). The recommended gate `CM-FEATURE-WORKSTREAM-NO-MERGE-UNTIL-APPROVED` keeps its name and now reads "no release tag without the approval marker and §11.4.40 GREEN". Citation correction: several anchors cite "§11.4.167(I)" for the no-merge-until-approved rule; §11.4.167 has clauses (A) to (H) only and that rule is clause (C); the citations are corrected to (C). A recommended gate `CM-PHANTOM-CLAUSE-CITATION-RESOLVES` (registered as deferral `OWED-GATE-155`, NOT claimed implemented) would catch this class: every `§11.4.N(X)` clause-letter citation must resolve to a clause the cited anchor defines.

(C.5) §11.4.195 (branch taxonomy, merge after live QA, product and flavor lines), AMENDED by operator decisions (1) and (2). Clause (A)'s naming STAYS for vehicles. Clause (D) (push discipline) STAYS. Clause (B) is AMENDED: a `feat/*` vehicle lands on `main` at its source-correctness GO, and §11.4.185 live manual QA tests builds cut from `main` and confirms the release or tag, not the landing. Clause (C) is AMENDED: `product/*` and `flavor/*` lines merge to `main`; what made them distinct becomes a data pack on `main` (§11.4.251 role-as-data-pack: one code copy, per-variant configuration, assets and capability descriptors as data), and a variant build is cut from `main` with its data pack selected. The recommended gate `CM-BRANCH-TAXONOMY-CLASS` keeps its name and now reads "a release tag on `main` cites a §11.4.185 confirmation; no own repository holds a long-lived `feat/`, `product/` or `flavor/` branch with unique commits".

(C.6) Other anchors that assume a non-`main` branch, read under clause (B) (§11.4.191 and §11.4.230(D.1) are amended in place on 2026-10-26; §11.4.176 / §11.4.178 / §11.4.179 / §11.4.182 / §11.4.187 / §11.4.192 carry a precedence note): §11.4.191 (a logic group bound to a canonical `(track, branch)`): the canonical branch is `main`, or a vehicle while it lives; §11.4.230(D.1) (a QA build MAY be cut from a `feat/`, `product/` or `flavor/` branch): under operator decision (1) QA builds are cut from `main`, and a product or flavor QA build is cut from `main` with its data pack; the §11.4.176 / §11.4.178 / §11.4.179 / §11.4.187 multi-track model: a track works on `main` directly, or in a vehicle that is strictly necessary for parallel isolation and is landed and retired under clause (B).

(C.7) Decisions recorded (§11.4.66, operator decision 2026-10-26). D-1, resolved by decision (1): landing on `main` needs the source-correctness GO only; the §11.4.167(C) approval and §11.4.185 live manual QA are preconditions of a release tag cut from `main`. D-2, resolved as moot by decision (1): manual QA tests builds cut from `main`, so no vehicle waits for QA. D-3, resolved by decision (2): product and flavor lines merge to `main` and become §11.4.251 data packs. D-4, resolved by decision (3): transient vehicles stay permitted, ONLY when strictly necessary, landed fast-forward-only and retired after confirmation on every upstream before the item counts done; direct work on `main` is the default. D-5, resolved by decision (4): every existing non-`main` ref with unique commits is merged onto `main` now and then retired (after the merge is confirmed on every upstream, so no commit is lost, §9.2 / §11.4.122).

**(D) Submodule commit, then parent pointer bump, in the same wave.** A commit made in an own submodule is pushed to every upstream of that submodule FIRST (fast-forward, on its `main`), and in the SAME wave the parent repository records the new gitlink in a commit on the parent's `main` and pushes it, recursively up to the project root. The parent push happens only after every upstream of the submodule reports the new commit (otherwise a fresh clone of the parent hits `not our ref`, the UNFETCHABLE class of §11.4.233(G)). A recorded own-org gitlink MUST be a commit reachable from that submodule's upstream `main` (equal to it or an ancestor of it); a gitlink to a commit that exists only on a vehicle is forbidden. A submodule checked out at a detached HEAD equal to such a commit is compliant: "on `main`" is a property of the recorded commit, not of the checkout's symbolic ref. Pointer drift, absence and unfetchability stay governed by §11.4.233(G); this clause adds that the recorded commit is on `main`. INTERPRETATION (the author's reading, not an operator decision, UNCONFIRMED): the same-wave parent pointer bump and the submodule-first push order implement the relayed requirement that each submodule's work be on `main` and recorded by its parent; the operator did not state the order, which follows from the unfetchable-pointer hazard described above.

**(E) Review and QA gates still apply and never keep work off `main`.** Every change still passes the independent review of §11.4.125 / §11.4.142 / §11.4.194 on the §11.4.209 substrate, iterated to GO (§11.4.134, bounded by §11.4.276), and the test and evidence rules of §11.4.4(b), §11.4.108 and §11.4.262. That review GO is the source-correctness GO a change needs before it lands on `main` (the reading of §11.4.142, "before acceptance/commit/build", is unchanged). Findings raised after landing land as FOLLOW-UP COMMITS ON `main`; they are never a reason to park a change on a side branch. §11.4.185 live manual QA tests builds cut from `main` and is the confirmation gate on releases and tags (operator decision (1)); it is never a reason to keep work off `main`. Background hardening of a landed change follows §11.4.230(D.4) / (E) and §11.4.235(A).

**(F) Honest boundary (§11.4.6).** §11.4.288 governs WHERE work lives and HOW it is integrated. It does not prove any change correct (§11.4.108, §11.4.40, §11.4.185 still apply); it does not make a merge conflict-free (§11.4.41 step 3 and §11.4.211 still apply); it does not authorise committing to a third-party repository; it does not authorise deleting any ref that still holds unique commits; and it does not migrate an existing product or flavor line into a data pack by itself (that migration is tracked work under §11.4.197). The rule is stated for git repositories; a consumer using another version-control system maps "`main`" to its declared trunk as DATA (§11.4.35). Provenance: the first draft was written by a subagent on Opus with open decisions D-1 to D-5; a second subagent on Opus applied it with those decisions resolved from the operator decisions of 2026-10-26 relayed by the conductor; reasoning effort could not be set or read through the Agent-tool dispatch path in either case (§11.4.231(F.2)), so no effort is claimed. The text needs its §11.4.209 independent review before it is committed.

Classification: universal (§11.4.17) — the consumer supplies its trunk name, own-org list, upstream set and vehicle locations as DATA per §11.4.35. Composes §2.1 / §9.2 / §11.4.6 / §11.4.15 / §11.4.20 / §11.4.28(C) / §11.4.31 / §11.4.37 / §11.4.40 / §11.4.41 / §11.4.66 / §11.4.70 / §11.4.71 / §11.4.84 / §11.4.113 / §11.4.122 / §11.4.134 / §11.4.142 / §11.4.147 / §11.4.167 / §11.4.181 / §11.4.185 / §11.4.188 / §11.4.191 / §11.4.195 / §11.4.197 / §11.4.209 / §11.4.227 / §11.4.230(D) / §11.4.233(G) / §11.4.235 / §11.4.251 / §11.4.276 / §11.4.287 / §1.1. Propagation gate `CM-COVENANT-114-288-PROPAGATION` (literal `11.4.288`; generated wrapper plus paired mutation test, the same engine as every other covenant propagation gate). Recommended gates, registered as deferrals `OWED-GATE-150` to `OWED-GATE-152` in `scripts/gates/gate_ledger_deferrals.tsv` and NOT claimed implemented (§11.4.6 / §11.4.227(A)): `CM-ALL-WORK-ON-MAIN` (at release time, no ref other than `main` in the project root or in any own repository holds unique commits, except a live vehicle that records its necessity under clause (B)(2); FAIL lists each ref and its count; golden-FALSE: a third-party submodule's own branches and a fully merged, not yet deleted ref do not fire), `CM-SUBMODULE-POINTER-ON-MAIN` (every recorded own-org gitlink is reachable from that submodule's upstream `main` on every upstream; FAIL names the path, the gitlink and the upstream; golden-FALSE: a detached checkout at a commit on `main`, and a third-party pin, do not fire), `CM-VEHICLE-MERGED-AND-RETIRED` (a work item reported done whose recorded vehicle still exists or still holds unique commits FAILs; golden-FALSE: a vehicle landed, confirmed on every upstream and removed). Paired §1.1 mutations for each: leave one unique commit on a side branch, point a gitlink at a vehicle-only commit, report done with the vehicle still present, each MUST make its gate FAIL.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.288. Non-compliance is a release blocker. No escape hatch — no `--work-off-main-OK`, `--long-lived-branch-OK`, `--vehicle-without-necessity`, `--hold-GO-work-off-main`, `--qa-before-landing`, `--product-line-off-main`, `--skip-submodule-pointer-bump`, `--pointer-to-unmerged-commit`, `--bump-parent-before-submodule-push`, `--force-push-to-main`, `--delete-unmerged-vehicle`, `--keep-vehicle-after-done`, `--review-parks-work-off-main`, `--commit-to-third-party-submodule` flag exists.

**Refinement note (2026-11-07).** §11.4.297 lets a consuming project choose pull-request delivery by a recorded operator decision held as DATA. For such a project only, it amends this anchor at exactly three points, stated in §11.4.297(A): the decision is the recorded necessity of (B)(2) for the task branches its delivery tooling creates; the merge of a pull request that holds its source-correctness GO, by its author agent after a read-back self-review or, where the project configures a human merge gate, by the human merger, is the landing step of (B)(1), and that step admits exactly two waits that the "no approval wait" of (B)(1) otherwise forbids: an approval the project configures as required (merge condition (f) of §11.4.297(C)(2)) and, under a human merge gate, the human merger's merge; a pull request still open after the declared merge window is reported as stale, never parked silently; the landing of (B)(3) is a fast-forward or a merge commit whose second parent is the reviewed head, never a squash or rebase merge, and the reviewed head contains the base tip as (B)(3) requires. Every other sentence of this anchor, the retirement of (B)(4) and the submodule-first order of (D) included, binds such a project unchanged; a project without the declaration keeps this anchor as written.

**Amendment note (2026-11-24, landing is complete only at parity on every upstream).** Operator directive (REMINDER, IMPORTANT), relayed by the conductor of a consuming project in the operator's words of intent (identifier UNCONFIRMED): after pull requests are merged and the main repositories updated, every change brought into `main` MUST be fully pushed to ALL upstreams. After every merge to `main` (a direct landing, a vehicle's fast-forward under (B)(3), and the merge of a pull request under §11.4.297(A.2) and (C)) the landed tip MUST be on EVERY upstream and mirror in the project's declared upstream set (DATA, §11.4.35; §11.4.36; the §11.4.297 term) of EVERY own repository the change touched (the project root, each own submodule, and each parent pointer-bump commit). Parity means that the upstream's `main` EQUALS the landed tip or CONTAINS it: after `git fetch` of that upstream, the tip is an ancestor of (or equal to) its `main` (`git merge-base --is-ancestor <tip> <upstream>/main`; `git ls-remote` alone returns only a SHA and shows equality only), the same containment test as §11.4.297(F)(4) and §11.4.288(B)(4), so a later landing by another track never makes an earlier one incomplete. Pushes are fast-forward only through the sanctioned push path (§2.1, §11.4.113, never force). Until every upstream in the declared set passes that test the landing is NOT complete: an upstream whose `main` does not contain the tip is reported as `landed, MIRROR-LAG <tip>` and one that cannot be read as `landed, UNREACHABLE <tip>`, each with the exact error text (a cause such as network, authentication or rate limit is named only as that text shows it, never guessed, §11.4.6), recorded as a tracked item (§11.4.197) and retried within a declared bound; when the bound is exhausted the stall is escalated (§11.4.267(D), §11.4.101) and the only exit other than success is the removal of that upstream from the declared set by a recorded operator decision (§11.4.66); it is never skipped silently, and neither the landing, the work item nor any 'pushed to all upstreams' claim is reported complete while any upstream in the declared set fails the test. The §11.4.297(F)(4) parity table is this rule for submodule pin bumps; the same words bind the project root. Honest boundary (§11.4.6): the test proves containment at that moment, nothing more; the item-level seam is deferral OWED-GATE-186 (`CM-LANDING-ALL-UPSTREAMS-READBACK`), NOT claimed implemented (§11.4.227(A)). No text of §11.4.288 or §11.4.297 outside this note is changed.

**Amendment note (2026-12-07, §11.4.305 forks and upstream contribution branches).** Operator mandate of 2026-12-07, quoted verbatim in §11.4.305: a defect in a third-party component is fixed in a fork the project controls and contributed back through the upstream's official contribution channel. This note amends §11.4.288 at three points and nowhere else. (1) Clause (A): its sentence that a third-party submodule "is never committed to by us" does not reach a fork created under §11.4.305; §11.4.305 is the recorded standing decision (§11.4.66) that clause (A) asks for, bounded by §11.4.305(H), which names the only rules that bind the fork. The upstream repository itself is still never committed to (§11.4.305(C)). (2) Clause (B)(2): "upstream contribution head" is a recorded vehicle necessity, because the upstream's channel needs a branch (or a review ref or a patch series) that carries only the fix commits and cannot be the fork's `main`. (3) Clause (B)(4): for a contribution branch the retirement test "`git rev-list --count <upstream>/main..<ref>` equals 0" is replaced, because an upstream may squash or rebase our commits into new commits that none of our repositories holds. The contribution branch retires when both (a) and (b) hold. (a) Nothing of ours is lost (§9.2): `git cherry <fork>/main <contribution-branch> <base>`, where `<base>` is the branch's contribution base recomputed at retirement after a fetch (`git merge-base <contribution-branch> <upstream>/main`; the value recorded when the branch was cut stays on the register row for audit; when no fetch of the upstream succeeds at retirement, the last fetched `<upstream>/main` tracking ref is used, and when none exists, the recorded cut base, since a base that is too old only widens the range by upstream commits: those the fork's `main` already holds are not listed, those patch-equivalent to a commit there are marked `-`, and the rest are marked `+`, which enlarges the bundle and never loses a commit), marks every commit `-`; the `<base>` limit keeps the upstream commits between the fork's base and the newer upstream base out of the list, which without it shows them as `+`. A commit marked `+` (a fix adapted to the newer upstream base, or work that exists nowhere else; `git cherry` cannot tell the two apart) is first preserved in a `git bundle` of the contribution branch, checked with `git bundle verify` and recorded on the item with its sha256. (b) The contribution has an end the project read back or recorded: read back from the platform or the list archive as `merged`; recorded `superseded` once the linked new contribution or patch set that replaces it (§11.4.305(C)(6)) is itself read back; read back as `closed-unmerged` (closed, abandoned or withdrawn by either side) with a GREEN §11.4.305(D)(3) re-run or a §11.4.305(E) decision recorded; as `stale` with a §11.4.305(E) decision recorded; recorded `abandoned-unreadable` by a §11.4.305(E) decision, for a contribution read back `unreadable` for the declared unreadable window or whose upstream was read back as gone; or never opened (lifecycle state `upstream-pr-prepared` or `blocked-cla`) with a GREEN §11.4.305(D)(3) re-run or a §11.4.305(E) decision recorded. A contribution still open at the return is withdrawn first (§11.4.305(D)(5)); one left open by a §11.4.305(E) decision, or read back `unreadable` at the return, keeps its branch under the tracked item that owns it until it reaches one of these ends. An `unreadable` state retires nothing. Whether the upstream really contains the fix is decided by the §11.4.305(D) re-run of the original reproduction, never by this retirement test. Nothing else in §11.4.288 changes; force-push stays forbidden (§11.4.113).

### §11.4.297 — Pull-request delivery: a project that declares it by a recorded operator decision delivers each task on one task branch with one pull request per task id at a time; the pull request is assigned to the project's configured reviewers (requested and read back from the hosting platform; no account is named in this constitution), self-reviewed on the platform by its author agent and merged by that agent (or, where the project configures a human merge gate, by the human merger) only after its source-correctness GO and only in a form that keeps every reviewed commit on `main`, read back and then retired; evidence it cites resolves from its head tree; a submodule change lands as its own pull request before the parent pin bump, with mirror parity read back; every enforcement claim carries ENFORCED, PROVISIONAL or UNCONFIRMED (User mandate, 2026-11-07)

**Forensic anchor — operator order (2026-11-07), as relayed by the conductor of a consuming project in the operator's words of intent (the operator's own message is not quoted here, and the identifier of the order is UNCONFIRMED):** all rules and mandatory constraints about pull requests that the consuming project had adopted at project level are carried into this constitution, except the project-specific parts (the account names of assignees and reviewers); the result is fully decoupled, universal and reusable by every project that uses this constitution. An earlier order of the same operator (2026-11-06) kept the reviewer assignment at project level only; it stands for the NAMES: no account name enters this constitution, while the rule that a project configures its required reviewers and that every pull request is assigned and read back is carried here. A second operator rule of the same day (2026-11-07, relayed the same way, identifier UNCONFIRMED), in the relayed words: the agent that creates a pull request self-reviews it (real review comments in the pull request) and then merges it (the merge process is owned by the agent); the reviewer account names stay project-level configuration. Its universal form here: the author agent of a pull request reviews and merges it, unless the project configures a human merge gate.

**The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227).** §11.4.288 makes direct work on `main` the default, allows a vehicle only when strictly necessary and lands it with `git merge --ff-only`; §11.4.113 forbids force; §11.4.181 names branches; §11.4.142 requires review; §11.4.293(A) binds every commit to a Roadmap item and every out-of-scope path to a closed reason; §11.4.292 defines the reproduction record. None of them describes delivery by pull request: when a project may choose it, how a task maps to a branch and a pull request, who reviews and merges it and in which form, how reviewers are assigned and proven, what evidence a reviewer must be able to resolve, how a submodule change travels through pull requests, how mirrors are reported and how enforcement is worded. A consuming project that adopts pull-request delivery by an operator decision therefore stands in a recorded conflict with §11.4.288: a merge on the hosting platform is not a fast-forward and the merge itself is an approval wait. This anchor resolves that conflict explicitly in clause (A), adds exactly the rest, and restates no other anchor.

**(A) DECLARATION, AND THE RECONCILIATION WITH §11.4.288.** Pull-request delivery is a delivery mode a consuming project selects only by a recorded operator decision (§11.4.66), declared as DATA (§11.4.35) in ONE tracked configuration file that names: the decision's identifier, the mode (`direct`, the default, or `pr`), the base branch, the pull-request remote, the task-branch prefix, the reviewer list of each repository it delivers to (clause (D)), the landing form (`ff-only` or `merge-commit`), the merger (`author-agent` by default, or `human`, a human merge gate, clause (C)(2)), the protected branches, the state of the direct-push guard (`off`, `expected` = warn and write an audit line, `enforced` = refuse), the shared single files (clause (B)(5)), the tool-written paths (clause (E)(3)), the evidence directory (clause (E)(2)) and the merge window (point (A.2) below). An unknown key or a value outside its closed set makes the delivery refuse before anything is committed; it is never ignored. Without the declaration, §11.4.288 applies as written and this anchor has no effect except clause (G). With the declaration, for that project only, this anchor AMENDS §11.4.288 at exactly three points, recorded in the refinement note of §11.4.288; every other sentence of §11.4.288 binds such a project unchanged:

(A.1) NECESSITY. The declared decision is the recorded necessity of §11.4.288(B)(2) for every task branch the delivery tooling creates; its identifier in the configuration is the record. It legitimises no other vehicle.

(A.2) THE MERGE IS THE LANDING. The merge of a pull request that holds its source-correctness GO (§11.4.288 Terms), made under clause (C) by its author agent after the read-back self-review or, where the project configures a human merge gate, by the human merger, is the landing step of §11.4.288(B)(1). It adds no wait beyond the merge conditions of clause (C)(2): no manual QA, no open hardening item and no approval beyond what the project configures as required holds a GO'd pull request open. A pull request whose GO is older than the declared merge window is reported as stale in every report until it lands or is closed; it is never parked silently. Against §11.4.288(B)(1), which lets no approval wait hold a GO'd change off `main`, this point admits exactly two: an approval the project configures as required (condition (f) of clause (C)(2)) and, under a human merge gate, the merge by the human merger.

(A.3) THE LANDING FORM. The landing is a fast-forward of `main` to the reviewed head (the form of §11.4.288(B)(3)) or a merge commit on `main` whose first parent is the previous `main` tip and whose second parent is the reviewed head. Both keep every reviewed commit on `main` under its own id, and `main` is still pushed fast-forward to every upstream (§11.4.288(B)(1)). In both forms the reviewed head already contains the remote base tip (merge condition (g) of clause (C)(2)), so the content that lands is the content that was reviewed and tested, as §11.4.288(B)(3) requires; a merge commit made on a stale base is not this form. A squash merge and a rebase merge are FORBIDDEN: they put rewritten copies on `main` and leave the reviewed commits off it, so the §11.4.288(B)(4) count of unique commits never reaches zero and a parent gitlink that records the reviewed commit of a submodule is not on that submodule's `main` (§11.4.288(D)). The project declares the form and, where the hosting platform allows it, configures the platform to offer only that form; that setting is worded under clause (G).

**(B) ONE TASK, ONE BRANCH, ONE PULL REQUEST.** (1) PLAIN TRAILER. Every commit delivered by pull request carries the §11.4.293(A)(3) `Roadmap-Item:` trailer with a plain value: one or more item ids in the project's id syntax (DATA), separated by commas or blanks, and nothing else on that line. An annotation inside the value (a parenthesised note, an UNCONFIRMED marker) makes the value unparseable, and the delivery refuses before anything is staged. (2) ONE BRANCH AND ONE PULL REQUEST PER TASK ID. A task id gives one task branch named `<prefix>/<id>-<slug>` (§11.4.181: one canonical name across every repository the task touches) and one open pull request against the base at a time: after that pull request has landed and its branch is retired and pruned (clause (C)(4)), a later commit of the same task id opens a new task branch and a new pull request. A commit that names two different ids is refused unless it records its reason in a `Multi-Task-Reason:` trailer (the project may rename the field as DATA); the branch then takes the first id. An existing branch of the task, local or on the remote, is reused for every later commit of that task whatever its subject; two such branches are a refusal. (3) NO FOREIGN COMMIT. A new task branch starts at the remote-tracking tip of the base. When `HEAD` holds commits that the remote base lacks and `HEAD` is not the task's own branch, the delivery refuses and lists those commits: they would ride into another task's pull request. A detached `HEAD` is refused. No ref is moved by force. (4) PUBLICATION IS READ BACK. The task branch is pushed fast-forward only (no force, no delete, no tag push), and the remote tip is read with `git ls-remote` and compared with the local tip before any pull request is opened; a push tool's exit status is not evidence (§11.4.6). Opening is idempotent: the open pull request for the head is looked up first, then created or updated. (5) SERIAL LANDING. Task pull requests of one repository that change a shared single file the project declares (for example a continuation document, a state ledger, a tracker database or an audit log) land one at a time in a recorded order. Before a task branch is created, and after each merge, the local base is fast-forwarded to the remote base. When the base moves under an open pull request, the base is merged into the task branch (§11.4.188: merge, never rebase, never force). (6) THE MERGE IS ONE DELIBERATE STEP. The commit and publish steps of the delivery tooling never merge, close, force-push or delete, and in this mode never push the base branch. The merge is a separate step owned by the merger of clause (C), taken only after the conditions of clause (C)(2) are read back; under a human merge gate no agent and no tool takes it.

**(C) SELF-REVIEW AND MERGE BY THE AUTHOR AGENT, UNLESS A HUMAN MERGE GATE IS CONFIGURED; READ BACK, THEN RETIRED.** (1) SELF-REVIEW. The agent that opens a pull request (its author agent) reviews it on the hosting platform before any merge: it reads the whole diff of the head it will merge and posts a review on that pull request whose body names the head commit id it reviewed, what it checked (every changed file, the evidence cited under clause (E) resolved, the gates and tests run with their results) and the source-correctness GO the merge relies on (its record path or link); every finding is a review comment anchored to the diff line it concerns, and every finding is answered by a follow-up commit (whose delta is reviewed again) or by a written reply that states why no change is needed. A review with no reading record (an approval alone, a bare "looks good" or an empty body) is not a self-review. A platform that refuses an approval by the author records the self-review as a comment review; it is never posted through another account to obtain an approval. The self-review is read back from the platform (the review entry, the head commit id it names and its comments) before the merge. It is the author's own multi-pass check (§11.4.92) made visible in the pull request: it is never the source-correctness GO, which stays the independent review of §11.4.142 / §11.4.209 / §11.4.235 (§11.4.240: the producer never gates its own change), and it never replaces the configured reviewers of clause (D). (2) THE MERGER AND THE MERGE CONDITIONS. By default the merger is the author agent, which owns the merge process. It merges only when all of these are read back: (a) the source-correctness GO is recorded, as a record the merger reads, for exactly the head being merged (a GO for an earlier head, a GO that cannot be read, or no GO refuses the merge); (b) its self-review of that head is on the platform with every finding answered; (c) the reviewer requests of clause (D) are shown by the platform, or a refused reviewer is reported under clause (D)(4), or, for an author-only reviewer list declared under clause (D)(6), the report that point requires is read back; (d) the head on the platform equals the reviewed head (a head that moved after the self-review or the GO is reviewed again first, and the merge call pins the reviewed head where the platform offers it); (e) the serial order of clause (B)(5) admits it; (f) every approval the project configures as required is present; (g) the remote base tip, fetched right before the merge, is an ancestor of the reviewed head (when the base has moved, it is merged into the task branch under clause (B)(5) and the new head is reviewed again first). It merges only in the declared form of point (A.3). A project configures a HUMAN MERGE GATE (merger `human`) by a recorded decision (§11.4.66); then no agent presses a merge button or calls a merge interface of the hosting platform: the author agent self-reviews, reports the pull request ready with (a) to (g) read back, and the human merger lands it. INTERPRETATION (the author's reading, UNCONFIRMED by the operator): the relayed rule makes the author agent the default merger and adds the self-review; it does not say that the self-review replaces the independent review, so the source-correctness GO of §11.4.288 stays merge condition (a). A reading in which the self-review is the GO would amend the §11.4.288 Terms and §11.4.142 and needs its own recorded operator decision. (3) READ-BACK. An agent reports a pull request as landed only after reading it from the hosting platform's interface: the state merged, the merge commit id and the form check. For a merge commit, its second parent equals the reviewed head; for a fast-forward, the base tip equals the reviewed head; in both cases `git merge-base --is-ancestor <reviewed head> <remote>/<base>` holds after a fetch. A landing that fails the form check (a squash or a rebase) is a §11.4.288 violation: it is recorded, an item is filed (§11.4.202), and the task branch is KEPT, because it holds the only copy of the reviewed commits (§9.2). (4) RETIREMENT. After the read-back the local base is fast-forwarded and the remote-tracking refs are pruned (`git fetch --prune`); the task branch is deleted locally and on every upstream that holds it only when its head is an ancestor of `main` on every declared upstream (the §11.4.288(B)(4) count is zero). A platform option that deletes the branch at merge time is used only when the platform is the only declared upstream; otherwise the branch is deleted after the parity read-back of clause (F)(4), never at merge time. A task id whose merged branch still exists on a remote is not given new work until that branch is pruned, because clause (B)(2) would reuse it. For a submodule pull request clause (F)(2) keeps the task branch until the parent pull request that records it has landed, so a delete-at-merge option is never used there, even on a single declared upstream. (5) REPORT. The report of a delivered task names the pull request, its state as read back, the merger, the self-review as read back, the landing form, the reviewers as read back (clause (D)) and the retirement state. "Merged" or "landed" without the read-back is a bluff (§11.4.6).

**(D) REVIEWERS: A CONFIGURED LIST, REQUESTED AND READ BACK, NEVER NAMED HERE.** (1) CONFIGURATION. The project declares as DATA, in the configuration of clause (A), the required reviewer accounts of every pull request it opens: one list per repository where the repositories differ (the key name is the project's; `pr_reviewers` is the default). A list holds at least one account; an empty or malformed list is refused before anything is committed, and an absent key never means "no reviewers" (the project's declared default applies). Changing a list is a reviewed edit of that file; no environment variable or command-line switch replaces or empties it. This constitution names no account: account names, teams and repository addresses are project DATA (§11.4.17, §11.4.35), and gate `CM-PR-DELIVERY-ACCOUNT-NAME-FREE` proves that the accounts a consumer declares are absent from the rule corpus. (2) AUTHOR SKIP. The account that opens a pull request is its author, and the hosting platform refuses a review request from the author. That account is skipped with a printed note and every other listed account is requested; with a list of two accounts the rule reads "the reviewer is the other account". The author agent's self-review of clause (C)(1) is not a reviewer assignment and never counts as one. When the author is the only listed account no reviewer is possible: the delivery reports it and ends non-zero, never silently. (3) REQUESTED AND READ BACK. The accounts are requested when the pull request is created and again on every update for each listed account that is neither requested nor has already reviewed (a second request after a review re-requests it, so an account that has reviewed is not asked again). The pull request is then re-read from the platform (its requested reviewers and its latest reviews), and an assignment counts only when the platform shows it. The word "verified" is never printed for an assignment without that read-back. (4) A REQUIRED REVIEWER THE PLATFORM REFUSES. An account the platform refuses (not a collaborator, read-only access, suspended, or any other refusal) is reported with the platform's own text; the other accounts are still requested; the pull request stays open (the refusal never closes it, and once it is reported as this point requires, merge condition (c) of clause (C)(2) holds for that account); the delivery ends non-zero; and the pull request body or the agent's report states which required reviewer could not be requested and why. The refusal never removes the account from the list, never counts as an assignment and is never worked around by requesting another account. Reading the account's permission on the repository before the request is recommended, so the refusal is known in advance. (5) The same rule binds the pull requests a submodule cascade opens (clause (F)), with that repository's list. (6) AUTHOR-ONLY REVIEWER LIST (amendment of 2026-11-16). Operator mandate (2026-11-16), verbatim: "All PRs are ALWAYS created, reviewed and merged by YOU and assigned to main repo owner's account / nick !!!". A project whose recorded operator decision (§11.4.66) makes the account that opens its pull requests the only account on a reviewer list declares, in the configuration of clause (A), an author-only reviewer policy: `report-and-stop` (also the meaning of an absent declaration: point (2) as written, no merge) or `report-and-merge`. Under `report-and-merge` the author agent self-reviews on the platform under clause (C)(1) and merges after it has reported, in the pull request (a comment that quotes the platform's own text, read back from the platform) and in its delivery report, that no reviewer is possible and every refusal of its review request or approval the platform returned. This relaxes exactly one merge condition, (c) of clause (C)(2): for that list, (c) holds once the report is read back, instead of a reviewer request the platform shows; the reviewer step still ends non-zero and that result no longer blocks the merge. Nothing else is relaxed: merge condition (a) (the source-correctness GO of the independent review for exactly the merged head, never the self-review), (b) and (d) to (g), the landing form of point (A.3), the read-back and retirement of clause (C)(3) and (C)(4), point (1) (the list is never empty) and points (2) to (4) for any other listed account stay in force. Honest boundary (§11.4.6): under this policy no second account reviews the pull request on the platform; the independent review that produces the GO is the only check besides the author's own, so the producer and the verifier stay separate only through that GO (§11.4.240); assigning the pull request to an account is not a review, and an assignment counts only as an assignment read back from the platform.

**(E) EVIDENCE A REVIEWER CAN RESOLVE.** (1) Every evidence file a commit of a pull request cites as proof (the `red` and `green` paths of a §11.4.292 `Reproduction:` line, or an evidence trailer of the project) is cited by a repository-relative path, and the file at that path in the tree of the pull request's head commit has the cited sha256 (`git show <head>:<path> | sha256sum`). (2) The evidence file is committed in the same pull request or is already on the base, under the evidence directory the project declares. An absolute host path, a path under a scratch or evidence directory outside the repository, or a path absent from the head tree cannot be resolved by a reviewer: a line that cites only such a path is INCONCLUSIVE for that pull request, never PASS, and a reproduction state that rests only on it does not satisfy §11.4.292 for VERIFIED-DONE (§11.4.290). A host path may be added next to the repository path as a convenience; it never replaces it. (3) TOOL-WRITTEN LEDGER ROWS. A row that the project's own commit or delivery tooling writes into a tracked ledger as a side effect of a run (an audit log, a state ledger, a registry of agents or runs) enters a commit only when its path is on the project's standing list of tool-written paths and the commit lists that path in the §11.4.293(A)(4) trailer with the reason `generated-regeneration` and a justification that names the tool which wrote the row. Such a row is never written or edited by hand. A tool-written path that is not on the list is an unjustified out-of-scope path. No fifth reason is added to §11.4.293(A)(4). Filing such a row under `generated-regeneration` is an INTERPRETATION of §11.4.293(A)(4), stated here as one and not an amendment of it: that clause defines the reason as a generated file regenerated by its own generator (§11.4.77), and a ledger row appended by the project's own tooling is read as such an output because a tool, never a person, writes it and the justification names that tool. The reading covers only a row that tooling writes to a path on the standing list; a row written or edited by hand, and any other path, is never `generated-regeneration`.

**(F) SUBMODULE PULL REQUESTS, THE PIN BUMP AND MIRROR PARITY.** (1) Under pull-request delivery a change in an own submodule (the §11.4.288 term) is delivered as that submodule repository's own pull request against its base, on a task branch with the same name as the parent's (§11.4.181), under the reviewer rule of clause (D) with that repository's list. A third-party submodule is never committed to (§11.4.288(A)). (2) ORDER. The submodule pull request lands first, in a form of point (A.3), so that the commit the parent records stays on the submodule's `main`; the submodule task branch is kept until the parent pull request that records it has landed. (3) THE PIN BUMP. The parent's gitlink moves in a parent pull request (the task's own or a separate pin-bump pull request) only after the submodule pull request is read back as merged (state and merge commit id). The recorded gitlink is reachable from the submodule's `main` on the hosting platform (§11.4.288(D)), preferably the merge commit itself; the parent pull request body names the submodule pull request, its merge commit and the pinned commit. (4) MIRROR PARITY. A merge on the hosting platform moves `main` on that host only. Every other declared upstream of the submodule (each mirror) receives the merged `main` by a fast-forward push through the project's sanctioned push path (§2.1, never force). The pin-bump pull request body carries a parity table read with `git ls-remote` when the body is written: for each declared upstream its `main` tip and one of `PRESENT` (it contains the pinned commit), `MIRROR-LAG <tip>` (it does not) or `UNREACHABLE` (not read; the parity of that upstream is UNCONFIRMED). The pin bump is reported ready to land only when every declared upstream reads `PRESENT` (§11.4.288(D): a parent records a commit only after every upstream of the submodule holds it). A push tool's exit status is not parity, and "pushed to all upstreams" is never written without the per-upstream read-back (§11.4.6).

**(G) ENFORCEMENT WORDS.** Every statement of how a delivery or protection rule is enforced, in a document, a changelog, a pull-request body or an agent report, carries exactly one of three words: `ENFORCED` (the mechanism exists at the repository's `HEAD` and runs by default on the delivery path), `PROVISIONAL` (it exists only as a staged patch or a draft, or has run only against stubs, with host evidence; it is not applied or not wired) or `UNCONFIRMED` (it is implemented nowhere, or it depends on a human or external fact that has not been read back). These words are not item statuses and never replace the levels of §11.4.290. A claim never exceeds the weakest essential mechanism behind it. No text calls a branch protected on the hosting platform unless the platform's protection read-back records it at the time of writing; a local warn or refuse guard is a local mechanism and is worded as one; a platform setting that a person reports as made is `UNCONFIRMED` until it is read back.

**(H) GATES, TESTS AND PAIRED MUTATIONS.** (1) The consuming project's delivery tooling ships a hermetic test (throwaway repositories, a local bare remote, a stub of the hosting-platform client: a test double is legal here because the test proves the tooling's own logic, §11.4.289) that covers at least the trailer parse and its refusals, the branch name and its reuse, the foreign-commit refusal, the push read-back, the idempotent open or update, the author skip, a refused reviewer, an assignment the platform does not show, the closed value sets of the configuration, a scan proving that the commit and publish steps hold no merge, close, force-push or delete call, and the merge step's refusals (no recorded GO for the merged head, no self-review read back, an unanswered finding, a head that moved after the review, a base tip that is not an ancestor of the head, a squash or rebase form, and any merge call under a human merge gate); each case has a paired §1.1 mutant that the test must kill, and the test carries a control needle (§11.4.273). A stub run is `PROVISIONAL` evidence of the tooling and never evidence that a real pull request exists or was reviewed (§11.4.289). (2) This constitution ships gate `CM-PR-DELIVERY-ANCHOR-WIRED` (the rule is present exactly once, carries its load-bearing phrases and its pinned wording, and is mirrored, indexed, generated and wired) and gate `CM-PR-DELIVERY-ACCOUNT-NAME-FREE` (the reviewer and assignee accounts the consumer declares, read at run time from the consumer's own configuration and never stored here, appear nowhere in its corpus, which is the rule files and every file class this anchor added or changed (gates, generated gates, tests, registries, guides) plus, on request, every file changed since a given commit, scanned in the raw text and in a normalised form that undoes look-alike letters of other scripts, invisible characters and full-width forms: `PASS` only when at least one account was read and none was found, `FAIL` naming file and line when one is found, `SKIP` (exit 3) when no consumer list exists, `BLIND` (exit 2) when a list exists and cannot be read or the control needle fails), each with a paired mutation test, and the propagation gate. (3) The item-level seams are recommended gates, registered as deferrals and NOT claimed implemented: `CM-PR-LANDING-READBACK` (`OWED-GATE-182`; FAIL: a pull request reported landed whose read-back is absent, whose merge is a squash or rebase, that was merged without a source-correctness GO recorded for the merged head, without a self-review read back for the merged head, while the remote base tip was not an ancestor of the merged head, or by an agent under a human merge gate, whose reviewers were not shown by the platform, or whose task branch was deleted before every upstream held its head; golden-FALSE: a merge commit whose second parent is the reviewed head, self-reviewed and read back, with the branch pruned after parity), `CM-PR-EVIDENCE-RESOLVES-FROM-TIP` (`OWED-GATE-183`; FAIL: an evidence path of a `Reproduction:` line or evidence trailer in a pull request that is absolute, outside the repository, absent from the head tree or of another sha256, or a tool-written ledger path outside the project's list; golden-FALSE: a repository path with its matching sha256 and a host path added beside it) and `CM-SUBMODULE-PIN-MIRROR-PARITY` (`OWED-GATE-184`; FAIL: a parent pin bump reported ready to land while a declared upstream of the submodule does not contain the pinned commit or was not read; golden-FALSE: every upstream `PRESENT`). Paired §1.1 mutations: a squash landing reported as landed, a merge without a recorded GO for the merged head, a merge on a stale base, a merge with no self-review on the platform, a reviewer counted without the read-back, an evidence path moved outside the repository, a pin bump marked ready with one mirror lagging; each MUST make its gate FAIL.

**(I) WHAT THIS ANCHOR DOES NOT CHANGE.** §11.4.113 (no force-push), §11.4.142, §11.4.209 and §11.4.235 (the independent review and its GO: an approval by a configured reviewer on the platform and the author agent's self-review are additional checks, never a substitute for the source-correctness GO), §11.4.240, §11.4.181, §11.4.188, §11.4.233(G), §11.4.290, §11.4.292 (its vocabulary and clauses), §11.4.293 (its four out-of-scope reasons), §11.4.296 and §11.4.288 outside the three points of clause (A) keep their full text. A project without the declaration keeps §11.4.288 as written.

**Honest boundary (§11.4.6).** The two gates shipped with this anchor prove that the RULE is present exactly once, carries its load-bearing phrases and its exact reviewed wording (the canon block, the mirror block and the refinement notes it adds are each pinned in the gate by the sha256 of their text with all whitespace removed, so any change other than whitespace fails the gate until the pin is updated in a reviewed edit of the gate; a pin proves that the wording is the reviewed one, never that it is right), and is mirrored in the four context carriers, indexed, generated into the group, rule file and catalog and wired into the seams that carry rules, and that the reviewer accounts a consumer declares are absent from the rule corpus. They do NOT prove that any pull request was opened, assigned, self-reviewed, reviewed, read back, merged by its declared merger, landed in the declared form or retired, or that any mirror holds a commit: those item-level seams are the three deferrals of clause (H)(3), NOT claimed implemented (§11.4.227(A)). The constitution ships no delivery tool and no hosting-platform client; that tooling is the consuming project's. The account scan matches whole account names case-insensitively, in the raw text and in its normalised form; it scans its corpus, not the whole tree (a PASS says nothing about a file outside it); it cannot know an account the consumer did not declare, and an account name that is also a common word would be reported wherever that word appears.

Composes with §1.1 / §2.1 / §9.2 / §11.4.6 / §11.4.17 / §11.4.35 / §11.4.66 / §11.4.92 / §11.4.113 / §11.4.142 / §11.4.181 / §11.4.188 / §11.4.202 / §11.4.209 / §11.4.227 / §11.4.233(G) / §11.4.235 / §11.4.240 / §11.4.273 / §11.4.288 / §11.4.289 / §11.4.290 / §11.4.292 / §11.4.293 / §11.4.296.

Classification: universal (§11.4.17) — no project literal; the consuming project supplies its decision identifier, mode, base branch, remote, branch prefix, reviewer list per repository, author-only reviewer policy, landing form, merger, protected branches, guard state, shared single files, tool-written paths, evidence directory, merge window and upstream list as DATA (§11.4.35). Propagation gate `CM-COVENANT-114-297-PROPAGATION` (literal `11.4.297`, generated wrapper plus paired mutation test) + gate `CM-PR-DELIVERY-ANCHOR-WIRED` + gate `CM-PR-DELIVERY-ACCOUNT-NAME-FREE` + a paired §1.1 mutation test for each. Gate code shipped: `scripts/gates/cm_pr_delivery_anchor_wired.sh` + `scripts/gates/cm_pr_delivery_anchor_wired_mutation_test.sh` + `scripts/gates/cm_pr_delivery_account_name_free.sh` + `scripts/gates/cm_pr_delivery_account_name_free_mutation_test.sh` (§11.4.6 / §11.4.201 / §11.4.273).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.297.

**Non-compliance is a release blocker. No escape hatch — no `--squash-merge-OK`, `--rebase-merge-OK`, `--merge-without-GO`, `--merge-on-stale-base`, `--merge-without-self-review`, `--self-review-is-the-GO`, `--agent-merges-under-human-gate`, `--merge-moved-head`, `--multi-task-branch`, `--annotated-roadmap-item`, `--skip-push-readback`, `--skip-reviewer-readback`, `--drop-refused-reviewer`, `--reviewer-names-in-constitution`, `--evidence-outside-repo-OK`, `--delete-branch-before-parity`, `--pin-before-submodule-merge`, `--claim-mirror-parity-without-readback`, `--claim-server-side-protection` flag exists.**

### §11.4.299 — Merged is not delivered until pushed: after every merge into `main`, in the project root and in every own-org submodule touched, the merged `main` is fast-forward pushed to EVERY declared upstream and read back per upstream with `git ls-remote` before the work is reported done or the parent pointer moves; a partial push is a defect; a blocked push is reported BLOCKED, never bypassed (User mandate, 2026-11-24)

**Forensic anchor — verbatim operator directive (2026-11-24):** "After we merge PRs and update our main repo(s), all changes we bring into main MUST BE fully pushed to ALL UPSTREAMS! Make sure this is also clear in our root Constitution (submodule) and always respected!"

**The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227).** §2.1 makes the multi-upstream push the norm; §11.4.36 installs the upstream recipes on clone; §11.4.71 and §11.4.113 require the push to every upstream as a fast-forward; §11.4.88 moves the push to the background; §11.4.288(B)(1) ends landing with a fast-forward push to every upstream and (B)(4) requires a vehicle's commits to be on every upstream before it is retired; §11.4.297(F)(4) requires the per-upstream parity table for a SUBMODULE pin bump. What none of them says in one place is the delivery boundary itself: under pull-request delivery the merge is performed ON ONE HOSTING PLATFORM, so at the moment a pull request reads "merged" exactly one upstream carries `main`, and the other upstreams are behind until somebody pushes them. Reporting "merged" as "delivered" in that window, for the project root or for a submodule, leaves every other mirror stale with no signal. This anchor fixes the definition and makes it checkable.

**(A) DEFINITION: MERGED MEANS MERGED AND PUSHED TO EVERY UPSTREAM.** After a merge into `main` of an own repository (the project root, every own-org submodule at any depth, every constitution hub engine; §11.4.288 Terms), whether the merge was made on a hosting platform (§11.4.297), by `git merge --ff-only` (§11.4.288(B)(3)) or by the §11.4.113 merge-onto-latest-main procedure, the work is NOT delivered, NOT done, and MUST NOT be reported as merged-and-done, closed, released or handed back, until the merged `main` tip is on EVERY declared upstream of THAT repository. A DECLARED UPSTREAM is the union, de-duplicated by normalised URL, of (1) every push URL of every remote (all of them, read with `git remote get-url --all --push <remote>`; the form without `--all` prints the first URL only and undercounts a fan-out), and (2) the repository of every ENABLED recipe `upstreams/*.sh` (`UPSTREAMABLE_REPOSITORY`; a `*.disabled` recipe is not enabled), as installed by §11.4.36. The push is a FAST-FORWARD of the remote `main` to the merged sha through the project's sanctioned push path (§2.1, §11.4.88), never forced (§11.4.113 is unchanged and absolute: no `--force`, no `--force-with-lease`, no `+ref`).

**(B) THE READ-BACK IS THE PROOF.** For every declared upstream the agent runs the read-only `git ls-remote <upstream> refs/heads/main` AFTER the push and records the tip. The verdict per upstream is closed: `CURRENT` (tip equals the merged sha), `AHEAD` (the tip contains the merged sha), `BEHIND` (push owed), `DIVERGED`, `DIFFERS` (tip not in the local object store, direction unknown), `NO-BRANCH`, `UNREACHABLE`, `EXEMPT` (clause (E)). Only `CURRENT`, `AHEAD` and `EXEMPT` are parity. A push tool's exit status is not parity; "pushed to all upstreams" is never written without the per-upstream read-back (§11.4.6, §11.4.297(F)(4)); the report carries the table, one row per upstream, tip and verdict.

**(C) ORDER FOR SUBMODULES AND THE PARENT POINTER.** A submodule's merged `main` reaches every upstream of THE SUBMODULE first; only then does the parent record the new gitlink and the `helix-deps.yaml` `ref` (§11.4.31) together in the parent's change (§11.4.288(D), §11.4.297(F)(3)/(4)). A parent pointer to a commit that any upstream of the submodule lacks is a defect: a fresh clone from that upstream cannot initialise the submodule. The parent's own merge is then subject to clauses (A) and (B) for the parent's upstreams. The wave is complete only when the leaf submodule, each intermediate repository and the root all read parity.

**(D) A PARTIAL PUSH IS A DEFECT; A BLOCKED PUSH IS REPORTED.** A push that reaches some upstreams and not others is a defect of the delivery, recorded as such, and re-driven (fetch, integrate per §11.4.113 if the remote moved, push again) until parity or until the block is established. A push refused by a gate, a hook, a branch protection, an authentication failure or a non-fast-forward is reported as `BLOCKED` with the upstream, the refusal text with any credential removed (§11.4.10) and the owed action; it is NEVER bypassed (no `--no-verify`, no hook disabled, no force, no credential borrowed) and never silently skipped. While any upstream is `BLOCKED` or `UNREACHABLE` the work item is not done and the report says which upstream is behind and by how many commits; "UNCONFIRMED parity" is the honest state, never "done".

**(E) VISIBILITY AND DECLARED MIRRORS.** Every push stays inside the visibility rule of the repository: a repository whose only declared upstreams are private stays private, and nothing is pushed to an upstream whose visibility the project cannot establish for a repository that must stay private (the project's content-boundary rules govern). A mirror that is NOT fed by `git push` of `main` — for example a public mirror fed by a reviewed snapshot or export — is exempt from clause (A) ONLY where a RECORDED operator decision (§11.4.66) declares the repository, the mirror and the reason as DATA in a tracked file; the exemption is read by the verification tool, is printed as `EXEMPT` with its reason on every run, never applies by default, and an exemption with an empty reason is refused (the run is `CANNOT-DETERMINE`). This constitution names no repository or account.

**(F) MECHANICAL ENFORCEMENT (§11.4.75, §11.4.205).** The constitution ships the instruments (the clause (H) check is `scripts/sync/verify_constitution_latest.sh`; paired mutations L1 to L5 in the same test): `scripts/sync/verify_upstream_parity.sh` (read-only; enumerates the declared upstreams of one repository with `--repo`, or of a whole fleet derived from `.gitmodules` with `--fleet`, never from a hardcoded roster; exits 0 every upstream `CURRENT`, `AHEAD` or `EXEMPT`, 1 any `BEHIND`, `DIVERGED`, `DIFFERS` or `NO-BRANCH`, 2 cannot determine — a repository with no declared upstream, an `UNREACHABLE` upstream, an uninitialised own submodule, an exemption without a reason; a 2 is never a pass and a 1 outranks a 2) and `scripts/sync/push_all_upstreams.sh` (the guarded post-merge helper: dry run by default, `--apply` pushes `SHA:refs/heads/main` to each `BEHIND` upstream with no force construct, reports `PUSHED` or `BLOCKED`, and ends with the verifier's read-back). The recommended gate `CM-UPSTREAM-PARITY-AFTER-MERGE` is `scripts/gates/cm_upstream_parity_mutation_test.sh`'s subject: its paired §1.1 mutations prove the verifier catches a behind upstream, a diverged upstream, a recipe-only upstream, a second push URL of one remote, an unreachable upstream, an empty declaration and an exemption without a reason, and that the helper never forces and never touches a diverged upstream. A consuming project wires the verifier (a) as a check in its check registry with the paired proof, (b) into its post-merge step of the delivery tooling, so a pull request is reported landed only after the read-back, and (c) into its pre-push or session-end sweep over the whole fleet. Enforcement claims carry ENFORCED, PROVISIONAL or UNCONFIRMED (§11.4.297(G)); a project that has not wired (a) to (c) reports the rule as PROVISIONAL, not ENFORCED.

**(G) WHAT THIS ANCHOR DOES NOT CHANGE.** §2.1, §11.4.36, §11.4.71, §11.4.88, §11.4.113, §11.4.288 and §11.4.297 keep their full text; this anchor adds the delivery definition of clause (A), the read-back of clause (B), the order of clause (C), the defect and BLOCKED vocabulary of clause (D), the visibility and exemption rule of clause (E) and the instruments of clause (F). Force-push stays forbidden without exception (§11.4.113).

**(H) THE CONSTITUTION SUBMODULE IS ALWAYS THE LATEST UPSTREAM, RECURSIVELY.** A consuming project's constitution submodule MUST always be the latest upstream constitution `main`, with every nested submodule of it initialised and at its recorded pin and current against its own remote. It moves only by `git fetch` then `git merge --ff-only` (the pin move classified first: zero divergent; never a rebase, never force; a divergence is stopped and reported), the consuming repository's gitlink and its `helix-deps.yaml` `ref` move together in one change, and that change is delivered and pushed to every upstream of the consuming repository under clauses (A) to (D). `scripts/sync/verify_constitution_latest.sh --root <project>` is the read-only instrument: exit 0 the checkout equals the recorded gitlink and the upstream `main` and every nested submodule is initialised, at its pin and at its remote head; exit 1 BEHIND, AHEAD, DIFFERS, gitlink DRIFT, an uninitialised or not-at-pin nested submodule or a nested submodule behind its remote; exit 2 cannot determine (an unreachable remote, a missing submodule, a recursive submodule status that itself fails because a nested gitlink has no mapping); a 2 is never a pass and a 1 outranks a 2. It reports; it never fetches, moves or pushes anything.

**Honest boundary (§11.4.6).** `git ls-remote` proves what the hosting platform answered at that moment; it proves the tip, not that the content is correct, and a later push by someone else can move it (the read-back is a reading of a time, not a property). The verifier reads `refs/heads/main` (or the `--branch` given); other refs are not covered. The shipped paired test uses throwaway local repositories as upstreams to test the tool's own logic; the proof that a real merge reached the real upstreams is the live per-upstream read-back this anchor demands, recorded with the delivery.

Composes §2.1 / §9.2 / §11.4.6 / §11.4.10 / §11.4.17 / §11.4.31 / §11.4.35 / §11.4.36 / §11.4.66 / §11.4.71 / §11.4.75 / §11.4.88 / §11.4.113 / §11.4.201 / §11.4.205 / §11.4.288 / §11.4.297.

Classification: universal (§11.4.17) — no repository, account, host or project literal; the consuming project supplies its upstream declarations, exemption data and sanctioned push path as DATA.

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.299.

**Non-compliance is a release blocker. No escape hatch — no `--merged-means-done`, `--push-one-upstream-OK`, `--skip-upstream-readback`, `--pointer-before-submodule-push`, `--bypass-push-gate`, `--force-to-reach-parity`, `--silent-skip-blocked-upstream`, `--exempt-without-recorded-decision` flag exists.**

### §11.4.305 — Upstream fork-fix-contribute-return: a defect found in a third-party component is root-caused, fixed in a fork the project controls, pinned to that fork at a recorded commit only for as long as it is needed, contributed back through the upstream's official contribution channel (a pull request, or the review ref or patch list the upstream documents), and the pin returns to the mainstream release or upstream `main` once a re-run of the original reproduction proves the defect gone there; every fork pin is a tracked item with an expiry, a security fix stays private until its disclosure point, and a fork never becomes permanent without a recorded operator decision (User mandate, 2026-12-07)

**Forensic anchor — verbatim operator mandate (2026-12-07T18:47:39Z, UTC, which is 19:47:39 CET; `CRITICAL`). The complete message exactly as typed, with its two misspellings kept and marked [sic]:** "CRITICAL: Fix everything and make it work properly! Introduce another critical rule / constraint in Constitution we are going to start following - once we sport [sic] issues in components, we determine its root GitHub (or other Git providers) repo, we do fork it, apply all fixes - following our constitution rules, and once we confirm fixes working we contribute and create offical [sic] PR! After PR gets merged and new version containing it released (or merged to main) we switch to mainstream again! Make this regular part of development practices we are going to follow! We MUST HAVE no issues in our or 3rd party dependency codebases!" Normalised reading (an aid, never a substitute for the quote): "sport" is read as "spot" and "offical" as "official"; the first sentence ("Fix everything and make it work properly!") directs the work that was in progress when the message was sent and is not part of this rule. The message is recorded in `docs/requests/history.md` (§11.4.208) as row `R-2026-12-07T18-47-39Z`.

**The gap this anchor closes (stated so it is not restated elsewhere, §11.4.227).** §11.4.302(A) puts an issue in a third-party component in scope "as far as the project can act: the project's own workaround, pin, patch or upstream report (§11.4.28)", but names no lifecycle for acting. §11.4.288(A) says a third-party submodule is never committed to and that a needed change "goes upstream to its owner or into a fork that becomes an own repository by recorded operator decision (§11.4.66)", but says nothing about when the fork ends or which rules bind it. §11.4.270 governs adopting a dependency, §11.4.233(G) a drifted or unfetchable pointer, §11.4.297 our own pull requests and §11.4.271 a time-bounded exception. No anchor said that a third-party defect is fixed in a fork the project controls, that the fix is offered upstream through the upstream's official channel, that the fork pin is temporary and tracked, or that the project returns to the mainstream version once that version is shown to be free of the defect. Without that, a fork pin is either never made (the defect stays, contrary to §11.4.302) or never removed (a silent permanent fork that drifts away from upstream security and bug fixes).

**Terms (named once).** A THIRD-PARTY COMPONENT is any dependency the project does not own, consumed as a submodule, a package from a registry, a container image built from source, a vendored tree or a tool built from source. Its UPSTREAM is the repository its owner publishes on any git hosting provider (GitHub, GitLab, Gitea, Codeberg, Gerrit, a self-hosted server and so on), located from the component's own metadata (its package manifest, its `.gitmodules` URL, its project page), never guessed (§11.4.6). The FORK NAMESPACE is an organisation or account the project declares as DATA (§11.4.35) to hold forks; it MUST NOT be on the consumer's own-org list (§11.4.31(B), §11.4.79(6)), so every rule that classifies a repository by that list keeps treating the fork's code as third-party code. The FORK is the copy of the upstream in the fork namespace; clause (H) lists the rules that bind it. A FORK PIN is the project's dependency reference (a submodule gitlink, a lockfile git source, a module `replace` directive, a patch-manager entry; the mechanism is consumer DATA) pointed at a recorded fork commit instead of an upstream release or upstream commit. MAINSTREAM is the upstream's own published release or a commit on the upstream's default branch (`main` in this text), never the fork. The CONTRIBUTION CHANNEL is the official way the upstream accepts changes, read from the upstream's own contribution documentation and recorded per upstream as DATA, from the closed set of clause (F). The CONTRIBUTION BRANCH is the branch in the fork that carries only the fix commits on top of the current upstream base; its CONTRIBUTION BASE is the upstream commit it was cut from (`git merge-base <contribution-branch> <upstream>/main`), recorded in the register row when the branch is cut and recomputed after a fetch when the branch is retired (§11.4.288 amendment note of 2026-12-07). The FORK REGISTER is a tracked, consumer-owned DATA file (default `docs/dependencies/upstream_forks.tsv`, §11.4.35) with one row per fix: a fork that carries more than one fix has one row for each, and those rows share the dependency, the fork URL and the pinned fork commit. Each row records its FIX COMMITS, the fork commit ids that implement its fix. A REVERT COMMIT of a row is a new commit on the fork's `main` that reverts the row's fix commits (`git revert`, never a history rewrite, §11.4.113); it is recorded on the row when a clause (E) decision, or the integrity rule of clause (D)(3), takes that fix out of the component. A fork pin CARRIES a row when every fix commit of the row is an ancestor of the pinned fork commit or is patch-equivalent to one (`git cherry` marks it `-`), and no revert commit recorded on the row is an ancestor of the pinned fork commit; carriage is computed from commits, never typed. The PIN SET of a fork pin is every row the pin carries, whatever its lifecycle state. A fork pin is JUSTIFIED while its pin set holds at least one row in an open lifecycle state or in state `operator-retained-fork`; a fork pin that is not justified is UNJUSTIFIED and returns to mainstream under clause (D)(6). The lifecycle state of a row and the state of its upstream contribution are two separate machines: a contribution may outlive its row, and a row may be in a terminal state while its contribution is still open or `unreadable`.

**(A) WHEN THIS LIFECYCLE APPLIES, AND WHEN IT DOES NOT.** It applies when an issue spotted under §11.4.302 is root-caused (§11.4.102) to the third-party component's own code. Before any fork is made: (1) if the defect is in how the project USES the component, the fix is in the project's own code and no fork is made; (2) if a mainstream release or mainstream commit already contains a fix, the project moves to it with a §11.4.270 existence-verdict row (§11.4.270(A) to (C) and (E) apply; §11.4.270(D) does not apply to moving an already-adopted dependency to a newer mainstream version or to its fork, because that dependency already covers the capability) and no fork is made; (3) the upstream's issue tracker, open pull requests, open reviews and list archives are searched for the same defect, and an existing upstream report or pull request is linked and contributed to rather than duplicated (§11.4.214); a report with no fix does not stop the fork: the lifecycle continues and the fix is offered on that report; an existing open fix is reviewed and tested in the project's own use, and the project may pin to it through the fork until it lands. A defect whose fix closes a security vulnerability follows clause (I) before anything is published.

**(B) LIFECYCLE, IN ORDER.** (1) DETECT — the issue is recorded at once as a tracked item (§11.4.302(B)); the item's own reproduction and investigation fields (§11.4.294) carry the detected and root-caused states, which are not fork-register states. (2) REPRODUCE AND ROOT-CAUSE — a live reproduction (§11.4.292) inside the project's real use of the component, recorded as a §11.4.292(E) command, target and symptom signature, and a root cause established as fact (§11.4.102), naming the upstream file and commit where the defect lives. (3) LOCATE UPSTREAM — the canonical upstream repository, its default branch and its contribution channel, read from the component's metadata and the upstream's own contribution documentation and confirmed reachable. (4) FORK — the upstream is forked into the declared fork namespace (a later fix in the same component reuses the existing fork and adds its own row); the fork's `main` follows the upstream default branch and is updated from it only by merge or fast-forward, never by rebase or force (§11.4.113); in the same change the fork-register row is written in state `forked` with its expiry (clause (E)), and the consuming project lists the fork's checkout path in its propagation exclusions file (`config/covenant_propagation_exclusions.tsv`, class `vendored-third-party`, the justification naming the register row) so that the upstream's own `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` or `QWEN.md` is never read as a governance carrier. (5) FIX UNDER THIS CONSTITUTION — the fix is made test-first (§11.4.224(A)) with a regression test in the upstream's own test framework and a §11.4.135 guard in the project that exercises the defect through the project's use of the component, passes independent review (§11.4.142, §11.4.209) and lands on the fork's `main` (§11.4.288; the fork's `main` is upstream plus the project's fixes). (6) PIN — the project's dependency reference moves to that fork commit, which must be reachable from the fork's `main` on every fork upstream (§11.4.288(D), §11.4.299); the same change carries a §11.4.270 existence-verdict row for the fork ref (VERIFIED: the fork URL resolves and the pinned commit is fetchable from every fork upstream; §11.4.270(A) to (C) and (E) apply and §11.4.270(D) does not, as in clause (A)(2)), and the register row moves to `fork-pinned`; when the fork pin already carries other fixes, the new fork commit carries all of them and every row of the pin set records it. (7) LIVE VERIFY — the §11.4.292(E) RED-to-GREEN pair runs on the real target: the same command, target and symptom signature RED on the mainstream pin and GREEN on the fork pin, with machine evidence (§11.4.262, §11.4.289); without that pair no contribution is opened and no "fixed" is claimed. (8) CONTRIBUTE — the fix is offered upstream through the declared contribution channel from the contribution branch, which is a §11.4.288(B) vehicle whose recorded necessity is "upstream contribution head" (§11.4.288 amendment note of 2026-12-07); the contribution follows clause (C). (9) TRACK — the upstream contribution is a field of the tracked item and of the register row, its state read back from the hosting platform or the list archive on a cadence the consumer declares, never assumed. (10) RETURN — clause (D). (11) EVIDENCE — every step above records its evidence path, sha256 and time on the item.

**(C) CONTRIBUTION CONSTRAINTS.** (1) NEVER push to the upstream repository, with one exception: when the declared channel is `review-ref`, the contribution is pushed to the review ref the upstream documents for that purpose (for example Gerrit's `refs/for/<branch>`) and to no other ref, never a branch, a tag or anything under `refs/heads/`; for `mailing-list-patch` nothing is pushed upstream, and the patch series (`git format-patch`) is sent to the documented list (`git send-email`). (2) A contribution is made only from the contribution account (and, for patches, the mail identity) the project declares as DATA, under the standing authority of this mandate. With no declared account the contribution branch or patch series is prepared on the fork, its text is drafted on the item, and the state is `upstream-pr-prepared`; a question is raised to the operator at once (§11.4.66), every §11.4.97 progress report lists each prepared-but-unopened contribution until it is opened or an operator decision is recorded, and the clause (E) expiry keeps running. A contribution is never made from an undeclared account. (3) The upstream's contribution guidelines, code style, commit-message rules, sign-off (DCO) rules and any stated policy on AI-assisted contributions are read and followed; a contributor licence agreement is the operator's to sign, never an agent's, and its absence is state `blocked-cla`; a policy that forbids the contribution is a recorded operator decision (§11.4.66), never worked around. (4) The fork respects the upstream licence: a component whose licence forbids modification or redistribution is never forked; that case goes to clause (E)(3). (5) The contribution, its branch, its commits and every public comment carry no secret, no credential, no personal data and no content of a private repository (§11.4.10, §11.4.303); evidence attached publicly is reduced to what the upstream needs to reproduce. (6) Force-push is forbidden on the fork and on the contribution branch (§11.4.113). Review changes requested by the upstream are new commits on the contribution branch, and they are also landed on the fork's `main` and re-pinned so the project runs what upstream will merge. When the upstream asks for a rebase, a squash or a reworded history, the old branch is never rewritten: a NEW contribution branch is cut from the current upstream base in the requested shape and offered through the channel's own update path. For `fork-pull-request` a NEW pull request supersedes the old one, the two are linked both ways and the old one is closed with the link; for `mailing-list-patch` a `v2` series is sent in reply to the old series; for `review-ref` the new branch is pushed as a new patch set of the SAME change (the same `Change-Id`), which that channel defines as an update, so nothing is closed upstream. In every channel the old and new branches are linked on the item (§11.4.214), the old contribution is recorded `superseded`, and the old branch is retired under the §11.4.288 amendment note of 2026-12-07 once the new contribution is read back.

**(D) RETURN TO MAINSTREAM.** The return happens as soon as a mainstream release or upstream `main` contains the fix, whichever comes first, and the deciding evidence for the return is the re-run of the original reproduction on the mainstream pin; ancestry is a supporting signal, never the deciding one. (1) CANDIDATE — the contribution state is read back from the platform or the list archive, and the candidate mainstream ref is the first mainstream release that contains a fix for the defect or, before such a release exists, the upstream `main` commit that contains it. The mandate's words "new version containing it released (or merged to main)" are applied as written: a dependency the project consumes by release may also return to an upstream `main` commit (a mainstream commit, not the fork), and a tracked item then moves it to the first release that contains the fix. INTERPRETATION (UNCONFIRMED; the §11.4.66 confirmation is owed to the operator and has not been asked yet): where the pin mechanism cannot reference an upstream commit (for example a registry package with no git source), the return waits for the release. (2) MOVE — the dependency reference moves to the candidate ref on a vehicle, with a §11.4.270 existence-verdict row for that ref. (3) DECIDE — the return moves the whole fork pin, so it is decided for every fix the pin carries, not only for the fix that triggered it, whatever the lifecycle state of its row. A fork pin whose pin set holds a row in state `operator-replaced-dependency` or `operator-workaround` is an integrity defect, because that row's fix was taken out of the component by clause (E) and the pin still ships it: the return is refused, a tracked item names the pin, and the item is resolved by moving the pin to a fork commit that contains a revert commit of the row (one is landed on the fork's `main` and recorded on the row when the row records none), after which the return is decided again. For each row of the pin set, the original reproduction of clause (B)(2), the same recorded §11.4.292(E) command, target and symptom signature, and the §11.4.135 guard of clause (B)(5) are re-run on the candidate mainstream pin with machine evidence (§11.4.262, §11.4.289). RED for any row means that defect is not gone from mainstream, the return is refused, the pin stays on the fork and every open row of the pin set stays open. A RED re-run of a row in state `returned-to-mainstream` is an upstream regression of a fix mainstream once held: the row is reopened in state `fork-pinned` with a new clause (E) expiry, its recurrence-linked tracked item is opened (§11.4.214), and a follow-up contribution is offered under clause (B)(8). GREEN for every row, with no row of the pin set in state `operator-retained-fork`, means each defect is gone from mainstream and the return proceeds. GREEN for every row, with a row of the pin set in state `operator-retained-fork`, does not return automatically: the operator is asked at once for a release decision (§11.4.66), which either releases the retained row (the return proceeds and that row closes `returned-to-mainstream`) or keeps the fork (the pin stays on it, and every open row of the pin set stays open with that decision as its named blocker). A RED re-run of a row in state `upstream-merged` whose merged change is incomplete or was reverted upstream opens a follow-up contribution recorded on the same row: the row moves back to `upstream-pr-prepared` or `upstream-pr-open`, the new contribution is linked to the merged one (§11.4.214), and the clause (E) expiry keeps running. (4) SUPPORTING SIGNALS, recorded but never deciding: the platform's merged state and merge commit, `git merge-base --is-ancestor <merge-commit> <candidate-ref>` after a fetch, and patch equivalence (`git cherry`). A GREEN re-run with a failing ancestry check is the expected case when the upstream fixed the defect in a different commit of its own, superseded the project's contribution, or released a cherry-picked backport from a maintenance branch; it is recorded as return basis `fixed-upstream-differently` (a return basis, never a lifecycle state) and the return proceeds to `returned-to-mainstream`. A passing ancestry check with a RED re-run refuses the return. (5) CLOSE — for every row of the pin set, an upstream contribution that is still open, has changes requested, or is stale when the return is decided is withdrawn first: the project closes its pull request, abandons its review-ref change, or replies on the list withdrawing the series, each with a link to the mainstream fix, and reads it back `closed-unmerged`. A contribution read back `unreadable` cannot be withdrawn and read back, so it does not hold the return: a tracked item owns its contribution branch until the contribution reaches one of the ends of the §11.4.288 amendment note of 2026-12-07 (one that stays `unreadable` ends through the clause (E) decision that records it `abandoned-unreadable`). Then every row of the pin set in an open lifecycle state, and an `operator-retained-fork` row the operator released under (3), is closed in state `returned-to-mainstream`, each with its own return trigger and return basis, while a row already in a terminal state keeps its state; each contribution branch whose contribution has ended is retired under the §11.4.288 amendment note of 2026-12-07, and the fork kept, archived or deleted by the project's declared retention rule under §9.2: a fork that another pin of the project still uses, or that holds an open fix or an `operator-retained-fork` fix, is kept, and before a fork is archived or deleted, every fix commit of ours that no other repository of the project holds (the usual case when the upstream fixed the defect differently) is preserved in a `git bundle`, checked with `git bundle verify` and recorded on the item with its sha256. (6) UNJUSTIFIED PIN — a fork pin that becomes unjustified (every row of its pin set is in a terminal state other than `operator-retained-fork`, or it carries no row) returns at once, in the change that made it unjustified or in the next one: the candidate is the latest mainstream release or, where (1) allows it, the latest upstream `main` commit, and steps (2) to (5) run as for any return, so a RED re-run of a `returned-to-mainstream` row reopens that row under (3) and the pin is justified again.

**(E) EXPIRY AND NO SILENT PERMANENT FORK.** Every register row in an open lifecycle state carries an expiry date from the moment it is written in state `forked`, so a fork whose fix never reaches a pin expires too; a row in a terminal state carries no expiry (an `operator-retained-fork` row carries its upstream-merge cadence item instead), and a fork pin with no open row and no `operator-retained-fork` row is unjustified and returns under clause (D)(6), so no fork pin stays on the fork without an expiry or a recorded operator decision; the expiry window, the stale-contribution window N, the unreadable window U (how long a contribution may be read back `unreadable` at every read-back before it is escalated) and the read-back cadence are consumer DATA (§11.4.35, §11.4.267(E)), and a project with register rows but no declared windows is in a CONFIG ERROR, never unbounded. When the expiry passes, or the upstream contribution is closed unmerged, rejected, shows no upstream activity for N days, has been read back `unreadable` for U days, or its upstream repository, review server or list archive is read back as gone (deleted, or answering not-found or gone), the item is escalated to a recorded operator decision (§11.4.66, §11.4.267(D)) choosing one of: (1) extend, through a §11.4.271 waiver with a new expiry; (2) keep the fork as a maintained component (state `operator-retained-fork`), with a tracked item that merges upstream changes into it on a declared cadence so it does not fall behind on upstream security fixes; (3) replace the dependency (§11.4.270), state `operator-replaced-dependency`; (4) carry the change as a project-side workaround outside the component, state `operator-workaround`. Decision (3) is taken for the dependency, never for one row: every register row of that dependency that is in an open lifecycle state or in state `operator-retained-fork`, whether or not a fork pin carries it, closes `operator-replaced-dependency`, the replacement removes every pin of the dependency, and the fork follows the retention rule of clause (D)(5). Decision (4) takes the fix out of the component: the workaround and its §11.4.135 guard land in the project's own code, a revert commit of the row lands on the fork's `main` and is recorded on the row, and in the same change every fork pin that carries the row moves to a fork commit that contains that revert, or returns under clause (D)(6) when it becomes unjustified; the decision is complete only when the original reproduction of clause (B)(2) re-runs GREEN with the workaround on a pin that no longer carries the fix. A contribution closed, or still open, because the upstream fixed the defect another way is not escalated: it goes to clause (D), where a GREEN re-run returns the project to mainstream (a still-open contribution is withdrawn, clause (D)(5)); if the re-run there is RED, the defect is still in mainstream and the closed contribution is escalated like any other. Every decision also records what happens to an upstream contribution that is still open or `unreadable`: it is withdrawn and read back `closed-unmerged`; or, when it cannot be read back (the escalation for U days `unreadable` or for an upstream read back as gone), it is recorded `abandoned-unreadable` and its contribution branch retires under the §11.4.288 amendment note of 2026-12-07, every commit that note's step (a) marks `+` being preserved in a verified `git bundle` first (§9.2); or it is left open under a tracked item that owns the contribution branch until the contribution reaches one of the ends of that note. Decisions (2) to (4) close the register row in their terminal state whichever of these is chosen; decision (1) keeps the row open with its new expiry. A decision on one row of a shared fork pin changes only that row, except decision (3), which covers the whole dependency: the other rows keep their own states, and the pin itself moves only by clause (D), by decision (3) or by the revert of decision (4). An escalation that concerns only the upstream contribution of a row already in a terminal state (stale for N days, read back `unreadable` for U days, or its upstream read back as gone) is a decision about that contribution and its branch only: the contribution is withdrawn and read back `closed-unmerged`, kept open under a tracked item that owns its branch, or recorded `abandoned-unreadable` with its contribution branch retiring under the §11.4.288 amendment note of 2026-12-07 after every commit that note's step (a) marks `+` is preserved in a verified `git bundle` (§9.2); such an escalation never offers decisions (1) to (4) and never changes the row. A fork that a decision retires before any pin (a row still `forked`) has its fix commits preserved the same way before it is archived or deleted. A register row in an open lifecycle state that is past its expiry with no such decision is a defect, never a quiet default.

**(F) CLOSED VOCABULARIES.** Lifecycle state of a fork-register row: `forked` / `fork-pinned` / `upstream-pr-prepared` / `upstream-pr-open` / `upstream-merged` / `returned-to-mainstream` / `security-private` / `blocked-cla` / `operator-retained-fork` / `operator-replaced-dependency` / `operator-workaround`; the terminal states are `returned-to-mainstream` and the three `operator-*` states, and the other seven are the open lifecycle states; the names `upstream-pr-prepared`, `upstream-pr-open` and `upstream-merged` are channel-neutral and cover a review-ref change and a patch series as well; `fixed-upstream-differently` is a return basis, never a lifecycle state. Row transitions, a closed list (every other change of a row's state is a defect): a row is written in state `forked` at clause (B)(4), or in state `security-private` at clause (I)(4); `forked` becomes `fork-pinned` at the pin of clause (B)(6); `fork-pinned` becomes `upstream-pr-open` when the contribution is opened and read back, `upstream-pr-prepared` when it is prepared without a declared account (clause (C)(2)), or `blocked-cla` when the upstream requires a contributor licence agreement the operator has not signed (clause (C)(3)); `upstream-pr-prepared` becomes `upstream-pr-open` when the contribution is opened and read back; `upstream-pr-prepared` or `upstream-pr-open` becomes `blocked-cla` when the upstream is found to require a contributor licence agreement the operator has not signed (clause (C)(3)); `blocked-cla` becomes `upstream-pr-open` when the operator has signed the agreement and the contribution is opened and read back; `upstream-pr-open` becomes `upstream-merged` when the contribution is read back `merged`; `upstream-merged` becomes `upstream-pr-prepared` or `upstream-pr-open` on a RED re-run under clause (D)(3); `security-private` becomes `fork-pinned` at the disclosure point of clause (I)(5); every open lifecycle state becomes `returned-to-mainstream` at clause (D)(5), or a terminal `operator-*` state by a clause (E) decision; `returned-to-mainstream` becomes `fork-pinned` on a RED re-run under clause (D)(3); `operator-retained-fork` becomes `returned-to-mainstream` when the operator releases it under clause (D)(3), or `operator-replaced-dependency` by decision (3). The row state follows the contribution state only through these transitions: a contribution read back `closed-unmerged`, `stale` for N days or `unreadable` for U days, or an upstream read back as gone, leaves the row's state unchanged and escalates it under clause (E), and a contribution recorded `superseded` leaves the row's state unchanged while its replacement is read back instead. Contribution channel: `fork-pull-request` (a pull or merge request from the fork, as GitHub, GitLab, Gitea and Codeberg take it) / `review-ref` (a push to the upstream's documented review ref) / `mailing-list-patch` (a patch series sent to the documented list). Contribution state, as read back: `open` / `review-open` / `patch-posted` / `changes-requested` / `merged` / `closed-unmerged` / `stale` / `unreadable`; and as recorded by the project, never read back: `superseded` (a linked new contribution or patch set replaces it, clause (C)(6)) and `abandoned-unreadable` (a clause (E) decision ended a contribution that can no longer be read back) (`unreadable` is never `merged`; `closed-unmerged` covers a contribution closed, abandoned or withdrawn without a merge by either side, for `mailing-list-patch` a withdrawal or rejection read back from the archive; for `mailing-list-patch`, `merged` is recorded only when the patch is read back in an upstream ref). Return trigger: `mainstream-release-contains-fix` / `upstream-main-contains-fix`. Return basis: `our-change-merged` / `fixed-upstream-differently`. Fork-register row fields, at minimum (one row per fix; the rows of one fork pin share the dependency name, the fork URL and the pinned fork commit): dependency name, pin mechanism, upstream URL, upstream base commit, contribution channel, contribution base commit, fork URL, pinned fork commit, fix commits, tracked item id, upstream issue, pull-request, review or patch URL (or `prepared`), lifecycle state, contribution state with its read-back time, expiry, return trigger, return basis, and the evidence path with its sha256 for clauses (B)(7) and (D)(3). A row in state `security-private` is never written to a register that is public or whose visibility is not read back `PRIVATE`; clause (I)(4).

**(G) WHAT THIS ANCHOR CHANGES AND WHAT IT DOES NOT.** It is the standing operator decision §11.4.288(A) requires for "a fork that becomes an own repository", bounded by clause (H): a fork made under this lifecycle needs no separate decision per fork, but a fork kept beyond clause (E) does. It refines the "as far as the project can act" phrase of §11.4.302(A) into this lifecycle. §11.4.288 and §11.4.302 each carry a dated amendment note of 2026-12-07 for the contribution branch; every other composed anchor keeps its full text. A fork consumed as a git submodule is listed in `helix-deps.yaml` under the §11.4.31 schema unchanged: `third_party: true`, the upstream's `licence`, and a `why` naming the register row (the manifest verifier refuses `third_party: true` on an own-org URL and requires it on any other URL, which is why the fork namespace is outside the own-org list). A fork consumed through another pin mechanism (a lockfile git source, a module `replace` directive, a patch-manager entry) is recorded by that mechanism and in the fork register only, because §11.4.31 lists submodules. In both cases the fork metadata lives in the fork register, never as new manifest keys. A fork placed under an own-org organisation is a CONFIG ERROR unless a recorded operator decision (§11.4.66) accepts that the fork then carries every own-repository duty.

**(H) WHICH RULES BIND THE FORK (closed list).** The fork is the project's own repository for exactly these rules, which govern what the project writes to it: §11.4.113 (no force-push, no history rewrite); §11.4.288(B)(1) to (4) and (D), read with the amendment note of 2026-12-07 (the fix lands on the fork's `main`, the pinned commit is reachable from it, the contribution branch is a vehicle whose recorded necessity is "upstream contribution head"); §11.4.297, only where the consumer's declared delivery mode is `pr` (the fix then reaches the fork's `main` through a pull request in the fork; otherwise it lands there directly, §11.4.288(B)(1)); §11.4.299 (the fork's `main` is pushed and read back on every fork upstream); §11.4.142 and §11.4.209 (independent review of the project's own fix commits); §11.4.224(A) (test-first for the fix); §11.4.102 and §11.4.292 (root cause and reproduction); §11.4.10 and §11.4.303 (no secrets); §11.4.287 (destructive-path safety of the scripts that touch it); and §11.4.302(A) to (D) (an issue spotted in the project's own fix; §11.4.302(E) does not bind the fork, which is outside the own-org set, as the §11.4.302 amendment note of 2026-12-07 states). No other rule that binds an own repository binds the fork's upstream-authored content. In particular: no `helix-deps.yaml` is added to the fork (§11.4.31(A)); an upstream `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` or `QWEN.md` in the fork is not a governance carrier (§11.4.157, §11.4.227(B); clause (B)(4) excludes it); the §11.4.224(B) coverage floor, the §11.4.79 own-org CodeGraph inclusion, the §11.4.261 findings sweep, the §11.4.257 to §11.4.259 documentation and badge rules and the §11.4.29 naming rule do not apply to upstream code; and §11.4.156 does not reach the upstream's own CI files, which the project does not change, while the fork's hosted CI is left disabled where the platform allows. The project's fix commits themselves follow the upstream's conventions (clause (C)(3)).

**(I) SECURITY FIXES FOLLOW COORDINATED DISCLOSURE.** For a defect whose fix closes a security vulnerability: (1) the defect is reported to the upstream through its published private channel (its security policy, the platform's private vulnerability reporting or security advisory with its private workspace, or a security mailbox); with no published channel, the operator decides the channel (§11.4.66). (2) Until the disclosure point the upstream agrees or its policy states, the fix, its tests, its reproduction and any description of the vulnerability are never pushed, committed, posted or logged to any repository, branch, issue, pull request, tracker, list or evidence file that is public or whose visibility is not read back `PRIVATE` from its platform (the §11.4.303(B) read-back); a fork of a public repository is treated as public unless its own visibility is read back `PRIVATE`. (3) The project's interim fix lives only in the upstream's private advisory workspace or in a private repository kept under the rules of §11.4.303; the project pins to it only when the pin itself publishes nothing (no public gitlink, `.gitmodules` URL, lockfile entry, commit message or changelog line that names or reveals the fix); otherwise the project uses a project-side mitigation that reveals nothing, or carries the risk under a recorded operator decision. (4) The item and its register row carry state `security-private`, the row being written in that state instead of `forked`, and are kept only in a private store until the disclosure point; while the row is `security-private` its fork checkout is never placed in a public tree, so the propagation-exclusions row of clause (B)(4) is written at the disclosure point, in the change that first places the checkout in a public tree. (5) After the disclosure point the normal lifecycle resumes from clause (B)(6).

**Honest boundary (§11.4.6).** The project cannot make an upstream merge or release anything; "no issues in third-party codebases" is the goal this lifecycle works toward for the issues the project spots (§11.4.302), and a defect nobody spotted stays the business of §11.4.118 and §11.4.261. A fork pin is debt with an expiry, not a solution: while it lives the project does not receive upstream fixes automatically. The ancestry and patch-equivalence checks of clause (D)(4) prove where a commit is, not that the defect is gone; only the re-run of clause (D)(3) proves that, and only for the reproduction and guard the project recorded. The lifecycle applies to components whose source is published in a git repository; a component without published source has no fork and goes to clause (E)(3) or (E)(4). Whether a given platform lets a fork of a public repository be private is a platform property the project reads back, never assumes (clause (I)(2)).

Composes §1.1 / §9.2 / §11.4.6 / §11.4.10 / §11.4.17 / §11.4.28 / §11.4.29 / §11.4.31 / §11.4.35 / §11.4.66 / §11.4.79 / §11.4.97 / §11.4.102 / §11.4.113 / §11.4.118 / §11.4.135 / §11.4.142 / §11.4.156 / §11.4.157 / §11.4.184 / §11.4.208 / §11.4.209 / §11.4.214 / §11.4.224 / §11.4.227 / §11.4.233(G) / §11.4.257 / §11.4.261 / §11.4.262 / §11.4.267 / §11.4.270 / §11.4.271 / §11.4.287 / §11.4.288 / §11.4.289 / §11.4.292 / §11.4.294 / §11.4.297 / §11.4.299 / §11.4.302 / §11.4.303.

Classification: universal (§11.4.17) — no repository, account, provider or dependency literal; the consuming project supplies its fork namespace, contribution account, contribution channel per upstream, pin mechanisms, fork-register path, expiry and stale windows, read-back cadence and fork retention rule as DATA (§11.4.35).

**Canonical authority:** constitution submodule [`Constitution.md`](Constitution.md) §11.4.305.

**Propagation gate `CM-COVENANT-114-305-PROPAGATION`** (literal `11.4.305` as a block-start, exactly-once per governance file, lockstep across carriers; generated wrapper plus paired mutation test). Since 2026-12-07 the shared propagation engine also checks pinned phrases of the compact carrier block and of this canonical block (the Terms and clauses (A), (C), (D), (E), (F), (G), (H) and (I)) through `scripts/gates/covenant_clause_assertions.tsv` (a required phrase missing or a forbidden phrase present in either text FAILs; an unreadable or duplicated canonical block is BLIND), with its paired test `scripts/gates/covenant_clause_assertions_mutation_test.sh`; it proves only that the pinned phrases are present or absent, never that the two texts mean the same thing (§11.4.227(C)). Since 2026-12-08 the engine also locks the whole canonical block, the compact carrier block and the two amendment notes of 2026-12-07 (§11.4.288, §11.4.302) by reviewed digest, recorded in `scripts/gates/covenant_reviewed_digests.tsv` with its paired test `scripts/gates/covenant_reviewed_digests_mutation_test.sh`: any change to a locked body FAILs until a new digest is recorded after a new independent review (§11.4.142, §11.4.209); the lock proves the text is the one recorded, not that it is right. Each digest row names its recorder role, `producer:` or `independent-review:`, and a producer-recorded digest is reported as such and never as reviewed. An `independent-review:` row must name a tracked review file by repository path and sha256, and that file must hold the line `REVIEWED-DIGEST <anchor> <body> <sha256> GO` for the row; a label without such a file is BLIND, so the label alone proves nothing. `CPE_REQUIRE_INDEPENDENT_DIGESTS=1` refuses every producer-recorded row, and every release script that tags sets it: `scripts/release/release_all.sh` (on the release commit it then pushes and tags; its earlier step VALIDATE run reads the working tree and is an early warning only), `scripts/release/tag_and_release.sh` and `scripts/release_tag.sh` run the propagation gate of every anchor that has digest rows, or is in the engine's static digest floor, under that switch through `scripts/release/lib/require_independent_digests.sh` and refuse to tag on a failure. Each of the three runs that seam through `scripts/release/lib/seam_on_commit.sh` on an export of the exact commit it then tags, built from that commit's own objects with replace refs ignored, without reading the working tree or the index, and with only `PATH`, `TMPDIR` and `HOME` passed on from the caller's environment, and tags that commit by its id, so the text the seam read is the text the tag names; a committed symbolic link that leads out of the export is written into it as a regular file holding the link text (with a note), and the seam reads its digest pack, its review files and the files of the locked bodies only where each is a regular file with no symbolic link on its path, so no committed link makes it read bytes the commit does not hold; the export does not cover a submodule that has no local object store (it is exported empty, with a note), the release scripts and the helper themselves (they run from the working tree) or the programs found on `PATH`. The review file binds the label to a file a reviewer wrote, not to a verified reviewer identity: on a single-uid host the separation it records is the `instance` tier at best (§11.4.240(F)), and a forged review file is possible but is itself a tracked change that review sees. An anchor in the engine's static digest floor (§11.4.305 today) keeps at least one canonical-block row and one compact-block row there, whatever its canonical text says. The lock does not see a new override written outside every locked body, for example a new note in another anchor's block. Since the structural re-scope of 2026-12-08 the compact carrier block of this anchor is the canonical title followed by whole canonical sentences in canonical order: sentences adjacent in one canonical paragraph are joined by one space, and every other pair by a bracketed ellipsis (the three characters `[…]` with one space on each side), so the ellipsis always marks an omission or a paragraph break. The selection is data: `scripts/gates/covenant_compact_excerpt_anchors.tsv` lists, for each selected run of sentences, its place in the selection, its length in sentences and its first words. The engine splits the canonical block into sentences by one fixed rule (a sentence ends at `.`, `?` or `!`, optionally followed by `**`, a double quote or `)`, where one space and an upper-case letter, a digit, `(`, `*`, `§`, a backtick or a double quote follow, and at the end of every line), rebuilds the expected compact line from the selection and refuses any carrier line that differs from it byte for byte, which refuses a reordered, dropped, duplicated, cut, injected or pointer-only block alike; it also refuses a selection whose runs are out of order, adjacent without a paragraph break, or carry unbalanced `**`, backticks or parentheses (paired test `scripts/gates/covenant_compact_excerpts_mutation_test.sh`). An anchor in the engine's static excerpt floor (§11.4.305 today) must have selection rows, whatever its canonical text says. The check proves that the compact block is exactly the selected sentences; whether the selection represents the anchor fairly stays review territory (§11.4.227(C)), and the canonical block stays the authority. Since the second structural round of 2026-12-08 the row transitions, re-run outcomes, escalation triggers, decisions, carriage and pin rules of the Terms and clauses (D), (E), (F) and (I) are also recorded in `scripts/gates/upstream_fork_transitions.tsv`, one row per rule, each quoting the canonical words it records; `scripts/gates/upstream_fork_transitions_check.py` refuses a row whose quotation is not in the canonical block, a transition row whose quotation does not name the states it records, a sentence of the Terms or of clauses (A) to (I) that names a lifecycle state and that no row quotes, and a rule set that breaks one of its fixed invariants (every state entered, and every open state able to reach `upstream-merged` through the lifecycle alone, without a return or a clause (E) decision; every RED re-run refusing the return; every clause (E) trigger escalating an open row, and a terminal row's contribution escalating its branch only; no fork pin without an open row, an `operator-retained-fork` row or a rule that returns it; no carried row whose fix clause (E) took out of the component without a revert and a way to resolve it), with its paired test `scripts/gates/upstream_fork_transitions_mutation_test.sh`. The checker holds the table to the text through its quotations and through an ordered sentence record: a row is in force only while its quotation occurs in the canonical block, ends at a clause terminator, and holds the words of the row's consequence from a fixed vocabulary in the checker's code, so a changed trigger, a changed consequence or a disjunct added to a quoted clause takes the row out of force; and the table records every sentence of this whole canonical block, in order and with multiplicity, each under the key of the paragraph it belongs to, so a sentence added, removed, changed, moved, reordered or duplicated anywhere in the block fails. A co-edit of the text and the table, whether a sentence the table marks `unmodelled` really carries no rule, and a wrong `from` or `to` attached to correct words are not seen and stay review territory. The canonical block stays the authority. Recommended mechanism gates, registered as deferrals `OWED-GATE-209` to `OWED-GATE-212` in `scripts/gates/gate_ledger_deferrals.tsv` and NOT claimed implemented (§11.4.6 / §11.4.227(A)): `CM-UPSTREAM-FORK-REGISTER-COMPLETE` (every dependency reference that points at a fork has a register row for every fix the pin carries, with every clause (F) field; every register row in an open lifecycle state, `forked` included, has an unexpired expiry or a clause (E) decision; every row records the fix commits and the revert commits that decide which rows a pin carries; a fork pin that is unjustified (clause (D)(6)) and has not returned fails; golden-FALSE: a project with no fork pins), `CM-UPSTREAM-FORK-RETURN-PROVEN` (a row closed `returned-to-mainstream` cites a GREEN re-run of the original reproduction and the guard on the mainstream pin as the deciding evidence, with the read-back and ancestry results recorded as supporting signals; a row with a GREEN re-run and a failing ancestry check closes `returned-to-mainstream` with return basis `fixed-upstream-differently`; a row closed while its upstream contribution still reads `open`, `review-open`, `patch-posted`, `changes-requested` or `stale` fails; a return decided without the re-run of every row of the pin set, whatever its lifecycle state, fails; a return that changes the state of a row already in a terminal state, other than a released `operator-retained-fork` row, fails; a pin that carries an `operator-replaced-dependency` or `operator-workaround` row fails until it is moved to a fork commit that contains the row's revert commit; a RED re-run of a `returned-to-mainstream` row that does not reopen the row in state `fork-pinned` with its recurrence-linked tracked item (§11.4.214) fails; and a pin with no `operator-retained-fork` row whose candidate mainstream ref re-runs GREEN for every row of its pin set but that is still on the fork fails), `CM-UPSTREAM-FORK-NO-SILENT-PERMANENT` (a register row in an open lifecycle state past its expiry, `forked` included, or with a contribution `closed-unmerged` or `stale`, or `unreadable` past the declared unreadable window, and no clause (D) return, and no recorded operator decision, fails; so does a decision that does not record what happens to a still-open or `unreadable` contribution; an escalation about the contribution of a row already in a terminal state that changes the row's state or offers decisions (1) to (4) fails; a decision (3) that leaves an open or `operator-retained-fork` row of the same dependency open fails; a decision (4) that leaves a pin carrying the row, or that has no GREEN re-run of the original reproduction with the workaround, fails; and a project with register rows but no declared expiry, stale or unreadable window fails, the clause (E) CONFIG ERROR), `CM-UPSTREAM-CONTRIBUTION-READBACK` (every contribution branch in a fork, and every contribution recorded `open`, `review-open`, `patch-posted` or `changes-requested`, is read back from the upstream platform or list archive within the declared cadence; a contribution branch whose upstream contribution has been read back `unreadable` past the declared unreadable window with no clause (E) decision recording it `abandoned-unreadable`, or reads `merged` or `closed-unmerged` while the row's recorded contribution state is still `open`, `review-open`, `patch-posted` or `changes-requested`, fails; so does an `unreadable` read-back recorded `merged`, a contribution with no URL on its declared channel, and a row in state `upstream-pr-prepared` missing from the latest §11.4.97 progress report). Paired §1.1 mutations: delete a register field, close a row without the re-run evidence, let an expiry pass with no decision, record an open contribution with a stale read-back; each MUST make its gate FAIL.

**Non-compliance is a release blocker. No escape hatch — no `--fix-in-place-in-third-party`, `--push-to-upstream`, `--push-to-upstream-branch`, `--fork-without-root-cause`, `--fork-in-own-org-namespace`, `--pin-without-register-row`, `--open-pr-from-undeclared-account`, `--sign-cla-as-agent`, `--secrets-in-upstream-pr`, `--publish-security-fix-before-disclosure`, `--force-push-fork`, `--force-push-on-rebase-request`, `--assume-pr-merged`, `--decide-return-by-ancestry`, `--return-without-rerun`, `--silent-permanent-fork`, `--unbounded-fork-expiry` flag exists.**
