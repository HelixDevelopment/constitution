# Claude live matrix: class inventory of text read as syntax

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-09 |
| Last modified | 2026-12-09 (structural round 3 of the review of `0cace7c8`, §11.4.276(C)) |
| Status | inventory of one class; each member closed or scoped out below |
| Applies to | `scripts/testing/d20_verifier.py`, `d20_syscall_inventory.py`, `d20_jail.py`, `live_claude_matrix.py`, `summarize_matrix_run.py`, `test_d20_verifier.py` |

## The class

A name the traced child chooses (a directory, a file, an argv string, a socket path) is printed by strace inside the
trace text. Any reader of that text that finds structure with its own pattern (a regex over the whole line, a split on
`,` or `)`, a `rfind`, a strip of a suffix) can read part of the child's name as structure. The review of `0cace7c8`
found three such readings (F-A decorations, F-B the argument-list end, F-C ` (deleted)`), one of them live. The class
is closed by ONE scanner (`_scan`): every consumer of strace argument text goes through it, and any text with no single
reading is BLIND. Threat-boundary row: I17 in `THREAT_BOUNDARY.md`.

## Instrument

`scripts/testing/d20_parse_sites.py` (committed with this round, so the census can be re-run) walks the AST of the six
files and lists every call of `re.compile/match/search/fullmatch/findall/finditer/sub/subn/split`, every method call of
a compiled pattern (`X_RE.match(...)` and the like), and every call of the string methods `find, rfind, split, rsplit,
partition, rpartition, removesuffix, removeprefix, startswith, endswith, index, rindex, replace`. Control needles: the
positive needle (the line of the `RESTART_RE = re.compile(...)` assignment, found by its own AST walk) MUST be listed,
the negative needle (a fabricated token) MUST NOT be; the run exits 2 (BLIND) otherwise, and a mutant of the needle
name was observed to give BLIND. Measured run of the committed instrument: 242 sites (verifier 91, inventory 21, jail
27, matrix 60, summarize 8, verifier test 35), positive FOUND, negative absent, exit 0. An earlier uncommitted version
of the same walk (without compiled-pattern methods and `replace`) listed 178 sites; those 178 were read by hand and put
in the groups below, and the 64 added sites of the strace readers were then read the same way: compiled-pattern calls of
the patterns already named below, scanner internals of `_scan`, framing checks, and `startswith` / `endswith` tests on
values the scanner already decoded. One of them keeps a suffix rule on a decoded exec path:
`target_clean.removesuffix(" (deleted)")` in the alias check, where the name is judged both with and without the
suffix, so the extra reading can add a breach and never remove one. The added sites in the jail, matrix, summarize and
test files were not each re-read in this round: UNCONFIRMED beyond the groups below.

## Members that read strace argument or return text (the class proper)

| Site | Reads | Disposition |
| --- | --- | --- |
| `_scan` (d20_verifier.py) | argument lists, decorations, strings, comments, brackets | THE scanner. Opaque strings, comments, decorations; decorations only after a whole fd token; decoded escapes; BLIND on any text with no single reading |
| `parse_call` / `try_call` + `CALL_NAME_RE`, `RET_RE`, `TAIL_RE` | call name, argument list end, return, tail | closed: the end of the argument list is where `_scan` closes the `(`; return and tail must match the 6.19 grammar after that point; foreign tail = BLIND (P3-B*, R3B1, R3B2) |
| `RESTART_RE` | the fixed `restart_syscall(<... resuming interrupted NAME ...>)` form | closed: a whole fixed form matched before the scanner, never a relaxation of it; NAME is a call name or the literal `system call` (measured live in the inventory probe this round) |
| `decor_of` / `fd_path` / `decorations` | `-y` decorations | closed: from the scanner's decoration list only; ` (deleted)` read outside the decoration; an `AT_FDCWD` value ending ` (deleted)` is ambiguous (P3-C*, R3C1..R3C4) |
| `sun_paths` | `sun_path=` strings, `msg_name=0x` | closed: walks the scanner skeleton, the string content is opaque (RW4, RW5) |
| flag checks on `skel` (bpf, perf `PERF_TYPE_RE`, `FSCONFIG_SET_*`) | flag words | closed: run on the skeleton, where strings are a placeholder, so a child string cannot supply a flag word (RW8..RW10) |
| `clone_flags` (`CLONE_FLAGS_RE`, `CLONE_TOKEN_RE`, `{...} => {...}`) | clone/clone3 flags | closed: clone3's struct is brace-matched on the skeleton; only an optional ` => {...}` suffix is allowed; any other shape returns None (= unknown, judged as such) |
| exec target checks (`/proc/N/exe`, `/dev/fd/`, `memfd:`, `NATIVE_ALIAS_RE`, allow prefixes) | the DECODED path value | not syntax: these read a path the scanner already isolated; the ` (deleted)` strip is gone (RX6i), the allow prefix keeps its `/` boundary (RV1) |
| `NATIVE_DIR_RE` | judged path values | not syntax: applied to decoded values |
| inventory probe (d20_syscall_inventory.py) | ENOSYS probe lines | closed: moved onto `parse_call`; a line with no single reading raises `InventoryBlind` |

## Members that read strace line framing (not child-chosen)

| Site | Disposition |
| --- | --- |
| `LINE_RE` (`^ts rest$`) | the timestamp is written by strace before any child text |
| `EXIT_RE`, `SUPERSEDED_RE`, `+++`/`---` prefixes | anchored at the start of `rest`; a syscall line starts with a call name, so a child cannot produce them |
| resumed regex `^<... NAME resumed>(.*)$` | anchored prefix; the remainder is re-joined with the head and parsed by `parse_call` |
| `PIDCHANGE_RE` | anchored at both ends; the head is parsed by `parse_call`; a string argument always closes with `"` so it cannot end the line with the marker. Scoped as reviewed, not separately mutated (UNCONFIRMED by a dedicated fixture) |
| `PIDNS_RE` | searched only inside a tail already matched by `TAIL_RE` |
| trace file name parsing (`.N` suffix) | names chosen by the harness (`strace -o`), not by the child |

## Members outside strace text

| Site | Disposition |
| --- | --- |
| jail `_mi_dec` / `_NAT` over `/proc/self/mountinfo` | mountinfo fields are space-separated with spaces, tabs, newlines and `\` octal-escaped by the kernel, so a child name cannot add a field; decoded before the native check. Independent reader, out of this class |
| jail name/env/dest regexes | harness-supplied arguments, not child text |
| matrix `NATIVE_PAT` | harness-side argv, env and `/proc/N/exe` link text; `exe` is matched as a string and never stat-ed (F2/F3); a child could only make it MORE native-looking (fail closed) |
| matrix `_CNT` | counts printed by the harness's own suites, not traced-child text; RV9 and summarize's return-code rule (F-G) bound it |
| summarize `_PASSFAIL` / `_KILLED` / `MUTANTS` | suite result lines; anchored with `re.M`; the suite return code now also decides (F-G) |
| test `l8_census` | an independent second reader of the live L8 trace by design (its disagreement with the verifier is the check); not a consumer of verdicts |

## Residual

The verifier test's own fixture builders format strace text by hand; a fixture with a wrong layout is caught only when it
disagrees with a live trace (Q1 was rewritten to the 6.19 layout this round for that reason). The live part (L1..L8, I3)
is the cross-check.
