# CM-HOST-LIMITS-DERIVED — host-dependent limits must be derived, overridable or justified

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-09 |
| Last modified | 2026-12-15 (review r2: statement-scoped derivation) |
| Status | active (gate implemented; ratchet baseline seeded) |

## What it checks

Every host-dependent number in tracked code — memory and disk floors, heap sizes, job counts,
thread reserves, load/PSI thresholds, timeouts, sleeps, retry counts, batch sizes — must be one of:

- **derived** from capacity measured at run time (`nproc`, `MemTotal`, `MemAvailable`, `RLIMIT_NPROC`,
  `df`, load), normally through `scripts/lib/host_capacity.sh`;
- **overridable** by an environment variable or flag (the value is consumer DATA, §11.4.35);
- **annotated** `host-limit: <derived|override|constant|test-fixture> <reason>` in a real comment on the line,
  or on a pure comment line directly above it; the reason must have at least two words. An annotation inside a
  string, or a trailing comment on the previous code line, does not count;
- or **listed in the ratchet baseline** `config/host_limits/baseline.tsv` (pre-existing debt that may only shrink).

The classifier works on the code part of the line with strings removed: a derivation token inside a string, or an
override such as `${x:-30}` elsewhere on the line, does not cover a different literal. An override counts only
when the literal itself lies inside the override expression. A derivation counts only when it is in the SAME
statement as the literal (statements split at `;`, `&&`, `||` and `|`), or when that statement uses a variable an
earlier statement of the same line assigned from a derivation (`n=$(nproc); JOBS=$((n / 2))`). A measured-capacity
token in another statement does not launder the literal (review r2 F-C; needles and fixture G19/G20 pin it).

The gate FAILs and names `path:line` when:

- a literal in code is none of the above (`NEW-LITERAL`);
- a baselined line occurs more often than its baseline count (the baseline is a multiset
  `path<TAB>kind<TAB>text<TAB>count`; a copy of a baselined line is new debt);
- a baseline row no longer matches the tree (`STALE`: the debt shrank, so the row must be removed);
- with a base ref, the baseline grew against the baseline at that ref (`GROWTH`): adding a literal and its baseline
  row in the same change fails. An older set-format baseline at the base ref is compared by key.

## Usage

```
bash scripts/gates/cm_host_limits_derived.sh [--root DIR] [--baseline FILE] [--base-ref REF | --no-base-ref]
```

The default base ref is `git merge-base HEAD main`. `--no-base-ref` disables only the growth check.

Exit codes: `0` PASS, `1` FAIL, `2` BLIND, `64` usage error. BLIND covers: a failed scanner self-test, an empty
corpus, the corpus control needle (`host-limit-control-needle`, in this gate's own file) not seen through the real
tracked-file walk, an unreadable tracked file, a missing or unreadable baseline (malformed row, duplicate key, not
UTF-8), an unreadable base-ref baseline, and any scanner crash. BLIND is never a pass. The gate believes the
scanner's exit code only together with the matching `VERDICT:` line; an exit code without it is BLIND.

Not scanned, and listed rather than counted as clean: lines past column 600 (`GAP truncated`), files over the size
cap (`GAP oversize`) and tracked symbolic links (`GAP symlink`).

The instrument is `scripts/host_limits/scan_host_literals.py`. It runs its own control needles
(14 positive, 3 negative, 2 comment) before every scan and refuses to report if any fails.

Runtime: about two minutes on the reference tree, so the gate is not in the §11.4.32 post-pull sweep; it is listed
in `config/constitution_rules_sweep_unregistered.tsv` as `too-slow-for-sweep`.

## Shared helper

`scripts/lib/host_capacity.sh` (POSIX sh) holds the formulas, each clamped:

| Quantity | Formula |
| --- | --- |
| memory ceiling | 60% of MemTotal (§12.6) |
| reserve cores | max(1, cores / 8) |
| thread reserve | min(max(1024, 64 × cores, 5% of RLIMIT_NPROC), RLIMIT_NPROC / 2) (§12.12) |
| jobs | min over cores-reserve, (MemAvailable ∧ ceiling) / per-job, (nproc limit − used − reserve) / threads-per-job; exit 3 (prints 1) when not even one job fits; `HELIX_JOBS` may exceed the CPU bound but never the memory or thread bound |
| timeout scale (×100) | clamp(max(100, 400/cores) × max(100, load×100/cores) / 100, 100, 1000); `HELIX_TIMEOUT_SCALE` (≥ 100) overrides, capped at 1000; scaled timeouts saturate instead of overflowing |
| disk floor | max(2 × expected write, min(5% of volume, 60 GiB), 1 GiB) |
| memory floor | capped at the ceiling (exit 3 when capped) |
| memory measures | total = min(MemTotal, cgroup `memory.max`/`memory.high` of every ancestor of this process's cgroup); available = min(MemAvailable, each cgroup's limit − current + inactive_file); cores = min(online CPUs, ceil(cgroup `cpu.max` quota / period)); a malformed cgroup file is an error, never a default |

Tests: `scripts/lib/test_host_capacity.sh` (weak 2 cores / 4 GiB, medium, strong 128 cores / 1 TiB,
tiny-ulimit profiles) and `scripts/lib/test_host_capacity_mutation.sh` (paired mutations).

## Paired test

`scripts/gates/cm_host_limits_derived_mutation_test.sh` builds fixture repositories and checks:
golden-FALSE (derived / override / annotated / comment-carrier lines PASS), golden-TRUE (a new
`timeout 30` FAILs and is named), baselined literal PASS, annotation without a reason FAIL, the round-2 bypass
witnesses (trailing comment token, `${x:-}` elsewhere on the line, annotation inside a string, one-word reason, a literal in a `*)` case arm), a different literal on a baselined path,
multiset copies, stale rows, growth against a base ref (with a control that the same tree passes without it),
BLIND on an empty corpus, an unreadable file, a missing control needle and an unreadable baseline, and usage 64;
then 17 scanner mutations, each of which must be killed, and a crashing-scanner stub that the gate must read as
BLIND.

## Honest boundary (§11.4.6)

The scanner is a regex census with a quote-aware line splitter, not a parser. It finds host-dependent numbers by
shape, so it has false positives (for example `*_LOADED=1` matched as load) and can miss a literal spelled in an
unusual way. It does not follow variables: a literal moved into a variable and used elsewhere is counted where it is
written. `derived` is decided per line. 383 tracked code files outside the scanned directories (mostly `docs/qa`)
are not scanned. The baseline records current debt; it does not claim every baselined line is wrong.
The full enumeration with a per-row class is `docs/host_limits/enumeration.tsv`.
