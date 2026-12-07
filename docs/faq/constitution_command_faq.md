# Constitution Command FAQ — real questions about `/constitution`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T22:17:37Z |
| Status | active |
Questions users actually ask about `scripts/constitution_cmd/`. Reference detail is in
[`../manuals/constitution_command_manual.md`](../manuals/constitution_command_manual.md);
walkthroughs in [`../guides/constitution_command_guide.md`](../guides/constitution_command_guide.md).

---

**`/constitution update` said "check" and changed nothing. Did it fail?**

No — that is the designed default. `update` without flags runs `--check`, which reports whether an
update exists and applies nothing. The dispatcher never applies an update: applying is a decision,
and the decision belongs to `scripts/update_constitution.sh`, which you run directly. Exit 0 from
`update --check` means "checked successfully", not "updated".

---

**Why is the exit code 3 and not 1 when a subcommand fails?**

Because "the tool is not installed here" and "the tool ran and failed" have different remedies.
Exit 1 is a failure; exit 3 is a **missing delegated tool** (the sibling script is absent, a helper
is missing, or an interactive route has no controlling terminal). Exit 124 is a **timeout**. A
caller that collapsed all three into "non-zero" would retry a timeout, ignore a missing install, and
misread a real failure — so they are kept distinct.

---

**`extensions add` exited 3 immediately and printed nothing useful. Why?**

That route always reaches an engine prompt on `/dev/tty`, and the dispatcher deliberately does not
forward `--yes` — a wrapper must not consent on the operator's behalf. With no controlling terminal
it refuses at once rather than hanging or defaulting. Run it from an interactive shell. If you are
inside a pipeline or a captured subshell, there is no tty to answer on, and refusing is the honest
outcome.

---

**The prompt appeared but my answer was ignored, and then it timed out. What happened?**

A prompt that reads `/dev/tty` inside a plain `timeout` can be stopped by `SIGTTIN`, because
`timeout` and its child are not in the terminal's foreground process group. That was measured, not
theorised, and it is why these routes run under `timeout --foreground`. If you still see it, your
`timeout` is not honouring `--foreground` (uutils builds have differed); the workaround is to run
the engine directly rather than through a captured wrapper.

---

**`anchors 11.4.236` prints nothing. Is the anchor missing?**

`anchors` takes the numeric part only: `constitution_cmd.sh anchors 236` prints the block for
`11.4.236`. The argument must match `^[0-9]{1,3}(\.[0-9]+)?$` — `11.4.236` is rejected with exit 2
because it is a full id, not the `N` the subcommand expects. A rejected argument prints the reason
on stderr; use that rather than guessing.

---

**Why does `--args-file` refuse my temp file?**

The path must be **exactly** `<dir>/constitution_args_<id>.txt`, where `dir` is `/tmp` or `$TMPDIR`
(absolutely, no extra components, no `..`) and `id` is 8–64 characters of `[a-z0-9]`. The verifier
opens it `O_NOFOLLOW` relative to a directory fd, requires a regular file with exactly one link,
owner equal to the caller, within a size cap, and re-checks the same inode before deleting it.

That strictness is the point: the file is deleted after use, so a loose path would let a caller name
any file on the system for deletion. A file in a subdirectory, a symlink, or a name with uppercase
characters is refused — not because those are dangerous in themselves, but because the strict shape
is what makes the deletion safe.

It is deleted after use. If you need it again, write it again.

---

**My text disappeared or was truncated. Why?**

At most **8000 characters** are used; longer input is refused with exit 2. That cap exists so a
single argument cannot blow a delegated tool's budget. Split long input, or pass it to the
underlying engine directly.

---

**Control characters in my argument were rejected. Why so strict?**

A control character in a dispatcher's argv is either an accident or an attempt to smuggle a
separator past the argument allow-list. There is no legitimate use worth supporting, so the check
runs on every argument before dispatch and refuses with exit 2. Strip the character (usually a stray
newline from a copy-paste) and retry.

---

**`gates run` timed out. Is the gate broken?**

Possibly, but the timeout tells you only that it did not finish inside the budget
(`CONSTITUTION_CMD_GATE_TIMEOUT`, default 120 s, 1–600). Exit 124 is a timeout, not a verdict about
the gate. Run the gate directly (`bash scripts/gates/<name>.sh`) to see it unbounded, and raise the
budget only if you have established the gate legitimately needs longer. Raising a timeout to hide a
hang converts a visible stall into an invisible one.

---

**`extensions` reports `--yes` is not accepted. Can I consent anyway?**

Not through the dispatcher, and that is deliberate. Environment consent flags that the delegated
engine itself honours still work — the dispatcher simply does not manufacture consent by forwarding
a flag on the caller's behalf. Consent recorded by the operator, in the operator's own environment,
is different from a wrapper assuming it.

---

**Does `/constitution` reach the network?**

Not on its own. It has no network code. `update` may fetch, because the delegated
`update_constitution.sh` chooses to; `doctor` and `wiring` are read-only; the interactive extension
routes contact nothing until the delegated engine does.

---

**Why is the delegated output sometimes redacted mid-line?**

Because it passed through the credential-shape redactor (§11.4.10). It replaces private-key blocks,
`ghp_…`, `glpat-…`, `sk-…`, `AKIA…`, `Bearer …`, `TOKEN=`/`SECRET=`/`PASSWORD=`/`API_KEY=`
assignments, URL userinfo and a set of provider token shapes with `[REDACTED]` before the text
reaches your transcript. A tool that prints a credential has already leaked it; the redactor stops
it reaching the record as well. If you need the raw value you are debugging the wrong layer — read
the credential's variable name, not its value.

---

**`constitution_cmd.sh` inside another git repository behaves oddly. Why?**

The dispatcher clears the caller's repository-locating `GIT_*` variables before doing anything, so
the tree it measures is the one on disk rather than the one your shell was inside. That is a
deliberate hermeticity measure: a shim invoked from an unrelated checkout must not measure that
checkout. If you *wanted* it to measure your repository, invoke the underlying engine with an
explicit path.

---

**`status` says the version is X but my checkout is at Y. Which is right?**

`status` reports the **pinned version** and the **latest local release tag** — two different facts
about the tree, not one fact about your HEAD. A checkout can be ahead of the pinned version and
behind the newest tag. Read the three lines separately; they are not a single claim.
