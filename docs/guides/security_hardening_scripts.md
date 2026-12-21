# Security hardening scripts - branch protection, Actions inventory, history secret scan

| Field | Value |
| --- | --- |
| Revision | 10 |
| Created | 2026-11-12 |
| Last modified | 2026-12-21T11:05:00Z (structural replacement note); 2026-12-09T12:41:10Z |
| Status | PROVISIONAL (§11.4.290) |
| Status summary | How to run the three `scripts/security/` tools. Every write path is tested only against a loopback fixture or a fake `gh`; no apply has been run against a real forge or against GitHub. |
| Authority | Tool documentation for `scripts/security/`; no new anchor and no new CM-* token. §11.4.10 (credentials), §11.4.113 (no force push), §11.4.156 (no CI/CD), §11.4.201 / §11.4.273 (instrument honesty), §11.4.18 (script documentation) govern. |
| Scope | Universal (§11.4.17) for the scan; the target and repository lists are this repository's DATA (§11.4.35). |
| Issues | Force-push blocking on a Forgejo instance (Codeberg runs Forgejo; this concerns a Codeberg target a consuming project adds, since the Constitution itself has no Codeberg mirror) is UNCONFIRMED (no read-back field). How Gitea/Forgejo order a glob rule against an exact rule is UNCONFIRMED (a glob rule is reported, exit 6). A live run of the scan with the real gitleaks binary is owed (§11.4.289); whether the real gitleaks runs git with the inherited `GIT_NO_REPLACE_OBJECTS=1` is UNCONFIRMED (CON-425). The effect of disabling Actions on Dependabot for `terminator` is UNCONFIRMED. Round 3 (2026-11-12) is not yet independently reviewed. |
| Generated twins | .html / .pdf / .docx not generated for this revision (honestly absent, §11.4.106(E)). |

> **Structural replacement (2026-12-21, PROVISIONAL):** `gitleaks_run_scan.sh` and `history_secret_scan.sh` now delegate to `scripts/security/lib/scan_engine.py`. Changes: every object is scanned (replace refs, non-commit refs, tag chains, orphans), own orphan/wrapper/message findings FAIL (D1), `gitleaks:allow` never hides (D3), only a reviewed `-i` is honoured (D4), the default path allowlist and the whole-line `generic-api-key` entries are removed (D14, D15), shallow sources are BLIND. Details: `docs/scripts/scan_engine.md`.

## Table of contents

- [Agent-stack posture (fail-open defaults, duplicate authority, unbounded hooks)](#agent-stack-posture-fail-open-defaults-duplicate-authority-unbounded-hooks)
- [The three tools](#the-three-tools)
- [Operator decisions (2026-11-12)](#operator-decisions-2026-11-12)
- [Branch protection](#branch-protection)
  - [Forgejo (Codeberg): force-push blocking is UNCONFIRMED](#forgejo-codeberg-force-push-blocking-is-unconfirmed)
  - [How protection is verified (no force-push leg)](#how-protection-is-verified-no-force-push-leg)
- [Actions inventory and disable](#actions-inventory-and-disable)
- [History secret scan](#history-secret-scan)
- [Credentials](#credentials)
- [Tests](#tests)


## Agent-stack posture (fail-open defaults, duplicate authority, unbounded hooks)

The 2026-12-05 stack-conflict audit (`docs/qa/stack_conflict_audit_2026_12_05/AUDIT.md`)
found six defects in the agent stack that are three classes. They are not security tools
in the `scripts/security/` sense — they are the defaults every agent on this host runs
under — but their blast radius is the same, so they are tracked here.

| class | measured instance | safe state now declared |
| --- | --- | --- |
| fail-open default | `enableAllProjectMcpServers: true` (Claude Code **and** Qwen) auto-approves any cloned repository's `.mcp.json` server commands | `false`, with an explicit `enabledMcpjsonServers` allow-list |
| fail-open default | Qwen `general.defaultPermissionMode: dont_ask` + `permissions.trustDirectories: ["$HOME"]` | `ask`, and an explicit list of the roots actually worked in |
| duplicate authority | opencode `opencode.json` **and** `opencode.jsonc` declaring `mcp` with incompatible schemas; two Jev plugin dirs | one config file; the twin folded in and MOVED aside |
| duplicate authority | Claude Code MCP state in four places, with a permission grant naming a server the repository never declared | the repository declares its project-scope authority (`.mcp.json`); a grant that resolves to no declaration FAILs |
| unbounded hook | all four Claude Code hooks with no `timeout` | an integer timeout in 5..300 s on every hook |

**Where the enforcement lives.** `scripts/agent_stack/policy.tsv` declares the posture;
`scripts/agent_stack/verify_agent_stack_policy.py` judges it read-only;
`scripts/agent_stack/apply_agent_stack_policy.py` fixes it (dry-run by default);
`scripts/gates/cm_agent_stack_no_fail_open.sh` is the class gate with a paired §1.1
mutation test.

```bash
# judge (never writes)
python3 scripts/agent_stack/verify_agent_stack_policy.py --home "$HOME" --root .

# fix (dry-run first; --apply is the operator's act)
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root "$PWD" \
        --trust-root "$PWD"
python3 scripts/agent_stack/apply_agent_stack_policy.py --home "$HOME" --root "$PWD" \
        --trust-root "$PWD" --apply
```

Manual: `docs/manuals/agent_stack_policy_manual.md`. Task-oriented guide:
`docs/guides/agent_stack_safe_defaults_guide.md`. FAQ: `docs/faq/agent_stack_faq.md`.

**Not claimed:** the gate reports the HOST posture and enforces it only under
`HELIX_AGENT_STACK_ENFORCE=1` (a build cannot fix an operator's home, and a hard failure
on an un-applied host is a false refusal). Qwen has no destructive-command guard
equivalent to `scripts/hooks/guard-destructive-paths.py` — a recorded §11.4.280 gap.

## The three tools

| Script | What it does | Default mode | Writes? |
| --- | --- | --- | --- |
| `scripts/security/forge_branch_protect.sh` | Blocks force-push and deletion of one branch (default `main`) on the forges that host the constitution. Nothing else. | `plan` | only `apply`, guarded |
| `scripts/security/github_actions_inventory_disable.sh` | Inventories GitHub Actions in the own orgs; disables Actions for a pinned list of repositories. | `list` | only `apply`, guarded |
| `scripts/security/history_secret_scan.sh` | Read-only full-history secret scan of one repository across all its remotes, with control needles planted inside the scanned mirror. | scan | never to a remote |

Each script prints its full usage and exit codes in its header comment; this guide does not replace it.

## Operator decisions (2026-11-12)

- **Branch protection blocks force-push and deletion only.** No review, status-check, signature or pull-request rule is added. Fast-forward pushes keep working, so the §11.4.113 / §11.4.288 workflow is unaffected.
- **API targets for apply:** the public GitHub constitution repository (`github_hd`) and m3w (`m3w`). This is the apply allowlist in the script. The Constitution itself has no Codeberg mirror ([docs/forges_and_mirrors.md](../forges_and_mirrors.md)); a `codeberg` row a consuming project adds through `FORGE_PROTECT_TARGETS_FILE` can be probed and planned, and an apply against it is refused (exit 3) before any request.
- **GitFlic and GitVerse:** probe only; `plan` prints the manual UI step. No API write.
- **The vasic-digital private repository (`github_vd`)** cannot be protected on the GitHub Free plan: GitHub answers 403 "Upgrade to GitHub Pro" and the script reports it as BLOCKED-PLAN.
- **Actions scope:** exactly the 9 repositories in `scripts/security/actions_disable_allowlist.txt`. The same 9 are built into the script; apply refuses (exit 3) any `--repos-file` whose repository set is not exactly that list, and the confirm token is computed from the built-in list, never from the file passed in. The scope is never recomputed at apply time. A repository that gains a workflow later is reported as a difference and apply is refused. Changing the scope needs a new operator decision and an edit of both lists.

## Branch protection

```bash
bash scripts/security/forge_branch_protect.sh --list
bash scripts/security/forge_branch_protect.sh probe              # read-only GETs
bash scripts/security/forge_branch_protect.sh plan --target m3w  # what apply would send
FORGE_PROTECT_APPLY=yes bash scripts/security/forge_branch_protect.sh apply \
  --target m3w --apply-confirm m3w
```

Apply runs only when all of these hold: `FORGE_PROTECT_APPLY=yes`; exactly one `--target`; `--apply-confirm` names the same target; the target is on the apply allowlist; the target is the built-in target of that name (provider, API base, owner, repository and token variable all equal, not only the name). Otherwise it exits 3. An unknown `--apply-confirm` name is a usage error (exit 2).

With no mode the script runs `plan`, which never writes.

**Each token is bound to one host.** The gh keyring token goes only to `api.github.com`; `GITLAB_TOKEN` only to `gitlab.com`; `M3W_GITEA_TOKEN` only to `git.m3w.org`; `CODEBERG_GITEA_TOKEN` only to `codeberg.org`; `GITFLIC_TOKEN` only to `api.gitflic.ru`; `GITVERSE_TOKEN` only to `api.gitverse.ru`. All of them only over `https` and only on port 443 (no port, or `:443`). The host must equal the bound host exactly (case-insensitive): a longer host that starts or ends with it (`api.github.com.evil.example`, `evilapi.github.com`) does not count. A target (built-in or from `FORGE_PROTECT_TARGETS_FILE`) that names another variable, another host, another port, plain `http`, or a URL with user info is refused at start-up (exit 2) before any request, and every request checks the binding again. The only exception is a loopback API base (`127.0.0.1` or `[::1]`) when `FORGE_PROTECT_TEST_LOOPBACK=yes`; that is how the hermetic tests reach their fixture. Do not set it outside tests. In that mode the script refuses to start (exit 2) while any of `http_proxy`, `HTTP_PROXY`, `https_proxy`, `HTTPS_PROXY`, `all_proxy` or `ALL_PROXY` is set, because a plain-http request would hand the token to the proxy. Outside that mode a proxy only sees an https CONNECT tunnel, so the token stays inside TLS.

`curl` is called with `-q` (no `.curlrc` is read), without `-L` (a redirect is never followed, so a 3xx to another host or port cannot carry the token on) and without `-n` (no `.netrc`).

After the write, the script reads the protection back and checks the **fields**, not the HTTP status:

- **GitHub:** the ruleset has the deletion and non-fast-forward rules, enforcement `active`, target `branch`, it includes `refs/heads/<branch>` and excludes nothing, and it has a `bypass_actors` field that is present and empty. `GET /rules/branches/<branch>` must list both rule types for that ruleset id. An existing ruleset is matched by content, never by name, and it counts as ALREADY COMPLIANT only after the same `GET /rules/branches/<branch>` check: a ruleset that reads compliant but is not listed there is NOT CONFIRMED (exit 1, nothing sent). GitHub leaves out `bypass_actors` for a caller who cannot read the bypass list; such a ruleset is UNCONFIRMED (exit 1, nothing sent). A ruleset with our name but other content is reported NON-COMPLIANT and nothing is sent. The ruleset list is read as one page of 100; a full page is reported UNKNOWN (exit 1, nothing sent) instead of being guessed.
- **GitHub Free, private repository:** reported BLOCKED-PLAN with exit 7, so a caller can tell "not protectable" from "done" (exit 0). The order when several targets run is 4 > 1 > 7 > 6 > 0.
- **Gitea / Forgejo:** `enable_push` is true and the push whitelist is off. When the instance has the `enable_force_push` field, it must be false. The read-back rule must be for the branch itself. An existing rule that is not compliant is reported and is not modified. Another rule whose name is a glob (`*`, `?`, `[`) may also match the branch. Which rule wins is not checked (UNCONFIRMED), so such a rule is printed and the exit is 6.

### Forgejo (Codeberg): force-push blocking is UNCONFIRMED

This concerns a Forgejo instance, such as a Codeberg target that a consuming project adds; the Constitution itself has no Codeberg mirror. Forgejo's branch-protection API (Codeberg runs Forgejo) has no `enable_force_push` field, so a read-back cannot show that force-push is blocked. The script prints UNCONFIRMED and exits 6. The read-back still proves the rule exists with the fields the instance does expose.

### How protection is verified (no force-push leg)

The protection is never tested by force-pushing to a branch, not even to a scratch repository: §11.4.113 forbids force-push of any kind. The evidence is:

1. the read-back of the protection fields described above, and
2. the next ordinary fast-forward push (§11.4.288), which must still be accepted on every upstream.

What this leaves open is stated as it is: on a Forgejo instance without the field (for example Codeberg, for a consuming project), nothing reads back that force-push is refused.

## Actions inventory and disable

```bash
bash scripts/security/github_actions_inventory_disable.sh list --org HelixDevelopment --org vasic-digital
bash scripts/security/github_actions_inventory_disable.sh plan \
  --repos-file scripts/security/actions_disable_allowlist.txt   # prints the confirm token
GH_ACTIONS_APPLY=yes bash scripts/security/github_actions_inventory_disable.sh apply \
  --repos-file scripts/security/actions_disable_allowlist.txt --apply-confirm <token>
```

- `list` prints one TSV row per repository. The Pages column comes from `GET /repos/{r}/pages` (`build_type`, or `-` on 404), so Pages deployed by a custom workflow is detected too. A repository that serves Pages is `excluded-pages` unless `--include-pages` is given.
- A row whose data could not be read shows `ERR`. Any `ERR` row makes the exit 1, and it refuses apply, because an unreadable repository might belong to the selection.
- The confirm token is the first 12 hex characters of the sha256 of the built-in allowlist, sorted in C collation, one repository per line. `plan --repos-file scripts/security/actions_disable_allowlist.txt` prints it. A `--repos-file` that is not the allowlist gets no token: `plan` says apply would be refused and exits 1, and `apply` exits 3.
- With no mode the script runs `list`, which never writes.
- The workflows of a repository are read as one page of 100. When the answer says there are more (`total_count` larger than the list), the row is `ERR`.
- Sorting and comparing use C collation. Under `en_US.UTF-8`, `comm` reported the sorted mixed-case allowlist as "not in sorted order" (found while testing round 2), so the script exports `LC_ALL=C`.
- Apply refuses (exit 3) when the live selection differs from the file. It then prints `SCOPE DIFF` lines. Repositories that are already disabled count as done.
- Every PUT is read back and must show `enabled=false`.

**UNCONFIRMED:** whether disabling Actions also stops Dependabot updates for `HelixDevelopment/terminator`. This has not been checked.

## History secret scan

```bash
SCRATCH=/abs/scratch/dir OUT=/abs/scratch/dir/report.tsv \
  bash scripts/security/history_secret_scan.sh <url1> [<url2> ...]
SCRATCH=/abs/scratch/dir bash scripts/security/history_secret_scan.sh --keys-file ~/api_keys.sh <url>
SCRATCH=/abs/scratch/dir bash scripts/security/history_secret_scan.sh --keys-file ~/api_keys.sh --exact-only <url>
```

- All remotes are fetched into one bare mirror.
- Five control needles are planted inside that same mirror, under `refs/fetched/needle/*`, so they go through the same path, options and refs as the real history:
  - **pos:** a fabricated token added in one commit and deleted in the next. It must be found.
  - **merge:** a fabricated token that exists only in a merge commit's diff. It must be found, which proves the `-m` option is really applied.
  - **neg:** a plain file. It must not be found.
  - **attr:** a fabricated token in a path that the mirror's own `info/attributes` marks `-diff`. It must be found, which proves `--text` is really applied.
  - **textconv:** a fabricated token in a path whose diff driver has a `textconv` that prints nothing. It must be found, which proves `--no-textconv` is really applied.
- One gitleaks run covers everything: `--redact --log-opts="--all -m --text --no-textconv"`. Only exit 0 or 1 with a consistent JSON report is accepted; anything else is SCANNER-ERROR (exit 6). A failed needle is BLIND (exit 3).
- Findings go to `$OUT` as a value-free TSV.
- `--keys-file` really performs an exact-match pass over every blob. The values travel on a pipe, never in argv. The output is `$OUT.keys.tsv`, with variable names and blob counts only. A present control and an absent control guard this pass too. Values shorter than 12 characters and placeholder values are not searched; a note names them and counts them (names only).
- **Known limit:** a value shorter than 12 characters is never searched (too many chance matches). The note `not searched: N shorter than 12 characters (NAME,...)` is printed on every run with `--keys-file`, also when N is 0, so the skip is never silent. Check such values by another means.
- The exact-match pass gives the blob ids to `git cat-file --batch` from a file in the work directory. Before 2026-11-16 it wrote all ids into a pipe before it read any answer; once both pipes filled the run hung (deadlock, CON-423; evidence in `docs/qa/secscan_deadlock_2026_11_16/`). The blob count at which that happened is **not a fixed number: it depends on the host's pipe buffer size and on the length of the ids and replies**. Measured on the host that produced the evidence (2026-12-06): `F_GETPIPE_SZ` = 65536 bytes and one id line is 41 bytes (40 hex + LF), so the id pipe alone holds about 65536/41 ≈ 1598 ids, and the reply pipe, whose replies are larger, fills sooner; a host with a different pipe size or a different id length has a different point. The evidence run set `HSS_DL_TIMEOUT=60` and reported "a few thousand blobs" as an order of magnitude, not as a threshold. Every reply is now checked against the requested id; a missing or wrong reply is exit 7.
- `--exact-only` (needs `--keys-file`) runs only the exact-match pass: gitleaks is not run and not needed, and only the exact-match controls guard the result.
- **Replace refs (CON-425).** A `refs/replace/<id>` entry makes git tools show another object in place of `<id>`, and `git clone --mirror` copies these refs. Before 2026-11-16 a secret blob replaced by a clean blob (or by a tree), or a secret commit replaced by a clean commit, was hidden from both the exact-match pass and the scanner. The script now exports `GIT_NO_REPLACE_OBJECTS=1` right after the git-env scrub, so every git call it makes, and the scanner's own git (which inherits the environment), reads the stored objects. On git 2.53.0 this setting also wins over a `core.useReplaceRefs=true` setting. Replace refs of every other remote are fetched into `refs/fetched/r<n>/replace/*`. Every replace ref is listed in `$OUT.replace.tsv` (ref, object id, type; ids only), the count is printed as `replace refs: N`, and any replace ref makes the exit 1: classify it by hand. Whether the real gitleaks binary runs `git` with the inherited environment is UNCONFIRMED (no run with the real binary yet); the tests use the fake scanner, which does.
- **Git attributes (CON-453, CON-438 class).** `git log -p` honours diff attributes: a path marked `-diff` or `binary` is printed as `Binary files differ`, and a `textconv` driver can print nothing, so gitleaks never sees the added lines and exits 0 with no leaks. Measured with gitleaks 8.30.1 and git 2.53.0 for the caller's `core.attributesFile`, `$XDG_CONFIG_HOME/git/attributes` and `GIT_ATTR_SOURCE`. `--text` makes git print every change as text whatever any attribute source says, and `--no-textconv` turns every textconv off. A bare mirror does not read a committed `.gitattributes`, and `git clone --mirror` copies neither `info/attributes` nor `info/grafts`, so those shapes do not reach this script (measured). It does copy shallow state: a mirror that is shallow (a remote is a shallow clone) is refused as BLIND (exit 3), because the history behind it cannot be scanned. Evidence: `docs/qa/gitleaks_attributes_2026_11_16/`.
- **Caller git config (CON-438).** The script scrubbed the caller's repository-locating git variables but left the caller's CONFIG sources in force, and a config can move the scan to another repository: with `[url "file://<decoy>"] insteadOf = file://<real>` in `GIT_CONFIG_GLOBAL`, `GIT_CONFIG_SYSTEM`, `GIT_CONFIG_PARAMETERS` or `GIT_CONFIG_COUNT`/`GIT_CONFIG_KEY_n`/`GIT_CONFIG_VALUE_n`, the clone read the decoy and the run reported a CLEAN verdict (exit 0, the value counted 0 times) about a repository it had never been asked about (measured, git 2.53.0). `GIT_ATTR_SOURCE` was passed on to the scanner's `git log -p` as well. The script now clears `GIT_CONFIG_PARAMETERS`, `GIT_ATTR_SOURCE`, every `GIT_CONFIG_KEY_n`/`GIT_CONFIG_VALUE_n` and `GIT_CONFIG_COUNT`, and exports `GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1`, so no caller config source reaches any git call and every process the script starts inherits the neutralised environment. A URL that only resolves through the caller's own `url.*.insteadOf` now fails loudly (exit 7) instead of being silently rewritten. Tests: `tests/security/test_history_secret_scan_caller_config.sh` (one case per config source, each with a decoy repository as its negative control).
- **Ref collision between remotes (CON-436).** `git clone --mirror` copies remote #1's refs verbatim, so remote #1 can already hold a ref inside the namespace the script fetches remote #2 into (`refs/fetched/r1/...`). The fetch is forced, so remote #2's branch of the same name overwrote it, and a commit reachable only from the overwritten ref was never scanned: measured `findings=0` with exit 0 (a clean verdict) while a token sat in that commit, with every control needle found and the same remote #1 alone giving exit 1. The script now refuses (exit 7, naming the held ref and the remote that would overwrite it) when the target namespace is already occupied, and refuses the same way when the mirror already holds a ref under the needle namespace `refs/fetched/needle/`. Test: `tests/security/test_history_secret_scan_ref_collision.sh`.
- **Shallow source (CON-437).** A remote that is itself a shallow clone makes the mirror shallow, and `git log --all` stops at the shallow commits, so history before the graft is never scanned while the needles (fresh root commits) are still found: before the refusal existed the verdict was a silent CLEAN for a history the scan could not see. A shallow mirror is BLIND (exit 3) with the reason named. Test: `tests/security/test_history_secret_scan_shallow.sh`, whose paired mutant removes the refusal and proves the silent clean verdict returns.
- The scanner's own console output (file paths, commits, rule ids) is written to a file inside the work directory, never to the script's stdout or stderr.
- Credential-carrying URLs are refused for every scheme, not only http(s): `scheme://user:password@host`.
- Nothing is downloaded at run time. Without a pre-installed gitleaks the exit is 4.

## Credentials

- Tokens are read by variable name, inside a subshell, from the keys file (default `~/api_keys.sh`). A keys file that group or others can read is refused.
- Tokens reach `curl` on stdin (`curl -K -`), never in argv, a URL, a file or a log. Xtrace is switched off around them.
- For GitHub, the scripts use the `gh` keyring token, read with `gh auth token --hostname github.com`. The Actions script calls `gh api --hostname github.com`. Both unset `GITHUB_TOKEN`, `GH_TOKEN`, `GH_HOST`, `GH_ENTERPRISE_TOKEN` and `GITHUB_ENTERPRISE_TOKEN` for the `gh` call, so a `GH_HOST` setting cannot point the token at another host.

## Tests

| Test | Cases | Tier |
| --- | --- | --- |
| `tests/security/test_forge_branch_protect.sh` | 168 | normal (loopback fixtures `tests/security/fixtures/forge_fixture.py`, two instances) |
| `tests/security/test_github_actions_inventory_disable.sh` | 44 | normal (fake `gh`) |
| `tests/security/test_history_secret_scan.sh` | 45 | normal (fake gitleaks, real git) |
| `tests/security/test_history_secret_scan_deadlock.sh` | 19 | normal (8000-blob repository, each run bounded by `timeout`) |
| `tests/security/test_history_secret_scan_deadlock_mutations.sh` | 16 mutants | normal (about 2 minutes) |
| `tests/security/test_history_secret_scan_replace.sh` | 17 | normal (replace-ref fixtures, fake gitleaks, real git) |
| `tests/security/test_history_secret_scan_replace_mutations.sh` | 14 mutants | normal (about 1 minute) |
| `tests/security/test_history_secret_scan_caller_config.sh` | 9 | normal (fake values, no scanner needed) |
| `tests/security/test_history_secret_scan_shallow.sh` | 7 | normal (shallow clone fixture, no scanner needed) |
| `tests/security/test_history_secret_scan_ref_collision.sh` | 9 | normal (colliding-ref fixtures, fake gitleaks, real git) |
| `tests/security/test_security_scripts_mutations.sh` | 119 mutants | heavy (each mutant must make its test fail) |
| `tests/security/test_history_read_time_hiding.sh` | 33 with the fake scanners, 27 with the real gitleaks (`GLRS_GITLEAKS=`) | normal (attribute, textconv, graft, shallow and merge fixtures; covers `gitleaks_run_scan.sh` too) |
| `tests/security/test_history_read_time_hiding_mutations.sh` | 24 mutants (15 with the real gitleaks; the other 9 need a deliberately broken scanner) | heavy |

All tests use fake tokens and loopback endpoints only. No test writes to a real forge. They are hermetic gate-logic tests (§11.4.289(C)(2)): they prove that the scripts decide correctly, not that a real forge accepted a rule.

Evidence from the first run of 2026-11-12 (round 1), all in `docs/qa/security_scripts_2026_11_12/` with a `SHA256SUMS` file:

- **RED against the old scripts:** forge 16/57, actions 13/33, history 12/35 passed.
- **GREEN:** 57/57, 33/33 and 35/35, three identical runs each.
- **Mutation, final run:** 49 of 49 mutants killed.
- **Mutation, first and second runs:** these left 6 and then 2 survivors. Each survivor led to a new test, recorded in `mutants_run1.txt` and `mutants_run2.txt`.
- **shellcheck:** `-S warning` reports nothing.

Round 2 (fixes after the independent review of round 1), evidence in `docs/qa/security_scripts_2026_11_12/round2/` with its own `SHA256SUMS` file:

- **RED, the new tests against the round-1 scripts:** forge 66/83, actions 24/40, history 40/42 passed.
- **GREEN:** 83/83, 40/40 and 42/42, one run each.
- **Mutation:** 79 of 79 mutants killed (the 49 of round 1 and 30 new ones). Three mutations are left out of the table as equivalent, with the reason in the test header: removing the per-request host-binding check (the start-up check already refuses), a self-referential confirm token (the token no longer depends on the file passed), and removing `LC_ALL=C` (the result depends on the locale of the machine running the test). Round 3 corrects the last claim: that mutant is not equivalent; see below.
- **shellcheck 0.11.0:** `-S warning -x` reports nothing.

Round 3 (fixes after the independent review of round 2, which found that the tests did not hold the round-2 fixes), evidence in `docs/qa/security_scripts_2026_11_12/round3/` with its own `SHA256SUMS` file:

- **New tests:** token-to-host binding for four token variables (prefix host, suffix host, user info, ports `8443`, `0443`, `80`, plain `http`, and the accepted golden-FALSE forms); apply targets that change only the owner, the repository, the token variable or the provider (exit 3, no request); exit order with two targets in both orders (4/7, 1/7, 6/7, 4/1, 6/1); a hostile `.curlrc` with a control needle that shows plain curl reads it; a 302 redirect to a second listener on another port; the six proxy variables in the loopback test mode; `gh` called with `--hostname github.com` while `GH_HOST` and the enterprise tokens are set; Gitea glob rules with `?` and `[`; the exact-match negative control of the history scan; keys files with mode 0640 and 0604; one plan and one apply case under `LC_ALL=en_US.UTF-8`.
- **RED, the new tests against the round-2 scripts:** forge 148/168, actions 42/44, history 45/45 passed. The history scanner already refused a group-readable keys file and already had the negative control; its new tests are there to kill the reviewer's mutants Z3 and Z4.
- **GREEN:** 168/168, 44/44 and 45/45.
- **Mutation:** 119 rows. The 17 reviewer mutants of round 2 (X3, X6-X15, X17, X18, Y7, Z3, Z4, Z8) verbatim, the locale mutant Y4, and 22 new ones (R3*): 40 of 40 killed. The other 79 rows, re-run against the round-3 tree: 79 of 79 killed. Total 119 of 119 (`mutants.txt`).
- **Correction:** removing `LC_ALL=C` from the Actions script is not an equivalent mutant. With `LC_ALL=en_US.UTF-8` pinned in a test, the mutant fails (row Y4).
- **shellcheck:** `-S warning -x` reports nothing.
- Still UNCONFIRMED: force-push blocking on Forgejo (Codeberg, for consuming projects); how Gitea/Forgejo order a glob rule against an exact rule; the Dependabot effect for `terminator`; a live run with the real gitleaks binary. No apply has been run against a real forge, and there is no force-push leg.
