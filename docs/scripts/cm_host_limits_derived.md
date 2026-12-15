# CM-HOST-LIMITS-DERIVED — host-dependent limits must be derived, overridable or justified

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-09 |
| Last modified | 2026-12-15 (review r6: call-shape derivation tokens, closed annotation set, trailing-comment literals, fail-closed base ref, BLIND on any unbelievable scanner result) |
| Status | active (gate implemented; ratchet baseline seeded) |

## What it checks

Every host-dependent number in tracked code — memory and disk floors, heap sizes, job counts,
thread reserves, load/PSI thresholds, timeouts, sleeps, retry counts, batch sizes — must be one of:

- **derived** from capacity measured at run time, normally through `scripts/lib/host_capacity.sh`. The scanner
  credits a derivation only as a whole token in a call shape, one of 18 case-sensitive alternatives
  (`DERIVED_ALTS`): the commands `nproc`, `getconf`, `ulimit -u` (a read, without a number) and `df` in command
  position; the calls `cpu_count( )`, `sched_getaffinity( )`, `sysconf( )`, `getrlimit( )`, `statvfs( )` /
  `disk_usage( )`, `getloadavg( )`, `psutil.*`, `runtime.NumCPU( )` / `os.cpus( )` / `os.totalmem( )` /
  `os.freemem( )` / `os.availableParallelism( )`; the paths `/proc/meminfo`, `/proc/self/limits`,
  `/proc/pressure/*` and the cgroup `cpu.max` / `memory.max` files; the `host_capacity.sh` helpers; and a capacity
  variable such as `$nproc` or `$mem_avail_kb`. A bare `RLIMIT_NPROC`, `setrlimit( )`, `ulimit -u N` with a number,
  or a longer word that only contains a token (`nproc_cache`, `memory.max_usage`) is not a derivation (review r6);
- **overridable** by an environment variable or flag (the value is consumer DATA, §11.4.35);
- **annotated** `host-limit: <derived|override|constant|test-fixture> <reason>` in a real comment on the line,
  or on a pure comment line directly above it; the class is a CLOSED, case-sensitive set and the class word must end
  there (`Constant` or `test-fixture-ish` do not count), and the reason must have at least two words. An annotation
  inside a string, a trailing comment on the previous code line, or a comment separated from the literal by a blank
  or code line does not count;
- or **listed in the ratchet baseline** `config/host_limits/baseline.tsv` (pre-existing debt that may only shrink).

An override is `${VAR:-N}`, `${VAR-N}`, `${VAR:=N}` or `${VAR=N}` with the literal inside (or the Python / C-like
forms `os.environ.get(.., N)`, `getenv`, an argparse default); `${VAR:+N}` substitutes N only when VAR is set, so it is
not an override (review r6 S-11). A literal whose number sits in the trailing comment of a code line is reported as
comment text, not as code (review r6 S-5).

The classifier works on the code part of the line. For shell-like files (everything except Python and the C-like
`.js .mjs .ts .go`) a tokenizer reads the line: single-quoted text is blanked; inside double quotes the plain text is
blanked and only the live expansions are kept (`$name`, `${...}`, `$(...)`, `$((...))`, backticks), so a derivation
token in plain string text (`echo "nproc is the tool"`) does not count; an override such as `${x:-30}` elsewhere on
the line does not cover a different literal either. An override counts only when the literal itself lies inside the
override expression. A derivation counts only when it is in the SAME statement as the literal, or when that
statement uses a variable an earlier statement of the same line assigned from a derivation
(`n=$(nproc); JOBS=$((n / 2))`). Statements are split only at depth 0, that is outside every quote, `$( )`,
`$(( ))`, `(( ))`, `${ }`, backtick and `( )` group, at `;`, `&`, `&&`, `||`, `|` and `|&`; an `&` or `|` that belongs
to a redirection (`2>&1`, `&>f`, `<&0`, `>|f`) is not a separator, and `JOBS=$( { nproc || echo N; } )` is one
statement. A variable counts as used only as `$v` or `${v...}`, or by its bare name inside an arithmetic body: the
name inside an option word (`make -x`) is not a use. A measured-capacity token in another statement does not launder
the literal (review r2 F-C, review r3 R3-C; needles and fixtures G19-G25 pin it). Python and C-like lines keep the
earlier lexical rule: strings blanked, statements split at `;`, `&&`, `||` and `|`, a bare name is a use.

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

The default base ref is `git merge-base HEAD main`. When no `main` ref exists or no merge-base resolves, the gate is
BLIND (exit 2) and says so (review r6: fail closed, an unchecked ratchet is never a PASS); pass `--base-ref <ref>`, or
`--no-base-ref` to skip only the growth check deliberately. Every option that takes a value needs a non-empty value;
a missing one is a usage error (64), never a hang (review r6 F5). Every `GIT_*` variable of the caller (`GIT_DIR`,
`GIT_INDEX_FILE`, `GIT_CONFIG_*`, pathspec switches, ...) is dropped before the gate or the scanner runs git, so none of
them can redirect what is read (review r6 G-3).

Exit codes: `0` PASS, `1` FAIL, `2` BLIND, `64` usage error. BLIND covers: a failed scanner self-test, an empty
corpus, the corpus control needle (`host-limit-control-needle`, in this gate's own file) not seen through the real
tracked-file walk, an unreadable tracked file, a missing or unreadable baseline (malformed row, duplicate key, not
UTF-8), an unreadable base-ref baseline, no merge-base with `main` in default mode, and any scanner crash. BLIND is
never a pass. The gate believes the scanner only when it exits 0 with exactly one `VERDICT: PASS` line or 1 with
exactly one `VERDICT: FAIL` line; any other exit (64 included: the scanner's arguments come from the gate, so its usage
error is a gate defect), a missing, doubled or contradicting verdict is BLIND (review r6 G-1, G-6).

Not scanned, and listed rather than counted as clean: lines past column 600 (`GAP truncated`), files over the size
cap (`GAP oversize`) and tracked symbolic links (`GAP symlink`).

The instrument is `scripts/host_limits/scan_host_literals.py`. It runs its own control needles
(round 6: 50 positive, 1 Python, 2 multi-hit, 9 multi-line, 47 derivation needles covering each of the 18 derivation
alternatives in both directions, 12 file-type, 3 negative, 2 comment) before every scan and refuses to report if any fails.
The derivation self-test also refuses a needle that a SECOND alternative derives too, and an alternative without a
needle of its own, so a new alternative cannot be added untested (round 5 added a `;` inside `${ }` that must not
split a statement, and quote carry that must resume after a heredoc ends).

Runtime: 57 s wall measured on 2026-12-15 (review r6, default mode, `nice -n 10`, 1-minute load about 2.5, 3153
files; the round-2 figure was 124 s with two other test jobs running). That is over the sweep's ~30 s per-check bound,
so the gate is not in the §11.4.32 post-pull sweep; it is listed in `config/constitution_rules_sweep_unregistered.tsv`
as `too-slow-for-sweep`.

When the base ref has no baseline file (the branch that first introduces `config/host_limits/baseline.tsv`, as this
vehicle does against `main`), the growth check has nothing to compare and the gate prints `BASE: baseline absent at
<ref> (first introduction; growth not checkable)`; the PASS then covers new literals, copies and stale rows only.

## Shared helper

`scripts/lib/host_capacity.sh` (POSIX sh) holds the formulas, each clamped:

| Quantity | Formula |
| --- | --- |
| memory ceiling | 60% of MemTotal (§12.6) |
| reserve cores | max(1, cores / 8) |
| thread reserve | min(max(1024, 64 × cores, 5% of RLIMIT_NPROC), RLIMIT_NPROC / 2) (§12.12) |
| jobs | min over cores-reserve, (MemAvailable ∧ ceiling) / per-job, pids slack / threads-per-job, where pids slack = the least (free − thread reserve of that level's limit) over EVERY limited cgroup level of the chain and RLIMIT_NPROC (review r3 R3-A: the level with the least raw headroom is not necessarily the binding one, because the reserve grows with the limit); exit 3 (prints 1) when not even one job fits; `HELIX_JOBS` may exceed the CPU bound but never the memory or thread bound |
| timeout scale (×100) | clamp(max(100, 400/cores) × max(100, load×100/cores) / 100, 100, 1000); `HELIX_TIMEOUT_SCALE` (≥ 100) overrides, capped at 1000; scaled timeouts saturate instead of overflowing |
| disk floor | max(2 × expected write, min(5% of volume, 60 GiB), 1 GiB) |
| memory floor | capped at the ceiling (exit 3 when capped) |
| memory measures | total = min(MemTotal, cgroup `memory.max`/`memory.high` of every ancestor of this process's cgroup); available = min(MemAvailable, each cgroup's limit − current + inactive_file); cores = min(online CPUs, ceil(cgroup `cpu.max` quota / period)); pids = every limited level as free:limit; each measure walks only its own controller, so a malformed file of one controller never hides another's measurement; a malformed cgroup file is an error, never a default |

Tests: `scripts/lib/test_host_capacity.sh` (weak 2 cores / 4 GiB, medium, strong 128 cores / 1 TiB,
tiny-ulimit profiles) and `scripts/lib/test_host_capacity_mutation.sh` (paired mutations).

## Paired test

`scripts/gates/cm_host_limits_derived_mutation_test.sh` builds fixture repositories and checks:
golden-FALSE (derived / override / annotated / comment-carrier lines PASS), golden-TRUE (a new
`timeout 30` FAILs and is named), baselined literal PASS, annotation without a reason FAIL, the round-2 bypass
witnesses (trailing comment token, `${x:-}` elsewhere on the line, annotation inside a string, one-word reason, a literal in a `*)` case arm), the round-3 statement witnesses (a derivation after a background `&`, after a pipe, only in plain string text, a derived name only inside an option word, and `JOBS=$( { nproc || echo 4; } )` as one statement), the round-4 witnesses (a derivation only in single-quoted text, a variable assigned in a LATER statement, a statement list inside `( )`, a second literal on a line that already has a derived hit, the closing line of a multi-line string, a heredoc body with an apostrophe, and a variable of an enclosing statement list), a different literal on a baselined path,
multiset copies, stale rows, growth against a base ref (with a control that the same tree passes without it),
BLIND on an empty corpus, an unreadable file, a missing control needle and an unreadable baseline, and usage 64.
Round 6 added G33 to G40: the default mode with no flag on a branch whose baseline grew (FAIL) and the same tree with
`--no-base-ref` (PASS), default mode in a repository without `main` (BLIND, naming the missing merge-base), each
option without a value (64, never a hang), a caller's `GIT_DIR` that must not leak into the gate or the scanner, and
two witnesses that the r6 call-shape derivation needs (G39 `<literal> | nproc`, a pipe partner at its own command
word, and G40 `<literal> "a; nproc"`, a command shape only inside double-quoted text): without them the mutants SM1
and "double-quoted text kept" survived, because the older witnesses G24 and G23 no longer reach a command word.
META injects eleven scanner copies, each with ONE wrong needle in one self-test table (positive, Python, multi-hit,
multi-line, negative, comment, file, a derived needle that is literal, a needle another alternative also derives, an
alternative without needles, a needle naming an unknown alternative); each must be BLIND and the gate output must carry
that needle's own failure line. The round-5 form of the redundant-needle copy was BLIND for another reason (its text
matched no parallelism hit), so it proved nothing about the proof it named; it was replaced. STUBS: stub scanners whose
exit code and `VERDICT` lines disagree, double or are missing must be read as BLIND. Then 37 sed mutations and 34
exact-text mutations of the scanner (the reviewer's SM1, SM2, RV-S1, RV-S2, RV-S7, the r6 S-2/S-3/S-5/S-7/S-11/S-12/
S-13/S-18 behaviours, and one mutant per self-test table) and 14 exact-text mutations of the gate (G-1, G-2, G-3, G-6,
F5 and the option handling), each of which must be killed.

## Honest boundary (§11.4.6)

The scanner is a regex census with a line tokenizer, not a parser. It finds host-dependent numbers by
shape, so it has false positives (for example `*_LOADED=1` matched as load) and can miss a literal spelled in an
unusual way. It does not follow variables: a literal moved into a variable and used elsewhere is counted where it is
written. `derived` is decided per statement. Every match on a line is reported (one hit per number; the first kind in the
table wins a number two kinds share). A statement is a part of a statement list: the top level of the line, or the
body of `$( )`, backticks, `( )` or `<( )`; the statement that holds the literal decides, and when the match starts in
an ENCLOSING list, the enclosing statement decides too (`JOBS=$( { nproc || echo N; } )` is derived). A variable counts
when an EARLIER statement of that list, or of an enclosing list, assigned it in the same shell from a derivation (an
assignment inside a nested `( )` or `$( )` is a subshell and does not count). In `.sh` / `.bash` files and extensionless
files with a shell shebang the open-frame stack (quotes `'...'`, `"..."`, `$'...'`, and `$( )`, `( )`, backticks, `<( )`
and `$(( ))`, at most 16 deep) carries from line to line, so the closing line of a multi-line string or substitution
is read in the right frame; a heredoc body never opens or closes a frame, and the stack of the line that started the
heredoc is restored after its terminator. What carries is the FRAME, not the statement: a construct that continues
on the next line starts a fresh frame at column 0 of that line, so statements and derivation credit stay within one
line. Known false negatives and false positives left: a derivation on ANOTHER line of the same multi-line construct
or list is not credited (the conservative direction: a derived line is reported literal); YAML / TOML / unit files
and Python never carry any state (a multi-line string there can hide a derivation token, a false NEGATIVE, or expose
string text as code, a false positive); a line past column 600 is cut, so its carried state is taken from the first
600 columns only; a heredoc delimiter written inside an unusual construct may be missed; a `case` pattern `)` inside
`$( )` closes that frame early (the rest of the construct, on later lines too, is read at the top level); and `&&` or `||` inside `[[ ]]`
splits a statement (fewer credits, more literals). Heredocs are recognised in the forms `<<EOF`, `<<-EOF`, `<<'EOF'`,
`<<"EOF"` and `<<\EOF`; a `host-limit:` comment line inside a heredoc body still annotates the next body line, although
that text is data of the heredoc, not a comment of the script. A kind keyword glued to a string escape
(`printf '...\nsleep 1.43'`) has no word boundary and is not matched, a false negative (owed, see
`docs/findings/dynamic_limits_r2_unfiled_2026-12-15.md` item 6). 385 tracked code files outside the scanned directories
are not scanned (`docs/qa` 347, `docs/research` 20, `.specify` 8, `docs/mission` 4, `.pi` 2, `docs/findings` 2, others 2;
measured on 2026-12-15 with `git ls-files` against the scanner's own `tracked_files`). The baseline records current
debt; it does not claim every baselined line is wrong.
The full enumeration with a per-row class is `docs/host_limits/enumeration.tsv`.
