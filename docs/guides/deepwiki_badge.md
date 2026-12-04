# The "Ask DeepWiki" badge — consumer guide

**Revision:** 2
**Last modified:** 2026-12-04T16:05:56Z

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

Two triggers are wired in-repo, and one is necessarily external:

1. **Constitution setup and every constitution pull** — the badge step belongs in
   `scripts/post_update_hook.sh`, registered through `run_step` **above** the early "Nothing to propagate" return,
   so it runs on every pull and not only when something changed. `run_step` isolates each step in a subshell and
   records a non-zero exit as an ERROR while the next step still runs — which, together with `sync` exiting `0` on
   every verdict, is what guarantees the feature can never break a consumer.
2. **Release preparation** — the same command can be added beside the existing badge refresh in
   `scripts/release/release_all.sh`.
3. **Periodic maintenance** — there is no in-repo scheduler registry, and none is invented here (§11.4.196(F):
   a registry nothing reads is a bluff). Periodic execution is the operator's scheduler, cron or systemd timer
   calling the same idempotent command. Because the command is a no-op when the badge is already correct, a
   frequent schedule costs one bounded HTTPS request and no file churn.

## 3. Wiring it (the exact snippet)

Add to `scripts/post_update_hook.sh`, **above** the early return (next to `validate_hub_structure` /
`check_upstream_sync`), so it runs on every pull:

```bash
run_step sync_deepwiki_badge step_sync_deepwiki_badge
```

and define the step once, near the other step functions:

```bash
# "Ask DeepWiki" badge (§11.4.28/§11.4.177 — the engine lives in the constitution submodule and is invoked BY
# REFERENCE; the consumer supplies only data). Never fatal: the engine itself exits 0 on every verdict, and
# run_step isolates a failure anyway.
step_sync_deepwiki_badge() {
    local engine="$CONSTITUTION_ROOT/scripts/deepwiki/deepwiki.sh"
    [ -x "$engine" ] || engine="$CONSTITUTION_ROOT/scripts/deepwiki/deepwiki.sh"
    if [ ! -f "$engine" ]; then
        info "deepwiki badge: engine not present in this constitution revision — SKIP"
        return 0
    fi
    bash "$engine" sync --root "$PROJECT_ROOT" || true
}
```

For a release run, the one-liner is enough:

```bash
bash "$CONSTITUTION_ROOT/scripts/deepwiki/deepwiki.sh" sync --root "$PROJECT_ROOT" || true
```

Both call sites keep `|| true` and `run_step` deliberately: even though `sync` already exits `0` on every verdict,
belt-and-braces on the hook path is cheaper than a broken pull.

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

## 5. How to opt out

Any one of these, in order of bluntness:

- **Do not wire the step.** Nothing runs unless something calls it. There is no daemon.
- **Per run:** `deepwiki.sh sync --root <project> --offline` — reports
  `SKIP reason=feature_disabled_by_config` and touches no network.
- **Per project, permanently:** add a `repo =` value that does not exist, or simply keep the step out of your
  hook. A declared `repo` that is not `owner/repo` is refused loudly
  (`CANNOT-DETERMINE reason=invalid-identifier`) rather than guessed at.
- **Opt out of the badge while keeping the detection:** run `deepwiki.sh detect <owner/repo>` on its own; it
  writes nothing.

There is no flag that writes a badge without a verified positive. That is deliberate.

## 6. How to verify

```bash
# 1. the engine still decides correctly (62 hermetic cases, no network)
bash scripts/deepwiki/test_deepwiki.sh

# 2. those cases can actually FAIL (§1.1)
bash scripts/deepwiki/mutation_test_deepwiki.sh

# 3. your badge image is renderable (the repository's own rule)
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
- `scripts/deepwiki/deepwiki_badge.conf.example` — the optional consumer DATA template.

## Last verified

2026-12-05 — engine suite `PASS 62/62`; mutations `PASS 11/11`; live `detect HelixDevelopment/constitution` →
`INDEXED exit=0`; live `detect HelixDevelopment/HelixConstitution` → `NOT_INDEXED exit=1`; live
`sync --root . --dry-run` → `verdict=PASS action=noop probes=1` with the README byte-identical.
