"""Paired 1.1 mutation test for the transport chaos suite: every mutation of base.py must make it FAIL.

Purpose:
  A test suite is only evidence if it can FAIL (anchor 1.1, 11.4.115(F), 11.4.201). This runner copies the
  `issue_sync` package into a temporary directory, runs `test_transport_chaos.py` against the UNMUTATED copy
  (the control needle: it must PASS, so a later failure is attributable to the mutation and not to a broken
  harness), then applies one mutation at a time to the copy and requires the suite to FAIL for every one.
  Mutations cover exactly the behaviours the suite claims: the terminal `rate_limited` identity, the
  non-HTTP/truncated reply classification, the no-retry rule for an ambiguous write, the redirect refusal,
  the Retry-After gate on 403, and the malformed-body classification.

Usage:
  `python3 scripts/issue_sync/tests/test_transport_chaos_mutation.py [-v]`. No other options, no network.

Inputs:
  The real `scripts/issue_sync` package, copied; nothing external.

Outputs:
  One line per mutation (`KILLED <id>` / `SURVIVED <id>`), a summary, and exit 0 only when the unmutated
  control PASSES and every mutation is KILLED. A survivor is a finding: it means a claimed behaviour is
  not actually covered.

Side-effects:
  A temporary copy of the package under `tempfile.mkdtemp()`; removed at exit. No repository file is touched
  (the live tree is never mutated).

Dependencies:
  Python standard library (the suite it drives needs `openssl`, which the suite itself skips without).

Cross-references:
  docs/scripts/test_transport_chaos_mutation.md; scripts/issue_sync/tests/test_transport_chaos.py;
  docs/scripts/base.md; Constitution.md 1.1, 11.4.115(F), 11.4.201(1) and 11.4.274.
"""
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
PKG_PARENT = os.path.abspath(os.path.join(HERE, "..", ".."))
SUITE = "test_transport_chaos.py"

# (id, description, anchor-text, replacement) -- each anchor occurs EXACTLY once; a mutation that cannot be
# applied is a harness error (never silently skipped), because a skipped mutation proves nothing.
MUTATIONS = [
    ("no-rate-limited-identity",
     "a spent 429 budget returns a bare status instead of the documented rate_limited error",
     '                    if e.code == 429:\n                        raise AdapterError("rate_limited", 429) from e\n',
     '                    if e.code == 429:\n                        pass\n'),
    ("no-httpexception-classification",
     "a non-HTTP or truncated reply escapes as a raw http.client exception, outside the transport's vocabulary",
     '            except http.client.HTTPException as e:\n',
     '            except ():\n'),
    ("retry-ambiguous-write",
     "an ambiguous POST is retried like a read, so a create that may have landed is re-sent",
     '                if method == "POST" and not _pre_send(e):\n                    raise AdapterError(\n                        "network_ambiguous_write"\n                    ) from e',
     '                if False:\n                    raise AdapterError(\n                        "network_ambiguous_write"\n                    ) from e'),
    ("follow-redirect",
     "a 3xx is returned as a status instead of refused (the token would travel with the follow)",
     '                if 300 <= e.code < 400:\n',
     '                if False:\n'),
    ("retry-403-without-retry-after",
     "403 is retried unconditionally, ignoring the Retry-After gate",
     'e.code == 429 or e.headers.get("Retry-After")',
     'e.code in (429, 403)'),
    ("malformed-body-is-success",
     "a 2xx whose body is not JSON is reported as success instead of malformed_body",
     '                        raise AdapterError(\n                            "malformed_body", r.status\n                        ) from None',
     '                        return r.status, dict(r.headers), None'),
]


def run_suite(scripts_dir):
    """Run the chaos suite from `scripts_dir` (its own sys.path trick resolves `issue_sync` from there)."""
    p = subprocess.run([sys.executable, os.path.join(scripts_dir, "issue_sync", "tests", SUITE)],
                       cwd=scripts_dir, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=600, check=False)
    return p.returncode, p.stdout.decode("utf-8", "replace")


def main(argv):
    verbose = "-v" in argv
    root = tempfile.mkdtemp(prefix="jev-chaos-mut-")
    try:
        scripts = os.path.join(root, "scripts")
        os.makedirs(scripts)
        shutil.copytree(os.path.join(PKG_PARENT, "issue_sync"), os.path.join(scripts, "issue_sync"),
                        ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        # the package loads scripts/net/py_encoding.py by a path relative to its parent: copy that sibling too
        shutil.copytree(os.path.join(PKG_PARENT, "net"), os.path.join(scripts, "net"),
                        ignore=shutil.ignore_patterns("__pycache__", "*.pyc"))
        base = os.path.join(scripts, "issue_sync", "adapters", "base.py")
        with open(base) as fh:
            control = fh.read()

        # CONTROL NEEDLE (11.4.273): the harness must be able to PASS the unmutated tree, otherwise every
        # "the mutation was killed" claim below is an artefact of a broken runner.
        rc, out = run_suite(scripts)
        if rc != 0:
            print(f"HARNESS-BROKEN: the unmutated control did not pass (rc={rc}); a mutation result would prove nothing")
            if verbose:
                print(out)
            return 2
        print("CONTROL pass (unmutated suite green)")

        survivors = []
        for mid, why, anchor, repl in MUTATIONS:
            text = control
            if text.count(anchor) != 1:
                print(f"HARNESS-BROKEN: anchor for {mid} occurs {text.count(anchor)} times")
                return 2
            with open(base, "w") as fh:
                fh.write(text.replace(anchor, repl, 1))
            rc, out = run_suite(scripts)
            if rc == 0:
                survivors.append(mid)
                print(f"SURVIVED {mid} -- {why}")
                if verbose:
                    print(out)
            else:
                print(f"KILLED   {mid} -- {why}")
            with open(base, "w") as fh:
                fh.write(control)
        print(f"mutations={len(MUTATIONS)} killed={len(MUTATIONS) - len(survivors)} survived={len(survivors)}")
        return 0 if not survivors else 1
    finally:
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
