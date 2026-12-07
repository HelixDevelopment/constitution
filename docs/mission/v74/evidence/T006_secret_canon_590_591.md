# T006 — CON-590 and CON-591: the shared credential primitive's false negatives

**Revision:** 1
**Last modified:** 2026-12-07T18:40:00Z

Both items are `Bug` / high in the v74 tag bar. Both name the same artefact —
`scripts/workable-items/secret_canon.py`, the one shared credential primitive behind
`intake_lint.py`'s secret detection — so they are closed together with one change and one
test extension.

Measuring instrument: `python3 tests/workable_items/test_secret_canon.py`, whose first
action is its own control needles (`PASS` on `password=FAKEc11Qz7wX`, silent on a prose
line naming the words). §11.4.273: the zero readings below are real, not instrument
blindness, because the positive and negative controls both behave. Baseline before any
edit: `RESULT: pass=43 fail=0`.

## CON-590 — `secret_canon.hits()` misses credential keys with an unlisted tail word

**Premise measured, and it reproduced.** The tail rule cancelled a key on the ABSENCE of
the tail word from the closed allow-list `TAIL_OK`, so every unlisted qualifier was
dropped:

```
$ python3 -c '...secret_canon.hits(...)'
'password_test=s3cr3tPassw0rd123'        -> []
'password_value=s3cr3tPassw0rd123'       -> [('canonical-key', 's3cr3tPassw0rd123')]   # control: listed tail
'password=s3cr3tPassw0rd123'             -> [('canonical-key', 's3cr3tPassw0rd123')]   # control: no tail
```

Measured shape of the defect: 37 of 37 probed tails cancelled, including the
environment/instance qualifiers that still carry the credential
(`test`, `int`, `beta`, `preprod`, `sandbox`, `ci`, `dr`, `cluster`, `node`, `host`,
`server`, `instance`, `db`, `cache`, `queue`, `app`, `service`, `region`).
`db_password_test=…` — the test database's own password — was invisible to the scanner.

**Root cause, as corrected by the measurement.** The item's title implies the tail LIST
needs more entries. That would have left the class open: any future unlisted qualifier
would cancel again. The defect is the DIRECTION of the closed set — it cancelled on
absence from a list of *permitted* tails. Fixed by inverting it: a closed `PROPERTY_TAIL`
set (fingerprint, hash, sha*, md5, digest, salt, length, count, size, file, path, dir,
url, uri, env, name, id, type, kind, ts, timestamp, expiry, age, policy, rule, regex,
hint, prompt, label, arn, ref, header, format, required, enabled, disabled, rotation,
strength, min, max) cancels, and every other attached word extends the key. The two
existing contracts that pin the cancel behaviour (`K4-fingerprint-tail`, `K4-sha-tail`)
still pass unchanged.

**False-positive cost measured, not assumed.** `hits()` over the lint's own corpus (every
`items.description` in `docs/workable_items.db`, 150,918 bytes) before and after:

```
db corpus: old 2 new 2 | added [] | gone []
```

Zero added, zero lost. `secret_name=my-secret-name` and `password_expires=…` still cancel
(contract `K7-tail-property-cancels`).

## CON-591 — Secret readers miss an unquoted `IDENTIFIED BY`, heredoc values, and leet or rot13 key names

**All three premises measured, all three reproduced:**

```
'CREATE USER bob IDENTIFIED BY s3cr3tPassw0rd;'      -> []                                          # missed
"CREATE USER bob IDENTIFIED BY 's3cr3tPassw0rd';"    -> [('canonical-tool', 's3cr3tPassw0rd')]      # control
'p4ssw0rd=s3cr3tPassw0rd123'                         -> []                                          # missed
'pa55word=s3cr3tPassw0rd123'                         -> []                                          # missed
'cnffjbeq=s3cr3tPassw0rd123'                         -> []                                          # missed (rot13)
"password=$(cat <<'EOF'\n<value>\nEOF\n)"            -> []                                          # missed
'password <<EOF\n<value>\nEOF'                       -> []                                          # missed
```

Each is one character-class away from a spelling the scanner already read, which is the
whole point of the finding: obfuscation defeats a reader that knows one spelling.

**Fixes, each at the reader that dropped the value, not at a caller:**
- `IDENTIFIED BY` accepts an unquoted value (`_TOOL_FORMS`, appended so no existing index
  moves — `_TOOL_FORMS[1]` is the case-sensitive `mysql -p` override).
- key words are decoded once through a leet map (`0→o 1→i 3→e 4→a 5→s 7→t 8→b`) and
  through rot13, and for an ASCII word only, the decoded spelling is matched against
  `STRONG`/`QUALIFIED`. No other tier and no lookalike rule changed.
- a single-line heredoc body is read as the value (`KEY=$(cat <<'EOF'`, `KEY <<EOF`,
  quoted or bare delimiter). A multi-line body is a document, not a value, and is not read
  (contract `K7-heredoc-multiline`).

## Regression suites and paired mutations

| Suite | Result |
| --- | --- |
| `tests/workable_items/test_secret_canon.py` | `RESULT: pass=50 fail=0` (43 pre-existing, 7 new) |
| `tests/workable_items/test_secret_shapes_r11.py` | `RESULT: pass=91 fail=0 rows=91` |
| `tests/workable_items/test_secret_shapes.py` | `RESULT: pass=435 fail=0 rows=413` |
| `tests/workable_items/test_secret_frontend.py` | `RESULT: pass=50 fail=0` |

Paired §1.1 mutations, each reverted in a copy of the module and re-run through the
contract suite — every mutation is killed by exactly the contract written for it, and by
no pre-existing contract (so the new contracts are load-bearing, and nothing else silently
depended on the fixed behaviour):

```
M1 tail reverted to absence-from-TAIL_OK : exit=1 fails=['K7-tail-unlisted-qualifier']
M2 no leet/rot13 decode                  : exit=1 fails=['K7-leet-key', 'K7-rot13-key']
M3 no heredoc branch                     : exit=1 fails=['K7-heredoc-value']
M4 IDENTIFIED BY quoted-only             : exit=1 fails=['K7-identified-by-unquoted']
```

## Honest boundary

- The tail rule is still a heuristic: a property word missing from `PROPERTY_TAIL` now
  reads instead of cancelling. The measured cost on the lint's own corpus is zero, and the
  value classifier still rejects paths, URIs, references, placeholders, identifiers,
  tickets, versions and short values.
- The leet map covers the digit substitutions above. A spelling outside it is not decoded —
  measured: `p@ssword=s3cr3tPassw0rd123` is not read (`p4ssw0rd`, `pa55w0rd`, `p455w0rd`
  and `PASSWORD` are). This is a recorded limit, not a claim of complete obfuscation
  coverage.
- The heredoc reader reads a single-line body. A multi-line body (a PEM block, a
  certificate) is not read as a value.
