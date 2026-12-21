# CM-HOST-LIMITS-DERIVED — host-dependent limits must be derived, overridable or justified

| Field | Value |
| --- | --- |
| Revision | 7 |
| Created | 2026-12-09 |
| Last modified | 2026-12-16 (review r7: 16 grammar alternatives with needles, strict base-baseline parsing, pre-existence check at first introduction, re-measured runtime, branch sweep with gold cases G59 to G61 and the scanner-exit-2 rule) |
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

Literal shapes. The scanner's `KINDS` table (heap, mem-fraction, disk, memory, threads, parallelism, load-psi,
timeout, sleep, retry, batch) finds the classic shapes. Review r7 N5 widened the `timeout` command shape to its option
forms (`timeout -s KILL 30`, `-k5`, `--kill-after=5 300`, `--signal TERM`, `--preserve-status`) and to durations with
a fraction or a unit (`0.5s`, `2d`), and added 16 named grammar alternatives (`GRAMMAR_ALTS`), each with needles in
both directions (a positive needle the scan reports at the alternative's own number and NOT with that alternative
switched off, and a near-miss negative): `timeout-kill-after` (the `-k` / `--kill-after` grace), `loop-counter-bound`
(`while [ "$i" -lt 300 ]`, `while (( i < 300 ))`, `for i in {1..60}`, `for i in $(seq 1 120)`, C-style `for (( ))`,
`for _ in range(30)`), `sleep-fraction-suffix` (`sleep .5`, `sleep 2s`), `py-alarm-timer` (`signal.alarm(30)`,
`threading.Timer(30, f)`), `positional-wait` (`wait_for(coro, 30)`, `p.wait(30)`, `t.join(30)`, `f.result(30)`,
`s.settimeout(30)`, `setTimeout(f, 5000)`, Go `30*time.Second`), `threads-env` (`OMP_NUM_THREADS=4` and every
`*_THREADS` variable), `make-j-quoted` (`-j"8"`), `cpu-affinity` (`taskset -c 0-3`, `--cpuset-cpus`, `AllowedCPUs=`),
`pool-executor` (`ThreadPoolExecutor(8)`), `cpu-quota` (`CPUQuota=200%`, `--cpus=2`), `container-memory`
(`--memory=4g`, `--shm-size`), `ulimit-mem` (`ulimit -v / -m / -d / -s / -l N`, `prlimit --as=`), `setrlimit-mem`
(`setrlimit(RLIMIT_AS, (N, ..))`), `pow-bytes` (`4 * 1024 ** 3`, `8 << 30`; a bare unit `1 << 30` is not matched),
`seconds-var` (`DEFAULT_TOTAL_BUDGET = 3600`, `DETERMINISM_OVERHEAD_S = 600`) and `quoted-key-duration`
(`{"timeout": 30}`). The alternatives run after the `KINDS`, so a number a kind already matched keeps its kind and
class. The alternatives that take a bare value (`alarm`, `Timer`, the positional waits, the `*_BUDGET` / `*_S`
variables and the quoted keys) do not match a zero, which is an initial value or a cancel there.

The gate FAILs and names `path:line` when:

- a literal in code is none of the above (`NEW-LITERAL`);
- a baselined line occurs more often than its baseline count (the baseline is a multiset
  `path<TAB>kind<TAB>text<TAB>count`; a copy of a baselined line is new debt);
- a baseline row no longer matches the tree (`STALE-BASELINE`: the debt shrank, so the row must be removed);
- with a base ref, the baseline grew against the baseline at that ref (`BASELINE-GREW`): adding a literal and its
  baseline row in the same change fails;
- with a base ref, a baselined key's count is higher than the number of identical literal lines the file held at that
  ref (`NOT-PRE-EXISTING`, review r7 N7). The baseline only grandfathers literals that already existed; a literal a
  change adds is derived, overridden or annotated, never baselined. The file at the base ref is read with
  `git cat-file --batch` and scanned with the same scanner; a file absent at the base ref holds no literal there.

The base-ref baseline must be a valid multiset baseline, or EXACTLY the legacy 3-column format (`path<TAB>kind<TAB>
text`, three non-empty fields, no repeated row); a legacy baseline is compared by key (a key the base allowed at all
may keep any count there; the count is then bounded by the pre-existence check). Anything else (a row with another
field count, a repeated row, an empty field, a count that is not a positive number, text that is not UTF-8) is BLIND,
never a pass (review r7 N3: the r6 code accepted any malformed base baseline as a legacy one and checked nothing).

## Usage

```
bash scripts/gates/cm_host_limits_derived.sh [--root DIR] [--baseline FILE] [--base-ref REF | --no-base-ref]
```

The default base ref (review r8 F3, extended in r9 B) is `git merge-base --octopus HEAD <trunks> <pre>`: the trunks
are the remote `refs/remotes/<remote>/{main,master}` tips (local `main` / `master` only when no remote trunk exists);
`<pre>` is the `--pre-update-ref <ref>` flag (an explicit argument; the environment variable `CONSTITUTION_UPDATE_OLD_REF` is NOT read, because an older base allows more growth and an ambient value could forge a PASS) and `ORIG_HEAD`, each only when it is a STRICT ancestor of HEAD, so that
right after a pull the comparison covers what the pull brought in. When the base is the HEAD commit and the scan itself
found nothing, the comparison is EMPTY and the verdict is BLIND (exit 2, `BASE-IS-HEAD`), never PASS (review r9 B). A
scan FAIL stays FAIL. When no base resolves the gate is BLIND; pass `--base-ref <ref>`, or `--no-base-ref` to skip the
growth check deliberately (the output then says it was not checked). Consequence, disclosed: a sweep on a checkout
with no newer history than the trunk and no pre-pull ref reports BLIND; there is no pre-landing hook.

Exit codes: `0` PASS, `1` FAIL, `2` BLIND, `64` usage error. BLIND covers: a failed scanner self-test, an empty
corpus, the corpus control needle (`host-limit-control-needle`, in this gate's own file) not seen through the real
tracked-file walk, an unreadable tracked file, a missing or unreadable baseline (malformed row, duplicate key, not
UTF-8), a base-ref baseline that cannot be read, is not UTF-8 or is malformed and not exactly the legacy format, a
baselined file that cannot be read at the base ref (a git error, a tree where a file was expected, a short or
unexpected `git cat-file` answer, a changed blob over the 1 MB size cap), no merge-base with `main` in default mode,
and any scanner crash. BLIND is
never a pass. The gate believes the scanner only when it exits 0 with exactly one `VERDICT: PASS` line or 1 with
exactly one `VERDICT: FAIL` line; any other exit (64 included: the scanner's arguments come from the gate, so its usage
error is a gate defect), a missing, doubled or contradicting verdict is BLIND (review r6 G-1, G-6).

Not scanned, and listed rather than counted as clean: lines over 20000 characters (`GAP truncated`, which also FAILs the gate as `TRUNCATED-LINE`, review r1 F8: the old cap of 600 let a literal after column 600 pass), files over the size
cap (`GAP oversize`) and tracked symbolic links (`GAP symlink`).

The instrument is `scripts/host_limits/scan_host_literals.py`. It runs its own control needles
(review r7: 54 positive, 1 Python, 2 multi-hit, 9 multi-line, 47 derivation needles covering each of the 18 derivation
alternatives in both directions, 54 grammar needles covering each of the 16 grammar alternatives in both directions,
12 file-type, 4 negative, 2 comment) before every scan and refuses to report if any fails.
The derivation self-test also refuses a needle that a SECOND alternative derives too, and an alternative without a
needle of its own, so a new alternative cannot be added untested (round 5 added a `;` inside `${ }` that must not
split a statement, and quote carry that must resume after a heredoc ends).

Grammar alternatives (review r7 N5). Round 6 missed real limits written in forms the kind patterns did not know, for
example `timeout --kill-after=5 300 cmd` (only the first number was tried), `timeout -s KILL 30`, `sleep 0.5s`,
`while [ "$i" -lt 300 ]` polling loops and `X_BUDGET = 3600` style budgets. Each such form is now a named grammar
alternative with its own needles. The 16 alternatives (`GRAMMAR_ALTS`): `timeout-kill-after` (options before the
duration), `loop-counter-bound`, `sleep-fraction-suffix`, `py-alarm-timer`, `positional-wait` (`wait_for(x, 30)`),
`threads-env` (`*_THREADS=`), `make-j-quoted`, `cpu-affinity`, `pool-executor`, `cpu-quota`, `container-memory`,
`ulimit-mem`, `setrlimit-mem`, `pow-bytes` (`8 << 30`, `2 * 1024 ** 3`), `seconds-var` (`*_BUDGET`, `*_OVERHEAD`,
`*_GRACE`, `*_DEADLINE`, `*_TTL`) and `quoted-key-duration` (`"timeout_s": 30`). Each has a positive needle the alternative must match (and that is no longer reported when
the alternative is switched off, so it is load-bearing) and a near-miss needle it must not match. The self-test also
refuses an alternative without needles, a needle naming an unknown alternative, and a hit at the wrong column. The
round-6 hits are all kept: on the same final tree (2026-12-16) the round-6 scanner (from `a3020a78`) reports 3408
hits and the r7 scanner 4181, and every round-6 hit is still reported with the same path, line, kind, class and
comment field (0 lost, 773 added; r7 evidence, `census/diff_c5b.txt`).

Runtime: several minutes on a loaded host (the round-3 reviewer measured 288 s wall; 85.6 s was measured in
round 7 at load about 4). The gate IS registered in the §11.4.32 post-pull sweep (`config/constitution_rules_sweep.tsv`,
row `CM-HOST-LIMITS-DERIVED`, review r8 F4) and that sweep is its only seam.

When the base ref has no baseline file (the branch that first introduces `config/host_limits/baseline.tsv`, as this
vehicle does against `main`), the growth check has nothing to compare and the gate prints `BASE: baseline absent at
<ref> (first introduction): growth NOT checked; every baselined key is still checked to pre-exist at <ref>`. The
pre-existence check runs in full, so the first introduction cannot grandfather a literal the same change adds (review
r7 N7: in r6 this path was vacuous). The PASS line names its scope, for example `VERDICT: PASS (new literals, copies
and stale rows checked; growth NOT checked (baseline absent at <ref>: first introduction); pre-existence checked over
N keys)`. With `--no-base-ref` the gate prints `BASE: no --base-ref: growth and pre-existence NOT checked`.

Byte-identical files are not scanned twice: when a baselined file is byte-identical at the base ref and in the work
tree, its current counts are used. A changed file is read from the base ref and scanned; a changed file over 1 MB at the
base ref is BLIND (the scanner does not scan files over its size cap, so it could not prove the count).

Honest limits of the pre-existence check: it counts identical lines per file and kind, so a literal moved to another
line with the same text, or a line deleted and an identical one added elsewhere in the same file, still counts as
pre-existing; and a baseline row whose key existed at the base ref under an OLDER scanner grammar is judged with the
current grammar (the base file is scanned by this scanner, not by the scanner of the base ref).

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
Review r7 added G41 to G58: growth judged as a multiset (a base baseline that allowed 1 copy of a line the source
already held twice, G41), the exact legacy 3-column base format (G42 PASS, G43 a key it lacks FAILs, G45 a repeated
row is BLIND), a `--base-ref` that does not resolve (G44 BLIND), malformed base baselines (duplicate key, not UTF-8,
non-numeric count, empty field: G46 to G49 BLIND), the first introduction (G50 a baselined line that pre-existed
PASSes and the scope is named; G51 and G52 a literal and its row added together FAIL as NOT-PRE-EXISTING; G53 an edit
elsewhere in the file PASSes; G54 a second copy added under a row the base already allowed FAILs), a baselined path
that was a directory or an oversize file at the base (G55, G56 BLIND), `--no-base-ref` naming what it did not check
(G57) and the r7 `timeout` option grammar with an exact baseline (G58).
The review r7 branch sweep (every error, fallback and override line this vehicle adds to the scanner and the gate,
mutated one spot at a time, each mutant run against the scanner self-test, `test_scan_host_literals_base.py` and the
gold cases) found that an exit code alone did not prove which guard answered: the gate maps every scanner exit other
than 0 and 1 to BLIND, so a scanner `return 2 -> 0` or a scanner reason line that was never printed still gave the gate
exit 2. Every BLIND answered by the scanner (G5, G15 to G17, G44 to G49, G55, G56) therefore also needs the scanner's
own reason line and the gate's final `scanner exit 2, verdict 'BLIND'` line; G11, G12 and G16 need the line that names
the violation (NEW-LITERAL, STALE-BASELINE, UNREADABLE); META needs the scanner's own `control needles failed` line.
It also added G59 (a `--root` that is not a directory), G60 (no `python3` on PATH) and G61 (the gate's own checkout
has no readable scanner), each BLIND (2) and named by the gate.
META injects seventeen scanner copies (eleven of round 6, six of review r7 for the grammar table: a needle the
alternative does not need, a hit needle it does not match, a near miss it matches, a needle naming an unknown
alternative, an alternative without needles, a hit at the wrong column), each with ONE wrong needle in one self-test table (positive, Python, multi-hit,
multi-line, negative, comment, file, a derived needle that is literal, a needle another alternative also derives, an
alternative without needles, a needle naming an unknown alternative); each must be BLIND and the gate output must carry
that needle's own failure line. The round-5 form of the redundant-needle copy was BLIND for another reason (its text
matched no parallelism hit), so it proved nothing about the proof it named; it was replaced. STUBS: stub scanners whose
exit code and `VERDICT` lines disagree, double or are missing must be read as BLIND. Then 37 sed mutations and 65
exact-text mutations of the scanner (the reviewer's SM1, SM2, RV-S1, RV-S2, RV-S7, the r6 S-2/S-3/S-5/S-7/S-11/S-12/
S-13/S-18 behaviours, one mutant per self-test table, the r7 reviewer's RS-1 to RS-3 verbatim and RS-4 adapted to the
r7 `timeout` grammar text, and 27 own r7 mutants R7-S1 to R7-S27 over the legacy format, the pre-existence check and
the grammar) and 16 exact-text mutations of the gate (G-1, G-2, G-3, G-6, F5, the option handling and the r7
reviewer's RG-6 and RG-7 verbatim), each of which must be killed. Measured 2026-12-16 on the r7 tree after the
branch sweep (gold cases up to G61 equal to the wanted codes, META 17 of 17, 1776 s): 118 killed, 0 survived (r7
evidence, `dev/devruns/rundev3_gate_cm_host_limits_derived_mutation.log`). The branch-sweep gold cases G59 to G61 add
no mutants; they pin the reason line and the final `VERDICT` line of three BLIND exits.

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
string text as code, a false positive); a line over 20000 characters is cut (and FAILs the gate), so its carried state is taken from the first
20000 columns only; a heredoc delimiter written inside an unusual construct may be missed; a `case` pattern `)` inside
`$( )` closes that frame early (the rest of the construct, on later lines too, is read at the top level); and `&&` or `||` inside `[[ ]]`
splits a statement (fewer credits, more literals). Known false positives found in review r7 and left (owed,
`docs/findings/dynamic_limits_r2_unfiled_2026-12-15.md` item 18): a positional parameter or a digit inside a variable
name read as a literal (`HELIX_JOBS=$3`, `"$sb_r7/n3"`), the round-6 alternative `wait_for(...timeout` that matches
prose with no number, and a heredoc body line whose trailing `# host-limit:` follows a `\'` escape (the comment is
found with shell quote rules, so it is read as quoted). Known false negative found in review r7: a number assigned to a
name that carries no kind keyword (`svb=30`, item 11). Heredocs are recognised in the forms `<<EOF`, `<<-EOF`, `<<'EOF'`,
`<<"EOF"` and `<<\EOF`; a `host-limit:` comment line inside a heredoc body still annotates the next body line, although
that text is data of the heredoc, not a comment of the script. A kind keyword glued to a string escape
(`printf '...\nsleep 1.43'`) has no word boundary and is not matched, a false negative (owed, see
`docs/findings/dynamic_limits_r2_unfiled_2026-12-15.md` item 6). The corpus is the git-tracked code and unit files under `scripts/`, `tests/`, `progressive/`, `actions/`, `plugins/`, `mcp/`,
`upstreams/`, `skills/`, `templates/`, `.specify/scripts/`, `.pi/extensions/`, `assets/` and the repository root
(review r8 F9: the three dot/asset trees and the root were added or confirmed; `in_corpus()` is the one rule, needled by
the selftest's corpus table). Not scanned, on purpose: `docs/` evidence, analysis and mission scripts (about 375 tracked
code files, run once by an author and never host tooling) and `submodules/` (a dependency's own code). Round 8 widened the
grammar to tool-specific options (`curl --max-time`/`-m`, `wget -T`, `read -t`, `ssh -o ...Interval`, `RestartSec=`,
`TimeoutStartSec=`/`RuntimeMaxSec=`, `asyncio.sleep(30)`, `timeout=(3, 30)`, `-Xmx`, `GOMAXPROCS=`, `ulimit -n`, retry and
worker-count options); a branch of any of them without a needle makes the selftest BLIND. The baseline records current
debt; it does not claim every baselined line is wrong.
The full enumeration with a per-row class is `docs/host_limits/enumeration.tsv`.

## Review r1 additions (F4, F8, F11)

- Annotation classes are a CLOSED set: `derived`, `override`, `constant`, `test-fixture`, lower case, exactly, with a reason of
  at least two words. `reviewed`, `approved`, `Constant` or `constant-ish` are no class and leave the literal reported (G72).
- The scanner reads each line up to 20000 characters. A literal after column 600 is reported (G73); a line over the cap prints
  `TRUNCATED-LINE` and FAILs the gate (G74); a 19000-character clean line passes (G75).
- With `--base-ref` the gate prints one `EXEMPT-NEW` line for each derived, override or annotated exemption a change adds, and
  a count line, in PASS and FAIL output alike (G76, G77). These lines never fail the gate; they put every new exemption in
  front of the reviewer. Honest gap: a literal is credited `derived` when a capacity variable NAME sits in the same statement;
  that name test is not tightened here (it is listed by `EXEMPT-NEW`, so the reviewer sees it, but it is not refused).
