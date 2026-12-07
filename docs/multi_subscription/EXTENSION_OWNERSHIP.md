# Extension ownership — the Constitution is the single authority

**Revision:** 2
**Last modified:** 2026-12-07T15:43:40Z

| Field | Value |
| --- | --- |
| **Revision** | 1 |
| **Last modified** | 2026-12-08T00:00:00Z |
| **Status** | active |

## The mandate

> "All extensions we brought in, our custom extensions — all of it MUST BE part of the constitution
> solution of ours and ALWAYS shipped and wired properly through the Constitution itself and setup /
> update bash scripts we have!"

## What that means concretely

| Layer | Lives in | Ships to consumers |
| --- | --- | --- |
| Declaration (what must exist) | `scripts/agent_extensions/*.tsv` | by reference, in the submodule |
| Custom extension SOURCE | `scripts/agent_extensions/pi-msub/` | by reference, never copied (§11.4.28(B)) |
| Installer | `scripts/agent_extensions/install_pi_required_packages.sh` | by reference |
| Flow wiring | `scripts/setup.sh`, `scripts/update.sh` | by reference |
| Enforcement | `scripts/gates/cm_extension_declaration_complete.sh` | by reference |

A consuming project supplies only DATA (which accounts, which optional packages). The mechanism is
inherited, never reimplemented — the §11.4.28(C) single-resolver model.

## Why a custom extension exists at all — measured failure

`pi-multi-account` 1.29.0 exposes numbered account slots **only** through Pi's interactive `/login`
picker. On this host (Pi 1.8.0) that picker never rendered a numbered slot across three attempts, so
each `/login` **overwrote** the previous credential.

Evidence, from `auth.json` identity hashes:

```text
baseline after login 1 : anthropic id=68ae111d23   slots=1
after login 2          : anthropic id=68ae111d23 -> unchanged?  slots=1
after login 3          : anthropic id=8ac648ff4f   slots=1
```bash

Provenance of those hashes: they were produced by the **pre-fix** identity rule, `sha256(secret)[:12]`.
That rule was itself a defect — it cannot tell one account logged in twice from two accounts
([`docs/findings/msub-identity-defect.md`](../findings/msub-identity-defect.md)) — so the figures above are
not reproducible with the current tool, which derives identity from a stable account claim. They remain
valid as evidence for the **overwrite** defect they were recorded for (`slots=1` after each login), and that
is the claim they support.

Two subscriptions were replaced, not pooled. The operator believed five were registered; one was.

**`pi-msub` exists so this is structurally impossible.** It captures the credential *after* each login
into a named slot file, so the unreliable picker is never in the decision path. Capture-after cannot
overwrite; select-before can.

## Declared vs installed — the gap this closes

| Source | Count |
| --- | --- |
| `pi_required_packages.tsv` data rows | 2 |
| `host_pi_packages.tsv` data rows | 33 |
| Pi packages physically installed | 37 |
| Registered in `settings.json` | 32 |

A prior audit measured **28 gaps across 83 rows in both directions**, including a declared package that
was absent, a guard registered nowhere, and two packages installed but undeclared — invisible because
the existing check only asserted one direction.

## The rule that makes it a contract

Nothing here is enforceable as prose. The enforcement is
`CM-EXTENSION-DECLARATION-COMPLETE`, which FAILs when declared ≠ installed ≠ registered in **either**
direction, carries a control needle so a zero-result cannot be a blind instrument, and has a paired
mutation test killing a mutant per direction plus pi-msub being unregistered.

A declaration without that gate is documentation. This deliberately is not.
