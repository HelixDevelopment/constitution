# llm-alias-health Guide — task by task

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:26:44Z |
| Status | active |
| Status summary | The jobs people actually do with the alias health engine: build it, write a config, run one sweep, read the ranking, feed a ruler, and debug the three failure shapes (config error, `unknown`, stale snapshot). |
| Authority | The Go source governs; this guide is organised by task. Read [the manual](../manuals/llm_alias_health_manual.md) once for the model, then work from here. |
| Scope | Universal (§11.4.17). Every alias, path and credential variable name below is example DATA; the real values belong to the consumer. |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [Task 1 — Build the binary](#task-1-build-the-binary)
- [Task 2 — Write a config for your aliases](#task-2-write-a-config-for-your-aliases)
- [Task 3 — Run one sweep and read the result](#task-3-run-one-sweep-and-read-the-result)
- [Task 4 — Read the ranking as a dispatch order](#task-4-read-the-ranking-as-a-dispatch-order)
- [Task 5 — Find the alias a worker should use right now](#task-5-find-the-alias-a-worker-should-use-right-now)
- [Task 6 — Diagnose a config error](#task-6-diagnose-a-config-error)
- [Task 7 — Diagnose every alias being `unknown`](#task-7-diagnose-every-alias-being-unknown)
- [Task 8 — Wire it into a recurring sweep](#task-8-wire-it-into-a-recurring-sweep)
- [Task 9 — Report health without overclaiming](#task-9-report-health-without-overclaiming)


Related: [alias health manual](../manuals/llm_alias_health_manual.md) · [alias health FAQ](../faq/llm_alias_health_faq.md) · [multitrack guide](multitrack_guide.md)

## Contents

- [Task 1 — Build the binary](#task-1--build-the-binary)
- [Task 2 — Write a config for your aliases](#task-2--write-a-config-for-your-aliases)
- [Task 3 — Run one sweep and read the result](#task-3--run-one-sweep-and-read-the-result)
- [Task 4 — Read the ranking as a dispatch order](#task-4--read-the-ranking-as-a-dispatch-order)
- [Task 5 — Find the alias a worker should use right now](#task-5--find-the-alias-a-worker-should-use-right-now)
- [Task 6 — Diagnose a config error](#task-6--diagnose-a-config-error)
- [Task 7 — Diagnose every alias being `unknown`](#task-7--diagnose-every-alias-being-unknown)
- [Task 8 — Wire it into a recurring sweep](#task-8--wire-it-into-a-recurring-sweep)
- [Task 9 — Report health without overclaiming](#task-9--report-health-without-overclaiming)

---

## Task 1 — Build the binary

There is no install script and no release artefact: it is a Go command in this submodule.

```bash
cd submodules/constitution/scripts/llm-alias-health
go build -o bin/llm-alias-health ./cmd/llm-alias-health
./bin/llm-alias-health -h
```

`-h` prints the four flags and exits; the set uses `flag.ContinueOnError`, so a typo prints usage and
exits `2` rather than panicking. Keep the built binary out of the repository — `scripts/llm-alias-health/`
has its own `.gitignore` for exactly that.

Before using it in anger, run the hermetic suite:

```bash
go test -p 2 ./...
```

That suite includes a full-sweep end-to-end run against the stub bridge in `testdata/stubbridge`, so
a green run is evidence the engine's own contract holds. It says nothing about any provider.

## Task 2 — Write a config for your aliases

Start from the three alias shapes, because the required keys differ by kind:

```yaml
llmsverifier_bin: /opt/llmsverifier/bin/claude-alias-probe
timeout_seconds: 60
sentinel_prefix: "LLM_ALIAS_HEALTH_"

aliases:
  # a native Claude account: needs its own config dir
  - alias: claude1
    kind: native
    config_dir: /home/operator/.claude-claude1
    model: claude-opus-4-8

  # a provider reached through a local router: needs a base_url
  - alias: zai-glm-router
    kind: provider-router
    base_url: http://127.0.0.1:3456

  # a provider's own endpoint: needs base_url AND the NAME of a token env var
  - alias: some-provider
    kind: provider-native
    base_url: https://api.example.com
    auth_token_env: SOME_PROVIDER_TOKEN
```

Three things to get right, in order of how often they are got wrong:

1. **`auth_token_env` is a variable NAME, not a token.** Write `SOME_PROVIDER_TOKEN`, never the
   secret. §11.4.10 forbids the secret being in this file, and the engine passes the name through to
   the bridge, which reads the value itself.
2. **`llmsverifier_bin` is an absolute path to a real executable.** The engine execs it directly; it
   does not search `PATH` for it.
3. **Aliases must be unique.** A duplicate is a config error naming both the alias and the index.

Validate before your first real run — a config error costs nothing, a half-valid sweep costs a
confusing afternoon:

```bash
./bin/llm-alias-health -config health_config.yaml -evidence-dir /tmp/hh-evidence
echo "exit: $?"
```

Exit `0` with a `health.json` means the config parsed. Exit `2` means it did not, and the message
names the exact key and alias — see [task 6](#task-6--diagnose-a-config-error).

## Task 3 — Run one sweep and read the result

```bash
./bin/llm-alias-health \
  -config health_config.yaml \
  -health-out qa-results/alias_health/health.json \
  -events-out qa-results/alias_health/events.jsonl \
  -evidence-dir qa-results/alias_health/evidence
```

Then read the snapshot, not the exit code:

```bash
jq -r '.aliases[] | "\(.alias)\t\(.kind)\t\(.status)\t\(.latency_ms)ms"' \
  qa-results/alias_health/health.json
```

A healthy sweep looks like this:

```text
claude1             native            ok               812ms
claude2             native            rate_limited    41ms
zai-glm-router      provider-router   ok               2330ms
some-provider       provider-native   unknown          0ms
```

Read it as four independent facts, not a score:

- `claude1` is usable now;
- `claude2` is limited — and `rate_limited` is a *real captured signal*, so a ruler may rely on it;
- `zai-glm-router` is usable but slower;
- `some-provider` produced nothing at all — the probe could not determine anything, which is not the
  same as unhealthy and not the same as healthy.

Exit code was `0` in all four cases. That is correct: a per-alias failure is data, not a command
failure, so the report still covers every other alias.

## Task 4 — Read the ranking as a dispatch order

The array in `health.json` is already sorted. The comparator, in order:

1. state — `ok` before `rate_limited` before `quota_exceeded` before `failed` before `unknown`;
2. kind — `native` before `provider-native` before `provider-router`;
3. alias name, alphabetically.

So "first alias with status `ok`" is a legitimate dispatch choice:

```bash
jq -r '.aliases[] | select(.status=="ok") | .alias' qa-results/alias_health/health.json | head -1
```

That one line is the §11.4.196(A) native-alias-first rule in practice: a native alias that is `ok`
sorts above every provider, regardless of config order. Do not re-sort the array yourself unless you
have a reason you can state — the ordering is the mechanism, and an ad-hoc re-sort silently
overrides the priority rule.

## Task 5 — Find the alias a worker should use right now

Two different questions, and they need different reads:

| Question | Read |
| --- | --- |
| "Which alias should this *new* dispatch use?" | The first `ok` entry, per [task 4](#task-4--read-the-ranking-as-a-dispatch-order) |
| "Is the alias this worker already holds still usable?" | That alias's entry by name, whatever its rank |

```bash
# is the alias I am already bound to still ok?
jq -r '.aliases[] | select(.alias=="claude2") | .status' qa-results/alias_health/health.json
```

A `rate_limited` or `quota_exceeded` result here is a rebind trigger; an `unknown` result is not a
rebind trigger on its own, because the probe may simply have failed to run. §11.4.196(C) requires
rebinding *upward* when a higher-priority alias recovers, and §11.4.196(B) requires a real signal
before treating an alias as unusable — `unknown` is not one.

## Task 6 — Diagnose a config error

Exit `2` plus a message naming a key. Map the message to the fix:

| Message | Fix |
| --- | --- |
| `config: llmsverifier_bin is required` | add the bridge path |
| `config: aliases must be non-empty` | add at least one alias |
| `config: aliases[i].alias is required` | give that entry a name |
| `config: duplicate alias "x" at aliases[i]` | rename one of them |
| `... invalid kind "k" (must be native\|provider-native\|provider-router)` | one of the three exact strings, lower-case, hyphenated |
| `... kind=native requires config_dir` | add `config_dir` |
| `... kind=provider-native requires base_url` | add `base_url` |
| `... kind=provider-native requires auth_token_env` | add the env var NAME |
| `... kind=provider-router requires base_url` | add `base_url` |

Two that are not config-file problems but present like one:

- `config error: -config is required` / `config error: -evidence-dir is required` — the two mandatory
  flags were not passed. Neither has a default.
- `config error: cannot create -evidence-dir "<path>": <reason>` — the directory is not creatable
  (permissions, or a file in the way). Nothing was probed.

`parse config yaml: <err>` means the YAML itself did not parse — usually a tab used for indentation
or an unquoted value containing a colon.

## Task 7 — Diagnose every alias being `unknown`

`unknown` has one meaning: the engine could not turn the bridge's answer into a verdict. In order of
how common each cause is:

1. **The bridge path is wrong.** Check `llmsverifier_bin` points at an executable file that runs.
   `test -x "$(yq '.llmsverifier_bin' health_config.yaml)" && echo executable` is enough.
2. **The bridge is not answering within the timeout.** Each per-alias evidence file carries an
   `exec_error` string. Read them rather than guessing:

   ```bash
   jq -r '.alias + ": " + (.exec_error // "no exec_error")' qa-results/alias_health/evidence/*.json
   ```

3. **The bridge's JSON shape drifted.** The engine mirrors the bridge's report struct by hand (a
   deliberate consequence of exec-decoupling). If the bridge renamed a field, the engine sees an
   unparseable payload and reports `unknown` for every alias — the honest degradation, and the reason
   the mutation test exists. Compare a raw bridge run with the shape in
   [manual §9](../manuals/llm_alias_health_manual.md#9-the-bridge-protocol).
4. **The bridge reported a verdict outside the closed set.** Anything that is not `ok`,
   `rate_limited`, `quota_exceeded` or `failed` becomes `unknown`. A bridge inventing `error` or
   `timeout` as a verdict lands here.

Do not "fix" `unknown` by treating it as `ok`. That converts an honest instrument failure into a
bluff, and it is precisely the conflation the source comment forbids.

## Task 8 — Wire it into a recurring sweep

The engine is a one-shot command; scheduling is a consumer decision. Two shapes that work:

```bash
# in a loop, with the snapshot replaced atomically each pass
while :; do
  /path/to/llm-alias-health -config health_config.yaml \
    -health-out health.json -events-out events.jsonl -evidence-dir ev
  sleep 120
done
```

A reader tails `health.json` safely because the write is temp-file-then-rename. Do **not** shard the
same `-health-out` across two concurrent sweeps expecting coordination — nothing in the engine
prevents it, and last writer wins.

Two practical notes:

- the event trail is append-only and never rotated; if you sweep every two minutes, add your own
  rotation or cap;
- if a sweep is a long-running process in a tracked multi-track setup, register it as a long-op so it
  is observable rather than inferred (§11.4.232).

## Task 9 — Report health without overclaiming

A health statement is only as strong as the evidence class behind it (§11.4.226). Match the sentence
to what actually ran.

Weak, and forbidden:

> All aliases healthy.

Defensible:

> `llm-alias-health` sweep at 2026-12-04T18:18:16Z with the hermetic stub bridge replaced by the real
> `claude-alias-probe` executable: `claude1` ok (812 ms), `claude2` rate_limited, `zai-glm-router` ok
> (2330 ms), `some-provider` unknown (`exec_error`: bridge exec failed). Exit 0 — evidence
> `qa-results/alias_health/`. One alias could not be determined; no claim is made about it.

The difference is that the second version says which class of run produced it, names the undetermined
alias explicitly, and does not let "exit 0" imply "everything fine".
