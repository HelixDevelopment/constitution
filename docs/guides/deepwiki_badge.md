# The "Ask DeepWiki" badge — consumer guide

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T16:18:40Z |
| Status | active |

## Table of contents

- [1. What the badge looks like](#1-what-the-badge-looks-like)
- [2. When it runs](#2-when-it-runs)
- [3. What is wired (the exact snippet, as landed)](#3-what-is-wired-the-exact-snippet-as-landed)
  - [3b. Registering the periodic run (systemd `--user`, the repo's existing pattern)](#3b-registering-the-periodic-run-systemd---user-the-repos-existing-pattern)
- [4. Declaring your identity (optional, and only sometimes needed)](#4-declaring-your-identity-optional-and-only-sometimes-needed)
- [5. Enable it, disable it, and its default](#5-enable-it-disable-it-and-its-default)
- [5b. What it writes, and how to remove the badge](#5b-what-it-writes-and-how-to-remove-the-badge)
- [6. How to verify](#6-how-to-verify)
- [7. Reading the verdicts](#7-reading-the-verdicts)
- [8. Honest limits](#8-honest-limits)
- [9. Related documents](#9-related-documents)
- [Last verified](#last-verified)

**Audience:** any project that incorporates the Helix Constitution and wants the badge, plus the people who wire
and operate it.

**What it is:** a README badge that links to your project's own DeepWiki page, added **only** when your
repository — or one of your declared upstreams — is genuinely indexed on DeepWiki, and added **idempotently**,
so repeated runs are byte-identical no-ops.

---

## 1. What the badge looks like

```markdown
[![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/<owner>/<repo>)
```

The **image** is served by `img.shields.io`; only the **link** points at DeepWiki.

That split is load-bearing, not cosmetic. `https://deepwiki.com/badge.svg` is **not an image endpoint** — measured
2026-12-04 it answers `HTTP 429` with `content-type: text/html` and a bot-protection page, so GitHub renders a
broken picture. That exact mistake broke this repository's own README once, which is why
`scripts/testing/verify_readme_badge_images.sh` exists and why `deepwiki.com` is deliberately **not** listed in
`config/badge_image_hosts.list`. The emitted badge always satisfies that verifier; changing the image host is a
reviewed data change, not something this feature does silently.

## 2. When it runs

Two triggers exist, and one of them is the operator's own scheduler.

1. **Every constitution pull — WIRED, in this repository.** `scripts/post_update_hook.sh` runs **STEP 5d**
   (`sync_deepwiki_badge`) on every pull, changed files or not, right after STEP 5c's upstream sync check. It sits
   **above** the "nothing to propagate" early return, so a consumer that never had the badge learns about it on its
   next pull. `run_step` isolates each step in a subshell, and the engine's `sync` exits `0` on every verdict, so the
   step cannot fail the hook — see §5 for the modes and §6 for the offline behaviour.
2. **Periodic maintenance — the operator's scheduler, extended deliberately.** This repository has **no central
   scheduler registry**: every recurring action ships its own systemd `--user` unit pair plus an installer or an
   `examples/` directory (`scripts/credscan/systemd/` + `install_timer.sh`; `scripts/jev/hooks/*.tmpl` +
   `install_report_timer.sh`; `scripts/sync/examples/helix-sync-upstreams.{service,timer}`). Inventing a "registry"
   nothing reads would be a bluff (§11.4.196(F)), so the badge sync is registered the way the repo already registers
   recurring work — a timer that calls the same idempotent command. Exact units and install lines are in §3b.

**Not wired: release preparation.** `scripts/release/release_all.sh` refreshes the *documentation* badge row
(`scripts/testing/update_readme_badges.sh`), which is a different badge; it does not run the DeepWiki sync, and this
guide does not claim it does. If you want the badge refreshed before a release, add one line beside the existing
badge step — and know that it is your edit, not shipped wiring:

```bash
bash "$CONST_DIR/scripts/deepwiki/deepwiki.sh" sync --root "$PROJECT_ROOT" || true   # optional, NOT shipped wired
```

## 3. What is wired (the exact snippet, as landed)

In `scripts/post_update_hook.sh`, the step is **defined** once and **invoked** once, on every pull:

```bash
# in main(), immediately after the 5c upstream sync check:
run_step check_upstream_sync      # 5c: every pull; read-only --check of the whole tree (CONSTITUTION_SYNC_CHECK)
run_step sync_deepwiki_badge      # 5d: every pull; README badge sync (DEEPWIKI_BADGE_SYNC, offline by default)
```

The function itself (abridged; the file carries the full documented version) does four things: it resolves the mode,
skips honestly when the engine is absent, runs the engine with only the flags that mode implies, and maps the verdict
to an INFO line — never to an `ERRORS` entry:

```bash
sync_deepwiki_badge() {
    header "STEP 5d: DeepWiki badge sync (scripts/deepwiki/deepwiki.sh sync)"
    local m="${DEEPWIKI_BADGE_SYNC:-offline}" engine="$CONST_DIR/scripts/deepwiki/deepwiki.sh"
    case "$m" in
        off) info "deepwiki badge: off (DEEPWIKI_BADGE_SYNC=off) — the engine was not run."; return 0 ;;
        offline|dry-run|apply) ;;
        *)   warn "DEEPWIKI_BADGE_SYNC='$m' is not offline|dry-run|apply|off — treating it as offline (no network, no write)."
             WARNINGS+=("deepwiki badge: unknown mode '$m' treated as offline"); m="offline" ;;
    esac
    [ -f "$engine" ] || { info "deepwiki badge: SKIP (this constitution revision has no scripts/deepwiki/deepwiki.sh) — nothing to run."; return 0; }
    local -a args=(sync --root "$PROJECT_ROOT")
    case "$m" in
        offline) args+=(--offline) ;;
        dry-run) args+=(--dry-run) ;;
    esac
    out="$(bash "$engine" "${args[@]}" 2>&1)" || rc=$?    # the engine exits 0 on every verdict
    ...                                                    # print the verdict line, then map it to INFO/WARN
    return 0                                               # ALWAYS 0: a third-party outage never fails a pull
}
```

`$CONST_DIR` is the hook's own resolved constitution checkout (not an ambient variable), and `$PROJECT_ROOT` is the
consumer project — the same two variables every other step uses, so there is nothing extra to configure.

### 3b. Registering the periodic run (systemd `--user`, the repo's existing pattern)

Write these two units to `~/.config/systemd/user/`, then enable the timer. Replace the two `<...>` paths with yours.

```ini
# ~/.config/systemd/user/deepwiki-badge.service
[Unit]
Description=DeepWiki badge sync for a project (post_update_hook STEP 5d engine, idempotent)

[Service]
Type=oneshot
WorkingDirectory=<project root>
Environment=DEEPWIKI_BADGE_SYNC=apply
ExecStart=/usr/bin/env bash <constitution checkout>/scripts/deepwiki/deepwiki.sh sync --root <project root>
# host safety (§12): a badge sync is a bounded HTTPS request; never let it take the machine
Nice=10
IOSchedulingClass=idle
MemoryMax=512M
```

```ini
# ~/.config/systemd/user/deepwiki-badge.timer
[Unit]
Description=Daily DeepWiki badge sync

[Timer]
OnCalendar=daily
RandomizedDelaySec=1h
Persistent=true

[Install]
WantedBy=timers.target
```

```bash
systemctl --user daemon-reload
systemctl --user enable --now deepwiki-badge.timer
systemctl --user list-timers deepwiki-badge.timer   # verify it is scheduled
journalctl --user -u deepwiki-badge.service -n 20   # verify a run's verdict line
```

Weekly (`OnCalendar=weekly`) is a reasonable alternative: the command is a no-op when the badge is already correct,
so a frequent schedule costs one bounded HTTPS request and no file churn.

## 4. Declaring your identity (optional, and only sometimes needed)

The engine resolves candidates from data you already have, in this documented order:

1. `repo = owner/name` in `config/deepwiki_badge.conf` (highest priority)
2. the `origin` remote's **fetch** URL — your project's own identity
3. other remotes' fetch URLs (norm-sorted)
4. mirror `pushurl`s (norm-sorted)
5. `upstreams/*.sh` recipes with `UPSTREAMABLE_PRIMARY=1` (norm-sorted)
6. other enabled recipes (norm-sorted)
7. `extra_repos` from the config file, in declared order

Only `github.com` candidates are probed, because DeepWiki indexes GitHub. Every non-GitHub candidate is reported
with its host name rather than silently dropped.

**Usually nothing needs declaring.** On this repository the precedence is what makes the badge correct: the
recipes and mirrors resolve to `HelixDevelopment/HelixConstitution`, which DeepWiki reports as **not indexed**,
while the origin fetch identity `HelixDevelopment/constitution` **is** indexed. A recipes-only strategy would find
nothing and withhold a badge that is legitimately owed — which is exactly why tier 2 exists and ranks first among
remotes.

Declare a repository explicitly only when your project name and your DeepWiki name genuinely differ and neither
your remotes nor your recipes carry the indexed name. Copy
`scripts/deepwiki/deepwiki_badge.conf.example` to `config/deepwiki_badge.conf` and set `repo`.

## 5. Enable it, disable it, and its default

The hook step is gated by ONE variable, `DEEPWIKI_BADGE_SYNC`, read from the environment of the pull (export it in
your shell, in the wrapper that runs the hook, or in the service unit above):

| Value | Network | Writes the README | When to use |
| --- | --- | --- | --- |
| `offline` (**default**) | **no** | no | the safe default: the step runs, reports an honest `SKIP`, and touches nothing |
| `dry-run` | yes (one probe) | no | check what would happen, including on a consumer you are not sure about |
| `apply` | yes | yes, and only after a verified positive | you want the badge maintained automatically |
| `off` | no | no | the step is skipped entirely; the engine is not even started |

**Why `offline` is the default, not `apply`.** A constitution pull must never make an unsolicited request to a
third-party service, and the badge is a write into your README — a reviewed document. This is the same default the
neighbouring network-touching step already uses (`CONSTITUTION_SYNC_CHECK=offline` in STEP 5c) and the same
non-destructive-first pattern as the label-sync steps (`LABEL_SYNC_AUTOWIRE` / `AGENT_LABEL_DEFS_AUTOWIRE`, both
dry-run by default). Enabling the badge is therefore one variable:

```bash
export DEEPWIKI_BADGE_SYNC=apply      # in your shell, or in the timer's Environment=
```

An **unknown** value is treated as `offline` with a WARNING — never as `apply`, so a typo can never start writing to
your documents.

Other ways to keep the badge out:

- **Skip the step:** `DEEPWIKI_BADGE_SYNC=off` (no engine run at all), or delete the `run_step sync_deepwiki_badge`
  line from `scripts/post_update_hook.sh` — but that is a local edit of a tracked file.
- **Per run, outside the hook:** `deepwiki.sh sync --root <project> --offline` reports
  `SKIP reason=feature_disabled_by_config` and touches no network.
- **Detection only, no write:** `deepwiki.sh detect <owner/repo>`; it writes nothing.

There is no flag that writes a badge without a verified positive. That is deliberate.

## 5b. What it writes, and how to remove the badge

It writes **exactly one line** into `<project>/README.md`, inserted directly under the H1 (or updating the link of
an existing badge row, never duplicating it):

```markdown
[![Ask DeepWiki](https://img.shields.io/badge/Ask-DeepWiki-6E4AFF)](https://deepwiki.com/<owner>/<repo>)
```

Line endings and a missing final newline are preserved; a mixed-line-ending README is refused rather than
normalised; nothing else in the file is touched.

**To remove the badge**, delete that one line from your README and keep the step `offline` (or `off`). Deleting the
line while the step runs in `apply` mode is not a removal — the next run re-adds it after a verified positive. The
engine never removes an existing badge on its own: an outage or a negative verdict withholds a *new* badge and
leaves yours alone.

## 6. How to verify

```bash
# 1. the engine still decides correctly (62 hermetic cases, no network)
bash scripts/deepwiki/test_deepwiki.sh

# 2. those cases can actually FAIL (§1.1)
bash scripts/deepwiki/mutation_test_deepwiki.sh

# 3. the HOOK WIRING is real: STEP 5d writes on INDEXED, withholds on NOT_INDEXED, never fails on
#    CANNOT_DETERMINE, makes no network call in offline mode, and is a byte-identical no-op on a second run
#    (fixture consumer + loopback fakes; no real network)
bash tests/deepwiki/test_deepwiki_hook_wiring.sh

# 3b. those wiring assertions can actually FAIL (§1.1: removing the step, dropping --offline, or making the
#     step fail on CANNOT-DETERMINE must each turn the suite RED)
bash tests/deepwiki/mutation_test_deepwiki_hook_wiring.sh

# 3c. your badge image is renderable (the repository's own rule)
bash scripts/testing/verify_readme_badge_images.sh --offline

# 4. what the engine thinks your identity is, in probe order, with no network call
bash scripts/deepwiki/deepwiki.sh candidates --root .

# 5. resolve and plan, write nothing
bash scripts/deepwiki/deepwiki.sh sync --root . --dry-run

# 6. a LIVE probe of one repository (the only step that proves the real index)
bash scripts/deepwiki/deepwiki.sh detect <owner/repo>
```

Step 6 is the only one that proves anything about the real DeepWiki index. Steps 1–5 prove the engine's own
logic. Conflating them is the §11.4.289 substitution this feature refuses to make: a green suite is not evidence
that a repository is indexed.

A healthy run on an already-correct README looks like:

```text
DEEPWIKI_SYNC verdict=PASS repo=<owner>/<repo> url=https://deepwiki.com/<owner>/<repo> badge="[...](...)" action=noop source=remote:origin:url readme=README.md probes=1
```

`action=noop` means the README was not rewritten at all.

## 7. Reading the verdicts

| Verdict | Meaning | What you do |
| --- | --- | --- |
| `PASS` | a verified indexed identity was found and the README is now correct (or already was) | nothing |
| `SKIP reason=topology_unsupported` | no candidate is indexed, or no candidate is on GitHub | nothing; the badge is withheld honestly |
| `SKIP reason=feature_disabled_by_config` | `--offline`, README missing/unparseable/read-only, or a symlink escaping the repo | nothing; the message names the cause |
| `SKIP reason=network_unreachable_external` | the service could not be reached | nothing; an existing badge is never removed |
| `CANNOT-DETERMINE` | transport/protocol problem, or a **blind control needle** | investigate if it persists; never treat as "not indexed" |
| `DEFERRED reason=concurrent-run` | another run holds this project's lock | nothing; the other run produced the verdict |
| `DRY-RUN` | resolved and planned, wrote nothing | nothing |

`CANNOT-DETERMINE` is the one verdict worth watching: it means the instrument, not your repository, is the
problem. A persistent value deserves an issue; a single occurrence during a network blip does not.

## 8. Honest limits

- **The negative discriminator is prose only.** INDEXED-vs-anything is structural and solid. "Repository not
  found"-vs-"malformed identifier" is distinguished **only** by text from the remote service. An unrecognised
  wording therefore yields `CANNOT-DETERMINE`, never a negative — the badge is withheld, never wrongly removed.
- **"Repository not found" is ambiguous.** Measured 2026-12-04, DeepWiki returns it for a fabricated name, for an
  existing-but-unindexed name, and for a misspelling alike. Whether a given miss means "not indexed", "not
  visible to DeepWiki" or "wrong casing" is **UNCONFIRMED**. The engine records the verbatim message as evidence
  and never asserts which it was. For the badge the three all mean "withhold", so the feature is safe; a typo is
  simply indistinguishable from a genuine absence.
- **Case sensitivity is UNCONFIRMED.** `HelixDevelopment/constitution` succeeded while
  `HelixDevelopment/HelixConstitution` failed, both sent exactly as spelled. The engine therefore preserves the
  case from your declared URL rather than down-casing it.
- **Rate limits are unknown.** Twelve rapid calls all returned 200 and no `Retry-After` ever appeared; the
  threshold is above what was probed. The engine bounds itself with `--max-probes` (default 5) and a timeout, and
  never retries a 200 into a different verdict.
- **`insteadOf` and `include.path` are not modelled.** Remotes are read from `.git/config` directly (so the
  feature needs no git binary and stays hermetically testable); git's URL rewriting and config includes are not
  applied. This can only add a candidate, never turn an indexed identity into a negative.
- **There is no closed §11.4.69 reason code for "exists but not indexed."** Rather than mint one — which would
  make every consumer's `ab_skip_with_reason` reject it until migrated — the engine reuses
  `topology_unsupported` and puts the verbatim evidence in `detail`. That gap is recorded here rather than papered
  over.

## 9. Related documents

- `docs/scripts/deepwiki.md` — the shell CLI.
- `docs/scripts/deepwiki_py.md` — the engine, the measured detection contract, and the exit-code tables.
- `docs/scripts/test_deepwiki.md` — the 62-case hermetic suite.
- `docs/scripts/mutation_test_deepwiki.md` — the eleven paired mutations.
- `docs/scripts/post_update_hook.md` — the pull hook, section by section (STEP 5d wires the badge).
- `docs/scripts/test_deepwiki_hook_wiring.md` — the 8 wiring cases (STEP 5d, end to end, with fakes).
- `docs/scripts/mutation_test_deepwiki_hook_wiring.md` — the 3 paired mutations that prove the wiring is
  load-bearing.
- `scripts/deepwiki/deepwiki_badge.conf.example` — the optional consumer DATA template.

## Last verified

Engine (measured 2026-12-05): suite `PASS 62/62`; mutations `PASS 11/11`; live `detect
HelixDevelopment/constitution` → `INDEXED exit=0`; live `detect HelixDevelopment/HelixConstitution` →
`NOT_INDEXED exit=1`; live `sync --root . --dry-run` → `verdict=PASS action=noop probes=1` with the README
byte-identical.

Wiring (measured 2026-12-04, this repository, loopback fakes only — no real network): `test_deepwiki_hook_wiring.sh`
→ `PASS 8/8` (indexed writes · not-indexed withholds · cannot-determine does not fail the hook · offline makes zero
connections while the dry-run control needle reaches the same listener · second run byte-identical `action=noop` ·
`off` runs nothing · engine-absent SKIP · non-git root `CANNOT-DETERMINE`) and `mutation_test_deepwiki_hook_wiring.sh`
→ `3/3 mutants killed, control green`. The step's DEFAULT (`offline`) is what a pull does unless a consumer opts in
with `DEEPWIKI_BADGE_SYNC=apply`; no live DeepWiki request was made by either test.
