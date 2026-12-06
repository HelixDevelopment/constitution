# CON-100 — the environment-gap FAIL, reproduced live and fixed (2026-12-06)

**Revision:** 1
**Last modified:** 2026-12-06T14:31:35Z

**Class (§11.4.226 / §11.4.289(C)):** live on this host, `host-only` surface. Reproduced, root-caused, fixed, and
proven fixed with a before/after transcript **plus** a negative control that shows the fix cannot hide a real defect.

## Reproduction (RED, `before.log`)

```text
$ command -v btrfs || echo "NO btrfs binary"
NO btrfs binary
$ bash scripts/fastcycle/tests/test_host_attribute_red.sh ; echo rc=$?
PASS: validate_attribution_doc() rejects a hand-entered (evidence-less) numeric figure
...
FAIL: attribute (empty-consumer case) expected exit 0 + output file, got rc=3 stderr=host_report: attribute needle FAILED: btrfs_binary_unavailable -- exclusive-bytes instrument not trustworthy this run
FAIL: T153 B4: attribute (absent-root case) expected exit 0 + output file, got rc=3 ...
FAIL: T153 B4: attribute (permission-denied case) expected exit 4 (BLIND) + output file, got rc=3 ...
SUMMARY pass=1 fail=3
rc=1
```

Three reported **product defects** on a host that simply has no `btrfs` binary.

## Root cause (§11.4.102)

`host_report.py attribute` runs its own exclusive-bytes **control needle first** and, when the needle cannot run at
all, refuses the whole run with `EXIT_NEEDLE(3)` and writes no result file — the module docstring and the contract's
`Exit codes` line both state this (`3 needle failed (no result file)`). Two of those refusals describe the **host**,
not the product:

- `btrfs_binary_unavailable` — the `btrfs` binary is not installed here;
- `btrfs_filesystem_du_failed: … not a btrfs filesystem` — the needle scratch volume is not btrfs.

The tool's refusal is **contract design, not a defect**: a measurement tool must not emit numbers it cannot verify
(§11.4.201(4)). The defect is in the **test**: every non-conforming `attribute` result fell into `bad()`, so an
environment gap was reported as a product failure — the **§11.4.201(1) false-positive refusal** class (blocking work
when the condition is absent), in the test rather than in a guard. It also makes a green suite impossible on any host
without btrfs, which is exactly what trains people to ignore red (§11.4.238).

## Fix

`scripts/fastcycle/tests/test_host_attribute_red.sh` gains a narrow, closed-set classifier:

- `env_gap_code <stderr>` maps **only** `btrfs_binary_unavailable` and `not a btrfs filesystem` to
  `hardware_not_present` (the §11.4.69 closed reason set's code for an absent tool/broken topology);
- a matching result is recorded as `SKIP: … [reason=hardware_not_present: <tool's own line>]`, counted on its own
  line, and the script exits **77** with `SKIP reason=hardware_not_present` as its last non-empty line — the SKIP
  status both `scripts/run_full_suite.sh` and `scripts/fastcycle/tests/run_all.sh` already implement (they count it on
  a separate line and never as a PASS; the needle never ran, so nothing was proved);
- a **FAIL dominates a SKIP**: `exit 1` whenever any assertion failed;
- a self-check assertion at the top of the script exercises the classifier in **both** directions, so the skip cannot
  silently become a catch-all.

Docs: `docs/scripts/test_host_attribute_red.md` (revision 1 → 2) now documents code `77` and the environment-gap class.

## Proof (GREEN, `after.log`)

```text
$ bash scripts/fastcycle/tests/test_host_attribute_red.sh ; echo rc=$?
PASS: self-check: env-gap SKIP classifier catches an absent btrfs binary and a non-btrfs volume, and refuses a real needle mismatch
PASS: validate_attribution_doc() ... (golden-bad / negative control / UNMEASURED reason)
SKIP: attribute (empty-consumer case) ... [reason=hardware_not_present: host_report: attribute needle FAILED: btrfs_binary_unavailable ...]
SKIP: T153 B4: attribute (absent-root case) ...
SKIP: T153 B4: attribute (permission-denied case) ...
SUMMARY pass=2 fail=0 skip=3
SKIP reason=hardware_not_present
rc=77
```

## Negative control — the skip cannot hide a real defect

With a **present but wrong** instrument on `PATH` (a fake `btrfs` that prints a fixed 7/7 for every path,
`negative_control_present_but_wrong_instrument.log`), the tool fails the needle for a genuine reason and the test
returns to hard FAIL:

```text
$ PATH=/tmp/fakebin:$PATH bash scripts/fastcycle/tests/test_host_attribute_red.sh ; echo rc=$?
FAIL: attribute (empty-consumer case) ... stderr=host_report: attribute needle FAILED: reflink_unsupported: cp: failed to clone ... 
FAIL: ... (absent-root case) ...
FAIL: ... (permission-denied case) ...
SUMMARY pass=2 fail=3 skip=0
rc=1
```

`reflink_unsupported`, `needle_mismatch_unshared`, `needle_mismatch_reflinked` and every other needle failure stay a
hard FAIL. Shellcheck on the edited script reports exactly the four findings the pre-fix file already had (same lines,
`SC2181` + three `SC2115`), so nothing was introduced.

## Replay

```bash
bash scripts/fastcycle/tests/test_host_attribute_red.sh ; echo rc=$?    # 77 on a host without btrfs, 0 on one with it
sha256sum -c docs/qa/con100_skip_2026_12_06/SHA256SUMS
```
