# CON-450 — the safepath census could never PASS (evidence)

Machine-created evidence, defect layer: the census' own verdict plus the four named tests.

## The item's stated cause is FALSIFIED

CON-450 blamed the `CON-402` git-env scrub preamble at `fc_supervisor.py:239-240`.
That is not the cause. The census models the scrub explicitly (`_git_env_scrub_sh`), and
`tests/test_fc_safepath_gitenv_scrub.sh` is a different, independent test.

## Actual root cause — one commit, two transcription defects

`b28a6afb fix(con-689): drive ruff check scripts/fastcycle/ from 806 findings to 0`
mechanically rewrote `%`-formatting into f-strings across `scripts/fastcycle/`. Two of its
rewrites broke the census:

1. **The procfs rule rejected its own input.**
   `fc_supervisor.py` had `open("/proc/%d/stat" % pid)  # safepath:procfs`, which the rule
   `^['"]/proc/[^'"]*['"]( % .*)?$` accepted. The batch rewrote those to
   `open(f"/proc/{int(pid)}/stat")  # safepath:procfs` — the *same* literal `/proc/` prefix
   in the f-string spelling, which the rule did not accept, so six tagged operations were
   reported as `VIOLATION ... tagged procfs but the path is not a literal /proc/...`
   (`fc_supervisor.py:584, 595, 600, 637, 1137, 1139`).

2. **The SUMMARY line always crashed.**
   The batch transcribed `len(bad)` as `int(bad)` in the f-string conversion. `bad` is a
   list (`bad = [r for r in rows if r[4] == "VIOLATION"]`), so `int(bad)` raised
   `TypeError: int() argument must be a string ... not 'list'` on **every** run, and the
   census could never print `SUMMARY` or return 0.

The `SELFTEST` line's `int(bad)` is **not** a defect: `bad` there is a counter int.

## The fix (one change, `scripts/fastcycle/tests/check_safepath_census.py`)

- A named rule `PY_PROCFS_LITERAL` accepts a literal `/proc/` prefix in **either** spelling —
  the `%` form and the f-string form. An f-string whose leading literal segment is `/proc/`
  trusts exactly the same kernel-owned prefix as the `%` form, so nothing is widened: a
  substitution can never supply the prefix (`f"{p}/stat"`, `f"/tmp/{p}/stat"` stay
  VIOLATIONs) and a literal `..` still fails via the unchanged `".." not in s0` guard.
- `violations={int(bad)}` → `violations={len(bad)}`.

## Covering tests added (the change is not unverified instrumentation)

- golden-accept control: `os.listxattr(f"/proc/self/fd/{int(fd)}")  # safepath:procfs`
- golden-refuse needles, all three of which must FAIL:
  - `open(f"/tmp/{p}/stat")  # safepath:procfs` — prefix is not kernel-owned
  - `open(f"{p}/stat")  # safepath:procfs` — no literal prefix at all
  - `open(f"/proc/{p}/../etc/passwd")  # safepath:procfs` — literal `..` escape

## Files

| file | content |
| --- | --- |
| `census-after.txt` | the census' own verdict on this tree: `violations=0`, exit 0 |
| `census-before-RED.txt` | the SAME command on the PRE-fix census: exit 1, 6 `VIOLATION` rows, 1 `TypeError` |
| `census-selftest.txt` | `--self-test`: `cases=283 failed=0` (was 279 before the 4 new fixtures) |
| `test_v4r12.txt` .. `test_v4r15.txt` | the four tests named by the item, each exit 0 |

Each of the four named tests was run twice in this session with identical PASS results
(`v4r13` 43/0/1, `v4r14` 32/0/3, `v4r15` 15/0/1; `v4r12` 17/0/5 plus the lint row).

## RED → GREEN, one command, one target, one signature (§11.4.292(E))

Both runs use the identical command against the identical files under test
(`fc_supervisor.py` + `baseline_replay.sh`); only the census artifact differs.

```bash
FC_SUP_UNDER_TEST=scripts/fastcycle/cycle/fc_supervisor.py \
FC_BR_UNDER_TEST=scripts/fastcycle/cycle/baseline_replay.sh \
python3 <the census under test>
```

| | census artifact | exit | violations | TypeError |
| --- | --- | --- | --- | --- |
| RED | `git show HEAD:...check_safepath_census.py` | 1 | 6 | 1 |
| GREEN | the fixed working-tree census | 0 | 0 | 0 |

Surface: `host-only` (the census is a host script; no device is involved).

## Not claimed

- `tests/test_fc_safepath_gitenv_scrub.sh` still FAILS, and this fix does not address it.
  Its control needle `PY_PAIR` requires `import os as _ge_os` and
  `for _ge_v in "...".split(): _ge_os.environ.pop(_ge_v, None)` on conforming lines; the
  scrub now sits on two lines and carries a trailing `# noqa: SIM905 (...)` comment, so the
  needle's regex no longer matches. That failure pre-dates this change (it reads
  `fc_supervisor.py` and `baseline_replay.sh`, neither of which this change edits) and is
  left to its own item.
