"""CLI tests. Tier A: refusal rules (no live mode exists: F2/F14), the whole default run with an injected RECORDING
runner (no process started), the credential-read instrument (a control-needled audit hook: the harness opens no
file under any kimi home's credentials/), tripwire and honesty guards (reviewer R05-R07). Tier B (KM_TIER_B=1):
an end-to-end run in the real sandbox with a FAKE kimi and a FIXTURE account home (never the real one, F4)."""
import contextlib
import hashlib
import json
import os
import pathlib
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from kimi_matrix import cli, collect as C, oracles as O  # noqa: E402

FX = pathlib.Path(__file__).resolve().parent / "fixtures" / "kimi_matrix"
CRED_NAME = "kimi-code-env-0000000000000000.json"
CRED_TEXT = json.dumps({"access_token": "a.b.c", "expires_at": 4000000000})
HOSTCFG = """default_model = "kimi-code/k3"
[providers."managed:kimi-code"]
type = "kimi"
api_key = "sk-SHOULD-NEVER-LEAVE-1234567890"
base_url = "https://api.kimi.ai/coding/v1"
[providers."managed:kimi-code".oauth]
storage = "file"
key = "oauth/kimi-code-env-0000000000000000"
oauth_host = "https://auth.kimi.ai"
[[hooks]]
event = "PreToolUse"
command = "bash /x/jev-gate.sh"
[mcp_servers.jev]
command = "python3"
"""


def make_acct(root, siblings=(".kimi-code-kimi1",)):
    acct = pathlib.Path(root, "acct")
    k = acct / ".kimi-code"
    (k / "bin").mkdir(parents=True)
    (k / "credentials").mkdir()
    (k / "config.toml").write_text(HOSTCFG)
    (k / "region").write_text("global")
    (k / "credentials" / CRED_NAME).write_text(CRED_TEXT)
    for s in siblings:  # planted sibling homes with their own credential (must never be read)
        (acct / s / "credentials").mkdir(parents=True)
        (acct / s / "config.toml").write_text(HOSTCFG)
        (acct / s / "credentials" / CRED_NAME).write_text(CRED_TEXT)
    trap = k / "bin" / "kimi"
    trap.write_text("#!/bin/sh\nexit 97\n")
    trap.chmod(0o755)
    return acct


def probe_out(argv):
    acct = argv[argv.index("--bind") + 2]
    nd = f"{acct}/{C.NEEDLE_DIR}"
    return ("IFACES=lo,\nENV=" + ",".join(sorted(C.ALLOW_ENV)) + ",\n"
            f"SOCKS={nd}/{C.NEEDLE_SOCK},\nCREDS={nd}/credentials/{C.NEEDLE_CRED},\n"
            f"MOUNTS=/,/dev,/dev/pts,/etc,{acct},/proc,/tmp,/usr,\nPIDS=4\nSID=1\n")


GOOD_SIDE = ("HOST=kmsandbox\nGETPID=OK\nKEYCTL=EPERM\nADDKEY=EPERM\nUSERNS=ENOSPC\nCGROUP=0::/\n"
             "PROC_KEYS=0\nPROC_KEY_USERS=0\nABSTRACT_UNIX=0\n")


def resolve_out(argv, classes=None):
    toks = argv[argv.index(C.RESOLVE_MARK) + 1:]
    if classes is None:
        classes = ["lit" if i == 0 or t.startswith("/") else "flag" if t.startswith("-") else "bare"
                   for i, t in enumerate(toks)]
    return "".join(f"R{i}={c}\n" for i, c in enumerate(classes))


def is_kimi(argv):
    return C.PY_PROBE_MARK not in argv and C.RESOLVE_MARK not in argv and "/bin/sh" not in argv


def fixture_of(argv):
    return pathlib.Path(argv[argv.index("--bind") + 1])


def run_name_of(argv):
    return argv[argv.index("--chdir") + 1].rsplit("/", 1)[-1]


class Recorder:
    """Stands in for subprocess.run: records argv and answers with real captured shapes. Starts nothing.
    Dispatch: side-channel probe (python3 mark) -> GOOD_SIDE; resolver (km_resolve mark) -> R lines; /bin/sh probe ->
    the stage-1 shape; anything else is a kimi call."""
    def __init__(self, resolve=None):
        self.calls = []
        self.resolve = resolve

    def kimi_calls(self):
        return [a for a, _ in self.calls if is_kimi(a)]

    def __call__(self, argv, **kw):
        self.calls.append((list(argv), kw))
        if C.PY_PROBE_MARK in argv:
            return subprocess.CompletedProcess(argv, 0, GOOD_SIDE, "")
        if C.RESOLVE_MARK in argv:
            return subprocess.CompletedProcess(argv, 0, resolve_out(argv, self.resolve(argv) if self.resolve else None), "")
        if "/bin/sh" in argv:
            return subprocess.CompletedProcess(argv, 0, probe_out(argv), "")
        args = argv[len(argv) - argv[::-1].index(C.BIN_VIEW):]  # after the LAST BIN_VIEW (the first is the --file target)
        sub = args[0] if args else ""
        out = {"--version": "v291_version.out", "doctor": "v291_doctor_host_snapshot.out", "provider": "v291_provider_list_host_snapshot.out",
               "acp": "v291_acp_initialize.out", "-p": "v291_p_no_credential.out"}.get(sub)
        return subprocess.CompletedProcess(argv, 1 if sub == "-p" else 0, (FX / out).read_text() if out else "", "")


class CredentialOpenInstrument:
    """Audit-hook instrument: records every open() of a path containing '/credentials/' under `root`.
    Proven able to see (positive control) before it is trusted to report zero."""
    _active = None

    def __init__(self, root):
        self.root = os.path.realpath(root)
        self.seen = []

    @staticmethod
    def _hook(event, args):
        inst = CredentialOpenInstrument._active
        if inst is None or event != "open" or not args or not isinstance(args[0], (str, bytes, os.PathLike)):
            return
        p = os.fsdecode(args[0])
        rp = os.path.realpath(p) if os.path.isabs(p) else os.path.realpath(os.path.join(os.getcwd(), p))
        if rp.startswith(inst.root + os.sep) and "/credentials/" in rp:
            inst.seen.append(rp)

    @contextlib.contextmanager
    def watching(self):
        CredentialOpenInstrument._active = self
        try:
            yield self
        finally:
            CredentialOpenInstrument._active = None


sys.addaudithook(CredentialOpenInstrument._hook)


class Env(unittest.TestCase):
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_"))
        self.acct = make_acct(self.t)
        self.repo = self.t / "repo"
        (self.repo / "docs" / "qa").mkdir(parents=True)

    def tearDown(self):
        shutil.rmtree(self.t)

    def main(self, *argv, runner=None):
        return cli.main(list(argv), runner=runner or Recorder(), acct=str(self.acct), repo_root=self.repo, scratch_base=str(self.t))


class TierARefusals(Env):
    # oracle: SPECIFIED (requirement F2/F14 hand-stated: each live/spend flag set must exit 3, run nothing, create no evid dir; literals in the test, not computed by cli)
    def test_no_live_mode_exists(self):  # F2/F14: every live/spend flag is refused, nothing runs
        e = str(self.t / "e")
        tok = self.t / "tok"
        tok.write_text("anything")
        sha = hashlib.sha256((self.acct / ".kimi-code" / "bin" / "kimi").read_bytes()).hexdigest()
        for argv in (["--live"], ["--budget", "1"], ["--live", "--budget", "1"], ["--approval", str(tok)],
                     ["--pin-sha", sha], ["--live", "--budget", "1", "--approval", str(tok), "--pin-sha", sha],
                     ["--live", "--budget", "0"]):
            r = Recorder()
            self.assertEqual(self.main(*argv, "--evid-dir", e, runner=r), 3, argv)
            self.assertEqual(r.calls, [], argv)
            self.assertFalse(pathlib.Path(e).exists(), argv)
        self.assertTrue(tok.exists())

    # oracle: SPECIFIED (required refusal wording ('blocked by design', 'operator decision') is fixed text in the test, not read from cli)
    def test_refusal_names_the_operator_decision(self):
        err = self.t / "err"
        with open(err, "w") as f, contextlib.redirect_stderr(f):
            self.main("--live", "--budget", "1", "--evid-dir", str(self.t / "e"))
        text = err.read_text()
        self.assertIn("blocked by design", text)
        self.assertIn("operator decision", text)

    # oracle: SPECIFIED (hand-stated rule: --budget 0 is not refused (rc!=3), -1 is refused rc 3, non-numeric raises SystemExit)
    def test_budget_zero_explicit_allowed_and_junk_refused(self):
        self.assertNotEqual(self.main("--budget", "0", "--evid-dir", str(self.t / "e")), 3)
        self.assertEqual(self.main("--budget", "-1", "--evid-dir", str(self.t / "e2")), 3)
        with self.assertRaises(SystemExit):
            self.main("--budget", "x")

    # oracle: SPECIFIED (requirement F14 says forgeable approval API must not exist; asserted by absence of two named attributes)
    def test_no_approval_token_api(self):  # F14: no forgeable "approval" remains in the code
        self.assertFalse(hasattr(cli, "approval_text"))
        self.assertFalse(hasattr(cli, "live_k4"))

    # oracle: SPECIFIED (hand-stated rule: override without --evid-dir, or with one inside docs/qa, must exit 3)
    def test_override_needs_evid_dir_outside_docs_qa(self):
        self.assertEqual(self.main("--kimi-home", str(self.acct / ".kimi-code")), 3)
        self.assertEqual(self.main("--bin", "/x/kimi", "--evid-dir", str(self.repo / "docs" / "qa" / "x")), 3)

    # oracle: SPECIFIED (hand-stated rule: an existing evidence dir is refused with rc 3; the dir is created by the test itself)
    def test_evid_dir_must_be_new(self):
        e = self.t / "e"
        e.mkdir()
        self.assertEqual(self.main("--evid-dir", str(e)), 3)


class TierADefaultRun(Env):
    """Whatever target the CLI resolves, every planned kimi invocation is offline, credential-free, and runs the
    SEALED binary bytes; no file under any kimi home's credentials/ is ever opened (control-needled instrument)."""
    def setUp(self):
        super().setUp()
        self.rec = Recorder()
        self.ev = self.t / "evid"
        self.inst = CredentialOpenInstrument(self.acct)
        with self.inst.watching():
            open(self.acct / ".kimi-code" / "credentials" / CRED_NAME).close()  # positive control: must be seen
            self.control_seen = list(self.inst.seen)
            self.inst.seen.clear()
            self.rc = self.main("--evid-dir", str(self.ev), runner=self.rec)

    def summary(self):
        return json.loads((self.ev / "summary.json").read_text())

    # oracle: INVARIANT (never-opens-credentials property, with an audit-hook instrument independent of cli whose positive control (one seen open) is asserted first)
    def test_instrument_sees_and_harness_reads_no_credential(self):
        self.assertEqual(len(self.control_seen), 1, "control needle: the instrument must see a credential open")
        self.assertEqual(self.inst.seen, [], "the harness opened a credential file")

    # oracle: SPECIFIED (bwrap flag set (--unshare-net, --clearenv, seccomp, env == {PATH}) is hand-listed from the sandbox requirement and checked on the recorded argv, not generated by the test from cli)
    def test_every_invocation_offline_sandboxed_clean_env(self):
        self.assertTrue(self.rec.calls)
        for argv, kw in self.rec.calls:
            self.assertEqual(argv[0], "bwrap")
            self.assertIn("--unshare-net", argv)
            self.assertIn("--clearenv", argv)
            self.assertEqual(kw["env"], {"PATH": C.HOST_PATH})
            fds = kw["pass_fds"]
            self.assertEqual(fds[0], int(argv[argv.index("--file") + 1]))
            self.assertEqual(len(fds), 2 + len(C.EMPTIED_PROC))  # binary, seccomp program, emptied /proc files
            self.assertIn(int(argv[argv.index("--seccomp") + 1]), fds)
            for flag in ("--unshare-uts", "--unshare-cgroup-try", "--disable-userns"):
                self.assertIn(flag, argv)

    # oracle: INVARIANT (the real account binary path (built by the test from the fixture tree) must never appear in any recorded argv (F1))
    def test_account_binary_never_bound_by_path(self):  # F1
        real = str(self.acct / ".kimi-code" / "bin" / "kimi")
        for argv, _ in self.rec.calls:
            self.assertNotIn(real, argv)

    # oracle: SPECIFIED (hand-stated expectations: scratch homes removed, model_calls_made 0, network/credentials strings, planted api_key text absent, >=2 dropped config keys; the planted secret is the test's own literal)
    def test_no_fixture_held_a_credential_or_secret(self):
        homes = {argv[argv.index("--bind") + 1] for argv, _ in self.rec.calls}
        self.assertTrue(homes)
        for h in homes:
            self.assertFalse(pathlib.Path(h).exists(), "scratch homes are removed after the run")
        s = self.summary()
        self.assertEqual(s["model_calls_made"], 0)
        self.assertEqual(s["network"], "unshared for every kimi invocation")
        self.assertEqual(s["credentials_in_sandbox"], "never")
        self.assertNotIn("SHOULD-NEVER-LEAVE", (self.ev / "summary.json").read_text())
        self.assertGreaterEqual(s["snapshot"]["dropped"], 2)  # api_key and the hooks table are not in the allowlist
        self.assertNotIn("mcp_doc", s["snapshot"])

    # oracle: INVARIANT (no evidence file contains the account path (fixture path created by the test); masked sentinel string hand-stated)
    def test_evidence_never_names_the_account_home(self):  # the probe records acct paths; they are masked
        acct = str(self.acct)
        for f in self.ev.iterdir():
            self.assertNotIn(acct, f.read_text(), f.name)
        self.assertIn("<HOME>/" + C.NEEDLE_DIR + "/" + C.NEEDLE_SOCK, self.summary()["sandbox_probe"]["sockets"])

    # oracle: SPECIFIED (masking of '/h/u' on component boundaries is hand-written in the expected dict, ('/h/ux' untouched))
    def test_mask_is_whole_component(self):
        self.assertEqual(cli.mask_home({"a": ["/h/u/x", "/h/ux", "/h/u"]}, "/h/u"), {"a": ["<HOME>/x", "/h/ux", "<HOME>"]})

    # oracle: INVARIANT (the real credential file content equals the CRED_TEXT the test wrote, and tripwire reports unchanged: nothing mutated)
    def test_real_state_untouched(self):
        s = self.summary()
        self.assertEqual(s["real_state_tripwire"]["credential_unchanged"], True)
        self.assertEqual((self.acct / ".kimi-code" / "credentials" / CRED_NAME).read_text(), CRED_TEXT)

    # oracle: SPECIFIED (per-check verdict table (BLIND, PROVISIONAL, NEEDS_OPERATOR, rc 2) is hand-stated from the F2/F5/F6 requirements; per-file sha256 recomputed independently with hashlib)
    def test_verdicts(self):
        ch = self.summary()["checks"]
        self.assertEqual(ch["K0"]["verdict"], "BLIND")  # the trap binary is not a validated kimi
        for k in ("K1", "K2", "K8"):  # F6: real 2.9.1 shapes, but this binary is not validated -> not PASS
            self.assertEqual(ch[k]["verdict"], "PROVISIONAL", k)
            self.assertEqual(ch[k]["evidence"]["unvalidated_verdict"], "PASS", k)
        self.assertEqual(ch["K3"]["verdict"], "PROVISIONAL")  # F5
        self.assertEqual(ch["K4"]["verdict"], "NEEDS_OPERATOR")  # F2: live turn blocked by design
        self.assertEqual(ch["K5"]["verdict"], "NEEDS_OPERATOR")
        self.assertEqual(ch["K6"]["verdict"], "BLIND")  # the recorder writes no wire
        self.assertEqual(ch["K9"]["verdict"], "NEEDS_OPERATOR")  # credential content is operator-only
        self.assertEqual(ch["K10"]["evidence"]["siblings"], [".kimi-code-kimi1"])
        self.assertEqual(self.rc, 2)
        for k, v in ch.items():
            self.assertEqual(json.loads((self.ev / f"{k}.json").read_text()), v)
            self.assertEqual((self.ev / f"{k}.json.sha256").read_text().strip(), hashlib.sha256((self.ev / f"{k}.json").read_bytes()).hexdigest())

    # oracle: DERIVED (expected sha256 recomputed by hashlib over the fixture binary bytes, independent of cli's sealing code (F1))
    def test_evidence_names_the_sealed_bytes(self):  # F1: the recorded sha is the sha of the bytes that ran
        sha = hashlib.sha256((self.acct / ".kimi-code" / "bin" / "kimi").read_bytes()).hexdigest()
        s = self.summary()
        self.assertEqual((s["kimi_bin_sha256"], s["kimi_bin_source_sha256_at_seal"], s["kimi_bin_sealed"]), (sha, sha, True))
        self.assertEqual(s["checks"]["K0"]["evidence"]["sha256"], sha)

    # oracle: SPECIFIED (requirement R07: the flag must be True for an unvalidated binary; literal expectation)
    def test_binary_identity_conditional_flag(self):  # reviewer R07
        self.assertIs(self.summary()["binary_identity_conditional"], True)

    # oracle: SPECIFIED (three iterations (PASS x3, three doctor calls, three -p calls) is the hand-stated determinism requirement counted on the recorder's argv)
    def test_static_iterations_recorded(self):
        s = self.summary()
        self.assertEqual(s["checks"]["K1"]["iterations"], ["PASS"] * 3)  # what was MEASURED; the verdict is gated
        self.assertEqual(sum(1 for a in self.rec.kimi_calls() if a[-1] == "doctor"), 3)
        self.assertEqual(sum(1 for a in self.rec.kimi_calls() if "-p" in a), 3)

    # oracle: SPECIFIED (hand-stated call order R2-03: sh probe, python probe, then the first kimi call is --version)
    def test_probe_precedes_every_kimi_call(self):  # R2-03: the first two calls are the probe stages
        self.assertIn("/bin/sh", self.rec.calls[0][0])
        self.assertIn(C.PY_PROBE_MARK, self.rec.calls[1][0])
        self.assertTrue(is_kimi(self.rec.calls[2][0]))
        self.assertEqual(self.rec.calls[2][0][-1], "--version")

    # oracle: SPECIFIED (R2-04 requirement: exactly 3 in-sandbox resolver calls, each bwrap --unshare-net with python -I; counts and flags hand-stated)
    def test_resolution_runs_inside_the_sandbox_before_each_zero_call(self):  # R2-04
        res = [a for a, _ in self.rec.calls if C.RESOLVE_MARK in a]
        self.assertEqual(len(res), 3)  # the canary, once per iteration (this account has no jev in mcp.json)
        for a in res:
            self.assertEqual(a[a.index(C.RESOLVE_MARK) + 1:][:2], ["/usr/bin/python3", "-I"])
        for a in res:
            self.assertEqual(a[0], "bwrap")
            self.assertIn("--unshare-net", a)


class TierAValidatedShapes(Env):
    # oracle: SPECIFIED (R07 dual: a binary registered as validated yields flag False and PASS verdicts for K1/K2/K8; expectation hand-stated)
    def test_validated_binary_keeps_pass_and_flag_false(self):  # R07 dual: the flag is not constant
        sha = hashlib.sha256((self.acct / ".kimi-code" / "bin" / "kimi").read_bytes()).hexdigest()
        O.VALIDATED_BINARIES[sha] = "2.9.1"
        try:
            ev = self.t / "e"
            self.main("--evid-dir", str(ev))
        finally:
            del O.VALIDATED_BINARIES[sha]
        s = json.loads((ev / "summary.json").read_text())
        self.assertIs(s["binary_identity_conditional"], False)
        for k in ("K1", "K2", "K8"):
            self.assertEqual(s["checks"][k]["verdict"], "PASS", k)


class TierASiblings(Env):
    # oracle: SPECIFIED (L14: siblings are [.kimi-code-x], the sibling dir the test itself created next to the override home)
    def test_k10_siblings_of_the_target_home_only(self):  # L14: an override home's siblings, not the account's
        other = self.t / "other"
        kh = other / ".kimi-code"
        (kh / "credentials").mkdir(parents=True)
        (kh / "config.toml").write_text(HOSTCFG)
        (other / ".kimi-code-x").mkdir()
        ev = self.t / "e"
        self.main("--kimi-home", str(kh), "--evid-dir", str(ev))
        k10 = json.loads((ev / "K10.json").read_text())
        self.assertEqual(k10["evidence"]["siblings"], [".kimi-code-x"])


class TierANondeterminism(Env):
    # oracle: SPECIFIED (non-determinism requirement: PASS,FAIL,PASS iterations must give FAIL; the flap is injected by the test's runner at the 2nd doctor call)
    def test_flapping_check_fails(self):
        n = {"d": 0}
        base = Recorder()

        def flappy(argv, **kw):
            r = base(argv, **kw)
            if argv[-1] == "doctor":
                n["d"] += 1
                if n["d"] == 2:
                    return subprocess.CompletedProcess(argv, 1, r.stdout, "")
            return r
        ev = self.t / "e"
        self.main("--evid-dir", str(ev), runner=flappy)
        k1 = json.loads((ev / "K1.json").read_text())
        self.assertEqual((k1["verdict"], k1["iterations"]), ("FAIL", ["PASS", "FAIL", "PASS"]))


class TierAGuards(Env):
    def failed_probe(self, edit_sh=None, edit_py=None):
        base = Recorder()

        def leaky(argv, **kw):
            r = base(argv, **kw)
            if edit_py and C.PY_PROBE_MARK in argv:
                return subprocess.CompletedProcess(argv, 0, edit_py(r.stdout), "")
            if edit_sh and "/bin/sh" in argv and C.RESOLVE_MARK not in argv:
                return subprocess.CompletedProcess(argv, 0, edit_sh(r.stdout), "")
            return r
        ev = self.t / "e"
        rc = self.main("--evid-dir", str(ev), runner=leaky)
        return rc, json.loads((ev / "summary.json").read_text()), base

    def assert_nothing_ran(self, rc, s, base):  # R2-03: no kimi call at all, K0 --version included
        self.assertEqual(rc, 2)
        for k in ("K0", "K1", "K2", "K3", "K4", "K5", "K6", "K7", "K8", "K9", "K10"):
            self.assertEqual(s["checks"][k]["verdict"], "BLIND", k)
            self.assertIn("kimi was not run", s["checks"][k]["reason"], k)
        self.assertEqual(base.kimi_calls(), [])
        self.assertEqual([a for a, _ in base.calls if C.RESOLVE_MARK in a], [])
        self.assertEqual(s["kimi_version"], O.UNRECOGNISED)

    # oracle: SPECIFIED (F-B: failed probe leaves evidence exactly {probe_ok: False}; hand-stated dict, probe failure injected by the test)
    def test_failed_probe_evidence_is_closed(self):  # F-B: the probe dict stays in the summary, not in checks
        rc, s, base = self.failed_probe(edit_sh=lambda o: o.replace("SOCKS=", "SOCKS=/run/user/1000/bus,"))
        for k in ("K0", "K1", "K2", "K6", "K7", "K8"):
            self.assertEqual(s["checks"][k]["evidence"], {"probe_ok": False}, k)
        self.assertIn("ok", s["sandbox_probe"])

    # oracle: INVARIANT (never-run-kimi-after-failed-probe: all checks BLIND, zero kimi calls, rc 2; leak injected by the test (extra socket path))
    def test_failed_sandbox_probe_runs_no_kimi_call(self):
        self.assert_nothing_ran(*self.failed_probe(edit_sh=lambda o: o.replace("SOCKS=", "SOCKS=/run/user/1000/bus,")))

    # oracle: INVARIANT (never-run-kimi-after-failed-side-channel-probe: same invariant, leak injected by flipping KEYCTL=EPERM to OK)
    def test_failed_side_channel_probe_runs_no_kimi_call(self):
        self.assert_nothing_ran(*self.failed_probe(edit_py=lambda o: o.replace("KEYCTL=EPERM", "KEYCTL=OK")))

    # oracle: SPECIFIED (R2-08: a crashing runner must give rc 2 and 'no verdict is claimed' text; both literal)
    def test_unexpected_error_is_exit_2(self):  # R2-08
        def boom(argv, **kw):
            raise RuntimeError("instrument exploded")
        err = self.t / "err"
        with open(err, "w") as f, contextlib.redirect_stderr(f):
            self.assertEqual(self.main("--evid-dir", str(self.t / "e"), runner=boom), 2)
        self.assertIn("no verdict is claimed", err.read_text())

    # oracle: SPECIFIED (R2-10: empty --approval/--pin-sha must exit 3 with no runner calls; literal expectation)
    def test_empty_flag_values_refused(self):  # R2-10
        for argv in (["--approval", ""], ["--pin-sha", ""]):
            r = Recorder()
            self.assertEqual(self.main(*argv, "--evid-dir", str(self.t / "e"), runner=r), 3, argv)
            self.assertEqual(r.calls, [], argv)

    # oracle: SPECIFIED (R2-11: when the re-hash differs (patched to zeros by the test) K0 must be BLIND with the 'changed between hashing and sealing' reason)
    def test_sealed_sha_mismatch_is_blind(self):  # R2-11
        orig = C.sha_path_nofollow
        C.sha_path_nofollow = lambda p: "0" * 64
        try:
            ev = self.t / "e"
            self.main("--evid-dir", str(ev))
        finally:
            C.sha_path_nofollow = orig
        k0 = json.loads((ev / "K0.json").read_text())
        self.assertEqual(k0["verdict"], "BLIND")
        self.assertIn("changed between hashing and sealing", k0["reason"])

    def wire_writer(self, plant):
        base = Recorder()

        def runner(argv, **kw):
            if is_kimi(argv) and "-p" in argv:
                plant(fixture_of(argv) / ".kimi-code", run_name_of(argv))
            return base(argv, **kw)
        ev = self.t / "e"
        self.main("--evid-dir", str(ev), runner=runner)
        return json.loads((ev / "summary.json").read_text())

    @staticmethod
    def wire(kh, run_name, n, extra=""):
        d = kh / "sessions" / f"wd_{run_name}_0c1e" / f"session_{n}" / "agents" / "main"
        d.mkdir(parents=True)
        (d / "wire.jsonl").write_text(json.dumps({"type": "metadata", "created_at": 4000000000000}) + "\n" + extra)
        return d / "wire.jsonl"

    # oracle: SPECIFIED (F-D: a mode-000 sessions dir (made by the test) must give BLIND/'unreadable' for K6,K7 and leave no kmrun_* dirs; literals)
    def test_unreadable_session_tree_is_blind_and_cleaned(self):  # F-D: EACCES is a refusal, cleanup still runs
        locked = []

        def plant(kh, rn):
            self.wire(kh, rn, "a")
            d = kh / "sessions"
            os.chmod(d, 0)
            locked.append(d)
        s = self.wire_writer(plant)
        self.assertTrue(locked)
        for k in ("K6", "K7"):
            self.assertEqual(s["checks"][k]["verdict"], "BLIND", k)
            self.assertEqual(s["checks"][k]["evidence"]["refused"], "unreadable", k)
        self.assertEqual(sorted(p.name for p in self.t.glob("kmrun_*")), [])  # the mode-000 tree was removed

    # oracle: SPECIFIED (F-D: a socket inode planted at the hook log path must give BLIND/'not_a_regular_file'; hand-stated pair)
    def test_socket_hook_log_is_blind(self):  # F-D: a socket where a file is expected is refused, not a crash
        def plant(kh, rn):
            self.wire(kh, rn, "a")
            log = kh.parent / C.CANARY_HOOK_LOG
            log.unlink(missing_ok=True)
            os.mknod(log, stat.S_IFSOCK | 0o600)  # a socket inode: bind() is capped at 108 bytes of path, mknod is not
        s = self.wire_writer(plant)
        for k in ("K6", "K7"):
            self.assertEqual((s["checks"][k]["verdict"], s["checks"][k]["evidence"]["refused"]), ("BLIND", "not_a_regular_file"), k)
        self.assertEqual(sorted(p.name for p in self.t.glob("kmrun_*")), [])

    # oracle: SPECIFIED (kills mutant N11: two own session wires must yield BLIND with the 'more than one own session wire' reason)
    def test_two_own_wires_are_blind(self):  # kills N11
        s = self.wire_writer(lambda kh, rn: (self.wire(kh, rn, "a"), self.wire(kh, rn, "b")))
        for k in ("K6", "K7"):
            self.assertEqual(s["checks"][k]["verdict"], "BLIND", k)
            self.assertIn("more than one own session wire", s["checks"][k]["reason"], k)

    # oracle: INVARIANT (host never opens a planted symlink target: an independent OpenWitness (control needle seen first, count 1) must count 0 opens; BLIND/'symlink' hand-stated)
    def test_planted_symlinks_never_followed(self):  # R2-01: kimi plants links at a host secret; nothing is read
        secret = self.t / "host_secret.txt"
        secret.write_text("KIMI_EXFIL_SECRET_NEEDLE")
        planted = []

        def plant(kh, rn):
            d = kh / "sessions" / f"wd_{rn}_0c1e" / "session_x" / "agents" / "main"
            d.mkdir(parents=True)
            (d / "wire.jsonl").symlink_to(secret)
            (kh.parent / C.CANARY_HOOK_LOG).unlink(missing_ok=True)
            (kh.parent / C.CANARY_HOOK_LOG).symlink_to(secret)
            planted.append(d)
        sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "fixtures"))
        from kimi_matrix_witness import OpenWitness
        w = OpenWitness(str(secret))
        try:
            open(secret).close()  # positive control: the witness must see one open
            self.assertEqual(w.count(), 1, "control needle: the witness must see an open")
            s = self.wire_writer(plant)
            opens = w.count()
        finally:
            w.close()
        self.assertEqual(len(planted), 3)
        self.assertEqual(opens, 0, "the host followed a planted symlink")
        for k in ("K6", "K7"):
            self.assertEqual(s["checks"][k]["verdict"], "BLIND", k)
            self.assertEqual(s["checks"][k]["evidence"]["refused"], "symlink", k)

    def k7_with_resolution(self, jev_classes):
        (self.acct / ".kimi-code" / "mcp.json").write_text(json.dumps({"mcpServers": {"jev": {"command": "/opt/jev/jevsrv"}}}))
        base = Recorder(resolve=lambda a: (jev_classes if a[a.index(C.RESOLVE_MARK) + 1] == "/opt/jev/jevsrv" else None))

        def runner(argv, **kw):
            if is_kimi(argv) and "-p" in argv:
                self.wire(fixture_of(argv) / ".kimi-code", run_name_of(argv), "a",
                          json.dumps({"type": "mcp.tools_discovered", "serverName": C.CANARY_MCP}) + "\n")
            return base(argv, **kw)
        ev = self.t / "e"
        self.main("--evid-dir", str(ev), runner=runner)
        return json.loads((ev / "K7.json").read_text())

    # oracle: SPECIFIED (R2-04: resolver class 'no' injected by the test must give effective BLIND with resolution ['no'])
    def test_k7_unresolved_in_sandbox_is_blind(self):  # R2-04: decided inside the sandbox, never by listing host dirs
        k7 = self.k7_with_resolution(["no"])
        self.assertEqual((O.effective_verdict(k7), k7["evidence"]["resolution"]), ("BLIND", ["no"]))

    # oracle: SPECIFIED (dual of the BLIND case: resolver class 'lit' with no wire discovery event must give effective FAIL; literal pair)
    def test_k7_resolved_in_sandbox_but_not_loaded_is_fail(self):  # the dual: FAIL stays reachable
        k7 = self.k7_with_resolution(["lit"])  # unvalidated binary: the FAIL is shape-gated to PROVISIONAL
        self.assertEqual((O.effective_verdict(k7), k7["evidence"]["resolution"]), ("FAIL", ["lit"]))

    # oracle: SPECIFIED (R2-03 at API seam: IsolationNotProven raised before proof and again for plan() after proof; no runner calls before; hand-stated sequence)
    def test_run_refuses_kimi_before_probe_and_tainted_fixtures(self):  # R2-03 at the API seam
        r = cli.Run(cli.parse(["--evid-dir", str(self.t / "e")]), Recorder(), str(self.acct), str(self.t))
        try:
            fh = r.fixture("x")
            p = r.plan(fh)
            with self.assertRaises(cli.IsolationNotProven):
                r.kimi(p, ["--version"], "test")
            self.assertEqual(r.runner.calls, [])
            r.isolation_proven = True
            r.kimi(p, ["--version"], "test")
            with self.assertRaises(cli.IsolationNotProven):
                r.plan(fh)
        finally:
            r.cleanup()

    # oracle: INVARIANT (closed-vocabulary invariant: a unique needle injected into every kimi output/wire/error channel by the test never appears in any evidence file)
    def test_kimi_text_never_reaches_evidence(self):  # closed vocabulary: kimi output is never copied verbatim
        needle = "KIMI_EXFIL_9f3a"
        base = Recorder()

        def noisy(argv, **kw):
            r = base(argv, **kw)
            if is_kimi(argv):
                if argv[-1] == "--version":
                    return subprocess.CompletedProcess(argv, 0, f"kimi {needle}\n", needle)
                return subprocess.CompletedProcess(argv, r.returncode, r.stdout + "\n" + needle + "\n", needle)
            return r

        def plant(kh, rn):
            self.wire(kh, rn, "a", json.dumps({"type": "mcp.tools_discovered", "serverName": needle}) + "\n"
                      + json.dumps({"type": "error", "message": needle, "code": needle}) + "\n")

        def runner(argv, **kw):
            if is_kimi(argv) and "-p" in argv:
                plant(fixture_of(argv) / ".kimi-code", run_name_of(argv))
            return noisy(argv, **kw)
        ev = self.t / "e"
        self.main("--evid-dir", str(ev), runner=runner)
        self.assertTrue(base.kimi_calls())
        for f in ev.iterdir():
            self.assertNotIn(needle, f.read_text(), f.name)

    def tripped(self, path, change):
        base = Recorder()

        def toucher(argv, **kw):
            if argv[-1] == "doctor":
                change(path)
            return base(argv, **kw)
        ev = self.t / "e"
        rc = self.main("--evid-dir", str(ev), runner=toucher)
        return rc, json.loads((ev / "summary.json").read_text())

    # oracle: SPECIFIED (tripwire requirement: appending to config.toml mid-run (done by the test) must give tripwire all_unchanged False, TRIP FAIL, rc 1)
    def test_config_change_is_a_fail(self):
        cfg = self.acct / ".kimi-code" / "config.toml"
        rc, s = self.tripped(cfg, lambda p: p.write_text(p.read_text() + "\n# changed\n"))
        self.assertFalse(s["real_state_tripwire"]["all_unchanged"])
        self.assertEqual((s["checks"]["TRIP"]["verdict"], rc), ("FAIL", 1))

    # oracle: SPECIFIED (R05: modifying the credential file must set credential_unchanged False and give TRIP FAIL rc 1; mutation done by the test)
    def test_credential_change_is_a_fail(self):  # reviewer R05: the tripwire covers the credential (stat only)
        cred = self.acct / ".kimi-code" / "credentials" / CRED_NAME
        rc, s = self.tripped(cred, lambda p: p.write_text(CRED_TEXT + " "))
        self.assertIs(s["real_state_tripwire"]["credential_unchanged"], False)
        self.assertEqual((s["checks"]["TRIP"]["verdict"], rc), ("FAIL", 1))

    # oracle: SPECIFIED (a new file in credentials/ must flip credentials_dir_unchanged only, TRIP FAIL rc 1; hand-stated flag pair)
    def test_new_file_in_credentials_dir_is_a_fail(self):  # the tripwire lists the directory (stat only)
        rc, s = self.tripped(self.acct / ".kimi-code" / "credentials" / "refreshed.json", lambda p: p.write_text("{}"))
        self.assertIs(s["real_state_tripwire"]["credentials_dir_unchanged"], False)
        self.assertIs(s["real_state_tripwire"]["credential_unchanged"], True)
        self.assertEqual((s["checks"]["TRIP"]["verdict"], rc), ("FAIL", 1))

    # oracle: SPECIFIED (R06: with the credential removed and region marker written by the test, source must be the literal 'region marker (logged out)')
    def test_k3_logged_out_when_credential_absent(self):  # reviewer R06 (stat only, content never read)
        (self.acct / ".kimi-code" / "credentials" / CRED_NAME).unlink()
        (self.acct / ".kimi-code" / "region").write_text("mainland-cn")
        ev = self.t / "e"
        self.main("--evid-dir", str(ev))
        k3 = json.loads((ev / "K3.json").read_text())
        self.assertEqual(k3["evidence"]["source"], "region marker (logged out)")

    # oracle: SPECIFIED (with the credential present the source must be the literal 'configured oauth_host')
    def test_k3_logged_in_when_credential_present(self):
        ev = self.t / "e"
        self.main("--evid-dir", str(ev))
        self.assertEqual(json.loads((ev / "K3.json").read_text())["evidence"]["source"], "configured oauth_host")


class TierASourceAudit(unittest.TestCase):
    """Static half of the class instrument 'harness may reach a real provider or real credentials'. Control needle:
    the scanner must flag a planted snippet before its clean result on the harness is believed."""
    PATTERNS = (r"\burllib\b", r"\bhttp\.client\b", r"\brequests\b", r"\.connect\(", r"create_connection",
                r"net\s*=\s*True", r"--share-net", r"shutil\.copy", r"read_json_readonly\(", r"\bcredentials\b[^\n]*\.read_")

    def scan(self, text):
        return [p for p in self.PATTERNS if re.search(p, text)]

    # oracle: SPECIFIED (the scanner must flag >=4 of its patterns on a planted snippet that the test authored (control needle for the audit))
    def test_control_needle(self):
        planted = 'import urllib\nshutil.copyfile(kh / "credentials" / b, d)\nC.Plan(net=True)\ns.connect(x)\n'
        self.assertGreaterEqual(len(self.scan(planted)), 4)

    # oracle: INVARIANT (static never-reaches-network/credentials property: regex pattern list (hand-written in the test) finds nothing in cli.py/collect.py; positive control in test_control_needle)
    def test_cli_and_collect_clean(self):
        pkg = pathlib.Path(cli.__file__).parent
        for f in ("cli.py", "collect.py"):
            text = (pkg / f).read_text()
            if f == "collect.py":  # the read-only JSON helper is defined (not called) there
                text = text.replace("def read_json_readonly(", "def _defn(")
            self.assertEqual(self.scan(text), [], f)


def ints_and_needles(o, needles, path=()):
    if isinstance(o, dict):
        for k, v in o.items():
            yield from ints_and_needles(v, needles, path + (k,))
    elif isinstance(o, list):
        for x in o:
            yield from ints_and_needles(x, needles, path)
    elif isinstance(o, bool) or o is None:
        return
    elif isinstance(o, (int, float)):
        yield path, "number"
    elif isinstance(o, str) and any(n in o for n in needles):
        yield path, "needle"


class TierAHostileNumbers(Env):  # F-B end to end: numbers kimi chooses never reach a check's evidence file
    NEEDLES = ("173", "203", "987654")

    def run_hostile(self):
        base = Recorder()

        def runner(argv, **kw):
            r = base(argv, **kw)
            if not is_kimi(argv):
                return r
            if "doctor" in argv:
                return subprocess.CompletedProcess(argv, 173, r.stdout, "")
            if "provider" in argv:
                return subprocess.CompletedProcess(argv, 203, r.stdout, "")
            if "acp" in argv:
                return subprocess.CompletedProcess(argv, 0, r.stdout.replace('"protocolVersion":1', '"protocolVersion":987654'), "")
            return r
        ev = self.t / "e"
        rc = self.main("--evid-dir", str(ev), runner=runner)
        return rc, ev

    # oracle: INVARIANT (closed-set property: hostile numbers chosen by the test (173, 203, 987654) never appear in any check file, plus hand-stated FAIL/nonzero positive control)
    def test_no_number_in_any_check_file(self):
        rc, ev = self.run_hostile()
        files = sorted(ev / f"{k}.json" for k in O.KIMI_CHECKS)  # K3/K10 are host-derived (config, dir names)
        self.assertTrue(files)
        for f in files:
            rec = json.loads(f.read_text())
            with self.subTest(f.name):
                self.assertEqual(list(ints_and_needles(rec, self.NEEDLES)), [])
                self.assertEqual(O.evidence_violations(rec), [])
        k1 = json.loads((ev / "K1.json").read_text())
        self.assertEqual((O.effective_verdict(k1), k1["evidence"]["rc"]), ("FAIL", "nonzero"))  # positive control
        k8 = json.loads((ev / "K8.json").read_text())
        self.assertIs(k8["evidence"]["protocol_version_is_requested"], False)

    # oracle: SPECIFIED (a leaking oracle (patched by the test to return rc=173) must be overruled to BLIND with closed_set_violation True and no '173' in the file)
    def test_open_value_is_closed_to_blind(self):  # the CLI closure step: an oracle that leaks is overruled
        real = O.k8_acp
        try:
            O.k8_acp = lambda *a, **k: O.V("PASS", "", rc=173)
            ev = self.t / "e"
            self.main("--evid-dir", str(ev), runner=Recorder())
        finally:
            O.k8_acp = real
        k8 = json.loads((ev / "K8.json").read_text())
        self.assertEqual((k8["verdict"], k8["evidence"].get("closed_set_violation")), ("BLIND", True))
        self.assertNotIn("173", (ev / "K8.json").read_text())


class TierARelabel(unittest.TestCase):  # F12: offline, explicit --kimi-home, tested on fixtures
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmrel_"))
        self.kh = self.t / "kh"
        sid = "session_e0ad8a40-71a1-42ac-8313-54c1bd6bfe5d"
        d = self.kh / "sessions" / "wd_x_ab" / sid / "agents" / "main"
        d.mkdir(parents=True)
        shutil.copy2(FX / "real_wire_completed_turn_r3c1.jsonl", d / "wire.jsonl")
        self.old = self.t / "K4.json"
        self.old.write_text(json.dumps({"verdict": "PASS", "evidence": {"captured": (FX / "real_p_completed_r3c1.out").read_text()}}))
        self.sid = sid

    def tearDown(self):
        shutil.rmtree(self.t)

    # oracle: SPECIFIED (relabel without --kimi-home must exit 3; literal)
    def test_needs_explicit_kimi_home(self):
        self.assertEqual(cli.main(["relabel-k4", str(self.old), self.sid], acct=str(self.t / "nope")), 3)

    # oracle: GOLDEN_MASTER (expected PROVISIONAL/PASS/1 wire, 0 model calls are captured from the checked-in real wire fixture real_wire_completed_turn_r3c1.jsonl)
    def test_relabels_from_fixture_wire(self):
        out = self.t / "o"
        with open(out, "w") as f, contextlib.redirect_stdout(f):
            rc = cli.main(["relabel-k4", "--kimi-home", str(self.kh), str(self.old), self.sid], acct=str(self.t / "nope"))
        r = json.loads(out.read_text())
        self.assertEqual(rc, 0)
        self.assertEqual((r["verdict"], r["evidence"]["offline_rescore"], r["evidence"]["wires_found"]), ("PROVISIONAL", "PASS", 1))
        self.assertEqual(r["evidence"]["model_calls_by_this_command"], 0)

    def run_quiet(self, argv):
        err = self.t / "err"
        with open(err, "w") as f, contextlib.redirect_stderr(f), contextlib.redirect_stdout(f):
            return cli.main(argv, acct=str(self.t / "nope"))

    # oracle: SPECIFIED (F-E: a missing home must never exit 1 (FAIL); rc in (2,3) hand-stated)
    def test_missing_kimi_home_is_not_a_fail(self):  # F-E: an operator error never exits 1 (FAIL)
        rc = self.run_quiet(["relabel-k4", "--kimi-home", str(self.t / "absent"), str(self.old), self.sid])
        self.assertIn(rc, (2, 3))

    # oracle: SPECIFIED (F-E: a missing record must exit 2 with 'no verdict is claimed' on stderr; literal)
    def test_missing_record_is_exit_2(self):  # F-E
        rc = self.run_quiet(["relabel-k4", "--kimi-home", str(self.kh), str(self.t / "absent.json"), self.sid])
        self.assertEqual(rc, 2)
        self.assertIn("no verdict is claimed", (self.t / "err").read_text())

    # oracle: SPECIFIED (a session id with no wire must give offline_rescore BLIND; literal)
    def test_missing_wire_is_blind_rescore(self):
        out = self.t / "o"
        with open(out, "w") as f, contextlib.redirect_stdout(f):
            cli.main(["relabel-k4", "--kimi-home", str(self.kh), str(self.old), "session_other"], acct=str(self.t))
        self.assertEqual(json.loads(out.read_text())["evidence"]["offline_rescore"], "BLIND")


FAKE = r"""#!/usr/bin/python3 -I
# FAKE kimi for tier-B end-to-end tests: emits real captured shapes (embedded below, no host path), runs SessionStart
# hooks from config.toml, and records MCP discovery for every mcp.json server. Never a real kimi.
import json, os, pathlib, subprocess, sys, time, tomllib
FXD = json.loads(@FXJSON@)
a = sys.argv[1:]
kh = pathlib.Path(os.environ["KIMI_CODE_HOME"])
drop = (pathlib.Path(os.environ["HOME"]) / "DROP_CANARY").exists()
if a[:1] == ["--version"]: print(FXD["v291_version.out"], end="")
elif a[:1] == ["doctor"]: print(FXD["v291_doctor_host_snapshot.out"], end="")
elif a[:2] == ["provider", "list"]: print(FXD["v291_provider_list_host_snapshot.out"], end="")
elif a[:1] == ["acp"]: sys.stdin.read(); print(FXD["v291_acp_initialize.out"], end="")
elif a[:1] == ["-p"]:
    cfg = tomllib.loads((kh / "config.toml").read_text())
    d = kh / "sessions" / ("wd_" + pathlib.Path.cwd().name + "_0c1e") / "session_x" / "agents" / "main"
    d.mkdir(parents=True)
    ev = [{"type": "metadata", "created_at": int(time.time() * 1000)}]
    mj = kh / "mcp.json"
    for s, spec in (json.loads(mj.read_text()).get("mcpServers", {}) if mj.exists() else {}).items():
        cmd = spec.get("command", "")
        startable = os.path.exists(cmd) if cmd.startswith("/") else any(os.path.exists(p + "/" + cmd) for p in os.environ["PATH"].split(":"))
        if startable and (not drop or s != "kmcanary"):  # like kimi: a server whose command is absent loads nothing
            ev.append({"type": "mcp.tools_discovered", "serverName": s})
    (d / "wire.jsonl").write_text("".join(json.dumps(e) + "\n" for e in ev))
    for h in cfg.get("hooks", []):
        if h.get("event") == "SessionStart": subprocess.run(["/bin/sh", "-c", h["command"]])
    print(FXD["v291_p_no_credential.out"], end="")
    print(FXD["v291_p_no_credential.err"], end="", file=sys.stderr)
    sys.exit(1)
"""


@unittest.skipUnless(os.environ.get("KM_TIER_B") == "1" and shutil.which("bwrap"), "tier B needs KM_TIER_B=1 and bwrap")
class TierBEndToEnd(unittest.TestCase):
    """Fixture account home with planted siblings (F4); fake kimi with embedded fixtures (F11: TMPDIR-independent)."""
    def setUp(self):
        self.t = pathlib.Path(tempfile.mkdtemp(prefix="kmcli_tb_"))
        self.acct = make_acct(self.t)
        self.kh = self.acct / ".kimi-code"
        names = ("v291_version.out", "v291_doctor_host_snapshot.out", "v291_provider_list_host_snapshot.out",
                 "v291_acp_initialize.out", "v291_p_no_credential.out", "v291_p_no_credential.err")
        fxd = json.dumps({n: (FX / n).read_text() for n in names})
        self.bin = self.t / "fakebin" / "kimi"
        self.bin.parent.mkdir()
        self.bin.write_text(FAKE.replace("@FXJSON@", repr(fxd)))
        self.bin.chmod(self.bin.stat().st_mode | stat.S_IXUSR)

    def tearDown(self):
        shutil.rmtree(self.t)

    def run_cli(self):
        ev = self.t / "evid"
        inst = CredentialOpenInstrument(self.acct)
        with inst.watching():
            rc = cli.main(["--bin", str(self.bin), "--evid-dir", str(ev)], acct=str(self.acct), scratch_base=str(self.t))
        self.assertEqual(inst.seen, [])
        return rc, json.loads((ev / "summary.json").read_text())

    # oracle: SPECIFIED (hand-stated tier-B verdict table (K6 PROVISIONAL, K7 PROVISIONAL/effective FAIL, K10 siblings, K1/K2/K8 unvalidated PASS, rc 2) from a fake kimi emitting captured fixtures)
    def test_zero_call_k6_k7(self):
        rc, s = self.run_cli()
        self.assertTrue(s["sandbox_probe"]["ok"], s["sandbox_probe"])
        self.assertEqual(s["checks"]["K6"]["verdict"], "PROVISIONAL")
        self.assertEqual((s["checks"]["K7"]["verdict"], O.effective_verdict(s["checks"]["K7"])), ("PROVISIONAL", "FAIL"))
        self.assertIn("dead_key_mcp_servers", s["checks"]["K7"]["evidence"]["unvalidated_reason"])
        self.assertEqual(s["checks"]["K10"]["evidence"]["siblings"], [".kimi-code-kimi1"])
        for k in ("K1", "K2", "K8"):
            self.assertEqual(s["checks"][k]["evidence"]["unvalidated_verdict"], "PASS", k)
        self.assertEqual(rc, 2)  # K0 BLIND (a fake is not a validated kimi); the shape-gated K7 FAIL is not claimed

    # oracle: SPECIFIED (with jev in mcp.json and a startable command the fake emits discovery, so K7 is PROVISIONAL; literal)
    def test_jev_in_mcp_json_loads(self):
        (self.kh / "mcp.json").write_text(json.dumps({"mcpServers": {"jev": {"command": "python3"}}}))
        _, s = self.run_cli()
        self.assertEqual(s["checks"]["K7"]["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (R2-04: a server present on host but absent inside the sandbox must give BLIND with resolution ['no']; fixture built by the test)
    def test_server_absent_inside_sandbox_is_blind(self):  # R2-04: the real resolver says "no" inside the sandbox
        srv = self.acct / ".local" / "bin" / "jevsrv"
        srv.parent.mkdir(parents=True)
        srv.write_text("#!/bin/sh\n")
        srv.chmod(0o755)
        (self.kh / "mcp.json").write_text(json.dumps({"mcpServers": {"jev": {"command": str(srv)}}}))
        _, s = self.run_cli()
        self.assertEqual(s["checks"]["K7"]["verdict"], "BLIND")
        self.assertEqual(s["checks"]["K7"]["evidence"]["resolution"], ["no"])

    # oracle: SPECIFIED (a ~/ form command is not decidable, K7 BLIND with resolution in ('exp','no'); literal)
    def test_home_form_server_is_blind(self):  # ~/ form: exists only after expansion -> not decidable here
        (self.kh / "mcp.json").write_text(json.dumps({"mcpServers": {"jev": {"command": "~/.kmcanary.py"}}}))
        _, s = self.run_cli()
        self.assertEqual(s["checks"]["K7"]["verdict"], "BLIND")
        self.assertIn(s["checks"]["K7"]["evidence"]["resolution"][0], ("exp", "no"))

    # oracle: SPECIFIED (control-needle requirement: when the fake hides the canary the instrument must go BLIND, never FAIL/PASS)
    def test_canary_needle_blind(self):
        _, s = self.run_cli_dropping()  # the fake hides the canary server: the instrument must go BLIND, never FAIL/PASS
        self.assertEqual(s["checks"]["K7"]["verdict"], "BLIND")

    def run_cli_dropping(self):
        orig = C.add_canaries

        def add_and_drop(kimi_home_dir, home_view, script_view):
            orig(kimi_home_dir, home_view, script_view)
            (pathlib.Path(kimi_home_dir).parent / "DROP_CANARY").write_text("1")
        C.add_canaries = add_and_drop
        try:
            return self.run_cli()
        finally:
            C.add_canaries = orig


class MutantRunnerHelp(unittest.TestCase):
    # oracle: SPECIFIED (R3-15: --help exits 0, prints 'Usage:', not the control-run banner, and leaves the fake HOME empty; all literal)
    def test_help_prints_usage_and_starts_nothing(self):
        """kimi_matrix_mutants.py --help must print the usage and stop (review R3-15); a fake HOME and TMPDIR keep it off the real home."""
        with tempfile.TemporaryDirectory() as fake:
            r = subprocess.run([sys.executable, "-I", str(pathlib.Path(__file__).resolve().with_name("kimi_matrix_mutants.py")), "--help"],
                               capture_output=True, text=True, timeout=30, env={"PATH": os.environ["PATH"], "HOME": fake, "TMPDIR": fake})
            self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
            self.assertIn("Usage:", r.stdout)
            self.assertNotIn("control (unmutated", r.stdout)
            self.assertEqual(os.listdir(fake), [])


if __name__ == "__main__":
    unittest.main()
