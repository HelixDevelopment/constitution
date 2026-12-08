# D20 jail and exec verifier (companion doc, §11.4.18)

Files: `scripts/testing/d20_jail.py`, `scripts/testing/d20_verifier.py`, `scripts/testing/live_claude_matrix.py`,
`scripts/testing/summarize_matrix_run.py`, `scripts/multitrack/lib/roster.sh`.

Purpose: operator decision D20 (2026-12-03) forbids touching or running the native `claude1..claude5` aliases.
The matrix harness enforces it structurally: every child runs in a bubblewrap jail (`--clearenv`, `--unshare-pid`, an
allowlist of mounts; the native dirs and the real binary do not exist inside it), under `strace -ff`; the verifier reads
the kernel trace and raises a breach for any exec outside the allowlist or a real-claude run beyond `--version`.
Threat boundary: `docs/qa/claude_live/THREAT_BOUNDARY.md`.

Run (host self-tests, fake binaries only, no model call):

    python3 -I scripts/testing/test_live_claude_matrix.py
    python3 -I scripts/testing/test_live_claude_matrix_jail.py
    python3 -I scripts/testing/test_d20_jail.py
    python3 -I scripts/testing/test_d20_verifier.py
    python3 -I scripts/testing/test_live_claude_matrix_mutations.py   # paired mutants; slow
    python3 -I scripts/testing/summarize_matrix_run.py [--mutations-output FILE]  # the numbers to quote

Exit codes of `live_claude_matrix.py`: 0 clean, 1 a FAIL, 2 BLIND or preflight failure, 3 D20 breach (run halted).
Running the real matrix runs `claude --version` (C1) and needs the conductor or operator (OD-4); it is not part of the
self-tests. C2..C4 stay SKIP(needs_operator_approval) until OD-1/OD-2 are decided.
Honest boundary: no `--unshare-net` (OD-7); reads through fds inherited from outside the jail are not seen.
