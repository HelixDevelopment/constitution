# critical_blocker_gate.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T09:19:54Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

`scripts/lib/critical_blocker_gate.sh` is the **waiver mechanism** of §11.4.271: the one
allow-with-known-debt path a governed project may use, and the one the anchor deliberately
makes hard to use.

A waiver is the only ALLOW in this corpus that leaves a defect unfixed, so the anchor puts three
conditions on it and refuses each on its own:

- **(B) a rostered authoriser** — the identity must RESOLVE to an entry in a declared roster. Free
  text ("looks fine"), a blank field, or an unknown name is refused. The authoriser must also not
  be the producer of the waived change (§11.4.240 producer≠verifier: nobody waives their own gate).
- **(C) an unelapsed expiry** — present, parseable and in the future. An ABSENT expiry is not
  "valid forever"; it is refused. That is the downgrade-by-omission pattern §11.4.146(D3) refuses
  for a missing fingerprint, applied to the expiry field.
- **(D) a tracked item** — the debt named by a stable id (§11.4.54 `<KEY>-NNN`), because the waived
  work must stay traceable. A waiver naming none is refused.

Both failure directions matter here (§11.4.201(1)), and the module is built for both: a waiver that
should be refused but passes is a bypass wearing a waiver's clothes, and a gate that refuses EVERY
waiver has replaced a bypass with a deadlock. So a genuinely valid waiver must be ACCEPTED, and the
paired mutation test proves it.

The file is both a **library** (source it and call `cbg_validate_waiver`) and a **CLI** (validate one
waiver, validate the whole register, or self-test). One classifier, so a gate, a release seam and a
status writer judge a waiver identically.

## Prerequisites

- `bash` 4 or newer, `awk`, `sed`, `date`, `mktemp`. No `jq`, no `python`, no network.
- A consumer-owned binding file (§11.4.35 DATA, not engine code) naming the three artefacts. Every
  key is optional; an absent key is reported unbound, never guessed.
- Three TSVs with EXACTLY these headers — a file in another shape is a CONFIG ERROR, never "no rows":

```text
waiver_register      waiver_id  gate  authoriser  expiry  tracked_item  producer  reason
authoriser_roster    authoriser_id  name  role
tracked_items        item_id  type  status                       (optional)
```

## Usage examples

Print the annotated binding template:

```sh
scripts/lib/critical_blocker_gate.sh --print-example-config
```

Validate every waiver in the register (the normal gate call):

```sh
scripts/lib/critical_blocker_gate.sh --config docs/operator_decisions/waivers/binding.conf
```

Validate one waiver against a fixed instant — the deterministic form the tests use:

```sh
scripts/lib/critical_blocker_gate.sh --config binding.conf --waiver WV-001 --at 2026-06-01T00:00:00Z
```

A release seam: "I never bound a register" must not read as "nothing to check":

```sh
scripts/lib/critical_blocker_gate.sh --require-register
```

Reuse the classifier from a gate without re-implementing the decision:

```sh
. scripts/lib/critical_blocker_gate.sh
cbg_init "$binding" || exit 2
for w in $(cbg_list_waivers); do
    cbg_validate_waiver "$w" || echo "reverted to blocking: $w"
done
```

Run the 19-arm classifier corpus:

```sh
scripts/lib/critical_blocker_gate.sh --selftest
```

## Edge cases

- **Empty register.** A bound register with a correct header and zero rows is a PASS with its
  control needle printed: emptiness is a measurement, not a missing enforcement. That is different
  from an unbound register (SKIP) and from an unreadable one (ERROR).
- **Header mismatch.** A register whose fourth column is `when` instead of `expiry` is a CONFIG
  ERROR (exit 2) that prints both the found and expected field. Reading a file in an unknown shape
  and seeing no rows would be a FALSE-NULL (§11.4.201(6)).
- **Duplicate waiver id.** An ambiguous record is refused, not judged: two rows with one id make
  "the waiver" undefined.
- **Date-only expiry.** `2026-06-30` expires at the END of that day (`T23:59:59Z`), which is what a
  human writing a date intends.
- **Out-of-range date.** `2026-13-45` is refused as unparseable rather than lexically accepted: it
  would sort ABOVE every real instant and behave as a silent far-future expiry — a downgrade by
  typo.
- **Unbound tracked-item store.** The well-formed id passes and the output says
  `tracked-item-resolution=unverified`. Pass `--require-tracked-store` where resolution must be
  proven.
- **Unbound roster.** Refused as `roster-unbound`, not as `authoriser-not-rostered`:
  "uncheckable" is not "rostered", and the two must not be reported as the same fact.
- **Clock injection.** `--at` is recorded in the output so a reader can see which instant decided
  the verdict.

## Internal behaviour

`cbg_rows` / `cbg_header` / `cbg_body` / `cbg_col` are the only readers; the control needle runs
through `cbg_col` itself, so the needle certifies the path the real lookup uses rather than a
sibling of it (§11.4.273 clause (7)(b)). Every refusal arm prints the value it resolved before it
decides (§11.4.201(5)). The classification of a run comes from the process EXIT STATUS (0 valid /
1 refused / 2 blind), never from the message text, so a BLIND cannot be read as an ordinary
refusal.

## Related scripts

- `scripts/gates/cm_waiver_rostered_expiry_tracked.sh` — the gate wrapper (binding discovery,
  release-seam strictness, house exit convention).
- `scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh` — the paired §1.1 mutations.
- `scripts/gates/critical_blocker_gate.sh`-adjacent gates that enforce deadline-bound exceptions:
  none yet; §11.4.234(D), §11.4.236(4) and §11.4.248(A) each describe their own narrower
  mechanism, and §11.4.271 is the schema they conform to.

## Last verified

2026-12-05 — `bash -n` clean, `shellcheck -S warning` clean, `--selftest` 19/19 arms pass, the paired
mutation test 16/16 arms pass.
