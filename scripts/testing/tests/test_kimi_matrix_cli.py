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


class Recorder:
    """Stands in for subprocess.run: records argv and answers with real captured shapes. Starts nothing."""
    def __init__(self):
        self.calls = []

    def __call__(self, argv, **kw):
        self.calls.append((list(argv), kw))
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

    def test_refusal_names_the_operator_decision(self):
        err = self.t / "err"
        with open(err, "w") as f, contextlib.redirect_stderr(f):
            self.main("--live", "--budget", "1", "--evid-dir", str(self.t / "e"))
        text = err.read_text()
        self.assertIn("blocked by design", text)
        self.assertIn("operator decision", text)

    def test_budget_zero_explicit_allowed_and_junk_refused(self):
        self.assertNotEqual(self.main("--budget", "0", "--evid-dir", str(self.t / "e")), 3)
        self.assertEqual(self.main("--budget", "-1", "--evid-dir", str(self.t / "e2")), 3)
        with self.assertRaises(SystemExit):
            self.main("--budget", "x")

    def test_no_approval_token_api(self):  # F14: no forgeable "approval" remains in the code
        self.assertFalse(hasattr(cli, "approval_text"))
        self.assertFalse(hasattr(cli, "live_k4"))

    def test_override_needs_evid_dir_outside_docs_qa(self):
        self.assertEqual(self.main("--kimi-home", str(self.acct / ".kimi-code")), 3)
        self.assertEqual(self.main("--bin", "/x/kimi", "--evid-dir", str(self.repo / "docs" / "qa" / "x")), 3)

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

    def test_instrument_sees_and_harness_reads_no_credential(self):
        self.assertEqual(len(self.control_seen), 1, "control needle: the instrument must see a credential open")
        self.assertEqual(self.inst.seen, [], "the harness opened a credential file")

    def test_every_invocation_offline_sandboxed_clean_env(self):
        self.assertTrue(self.rec.calls)
        for argv, kw in self.rec.calls:
            self.assertEqual(argv[0], "bwrap")
            self.assertIn("--unshare-net", argv)
            self.assertIn("--clearenv", argv)
            self.assertEqual(kw["env"], {"PATH": C.HOST_PATH})
            self.assertEqual(kw["pass_fds"], (int(argv[argv.index("--file") + 1]),))

    def test_account_binary_never_bound_by_path(self):  # F1
        real = str(self.acct / ".kimi-code" / "bin" / "kimi")
        for argv, _ in self.rec.calls:
            self.assertNotIn(real, argv)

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
        self.assertEqual(s["snapshot"]["redacted"], 1)

    def test_evidence_never_names_the_account_home(self):  # the probe records acct paths; they are masked
        acct = str(self.acct)
        for f in self.ev.iterdir():
            self.assertNotIn(acct, f.read_text(), f.name)
        self.assertIn("<HOME>/" + C.NEEDLE_DIR + "/" + C.NEEDLE_SOCK, self.summary()["sandbox_probe"]["sockets"])

    def test_mask_is_whole_component(self):
        self.assertEqual(cli.mask_home({"a": ["/h/u/x", "/h/ux", "/h/u"]}, "/h/u"), {"a": ["<HOME>/x", "/h/ux", "<HOME>"]})

    def test_real_state_untouched(self):
        s = self.summary()
        self.assertEqual(s["real_state_tripwire"]["credential_unchanged"], True)
        self.assertEqual((self.acct / ".kimi-code" / "credentials" / CRED_NAME).read_text(), CRED_TEXT)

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

    def test_evidence_names_the_sealed_bytes(self):  # F1: the recorded sha is the sha of the bytes that ran
        sha = hashlib.sha256((self.acct / ".kimi-code" / "bin" / "kimi").read_bytes()).hexdigest()
        s = self.summary()
        self.assertEqual((s["kimi_bin_sha256"], s["kimi_bin_source_sha256_at_seal"], s["kimi_bin_sealed"]), (sha, sha, True))
        self.assertEqual(s["checks"]["K0"]["evidence"]["sha256"], sha)

    def test_binary_identity_conditional_flag(self):  # reviewer R07
        self.assertIs(self.summary()["binary_identity_conditional"], True)

    def test_static_iterations_recorded(self):
        s = self.summary()
        self.assertEqual(s["checks"]["K1"]["iterations"], ["PROVISIONAL"] * 3)
        self.assertEqual(sum(1 for a, _ in self.rec.calls if a[-1] == "doctor"), 3)
        self.assertEqual(sum(1 for a, _ in self.rec.calls if "-p" in a), 3)


class TierAValidatedShapes(Env):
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
        self.assertEqual((k1["verdict"], k1["iterations"]), ("FAIL", ["PROVISIONAL", "FAIL", "PROVISIONAL"]))


class TierAGuards(Env):
    def test_failed_sandbox_probe_runs_nothing_else(self):
        base = Recorder()

        def leaky(argv, **kw):
            r = base(argv, **kw)
            if "/bin/sh" in argv:
                return subprocess.CompletedProcess(argv, 0, r.stdout.replace("SOCKS=", "SOCKS=/run/user/1000/bus,"), "")
            return r
        ev = self.t / "e"
        rc = self.main("--evid-dir", str(ev), runner=leaky)
        s = json.loads((ev / "summary.json").read_text())
        self.assertEqual(rc, 2)
        for k in ("K1", "K2", "K3", "K6", "K7", "K8", "K9", "K10"):
            self.assertEqual(s["checks"][k]["verdict"], "BLIND", k)
        self.assertEqual([a[-1] for a, _ in base.calls if "/bin/sh" not in a], ["--version"])

    def tripped(self, path, change):
        base = Recorder()

        def toucher(argv, **kw):
            if argv[-1] == "doctor":
                change(path)
            return base(argv, **kw)
        ev = self.t / "e"
        rc = self.main("--evid-dir", str(ev), runner=toucher)
        return rc, json.loads((ev / "summary.json").read_text())

    def test_config_change_is_a_fail(self):
        cfg = self.acct / ".kimi-code" / "config.toml"
        rc, s = self.tripped(cfg, lambda p: p.write_text(p.read_text() + "\n# changed\n"))
        self.assertFalse(s["real_state_tripwire"]["all_unchanged"])
        self.assertEqual((s["checks"]["TRIP"]["verdict"], rc), ("FAIL", 1))

    def test_credential_change_is_a_fail(self):  # reviewer R05: the tripwire covers the credential (stat only)
        cred = self.acct / ".kimi-code" / "credentials" / CRED_NAME
        rc, s = self.tripped(cred, lambda p: p.write_text(CRED_TEXT + " "))
        self.assertIs(s["real_state_tripwire"]["credential_unchanged"], False)
        self.assertEqual((s["checks"]["TRIP"]["verdict"], rc), ("FAIL", 1))

    def test_new_file_in_credentials_dir_is_a_fail(self):  # the tripwire lists the directory (stat only)
        rc, s = self.tripped(self.acct / ".kimi-code" / "credentials" / "refreshed.json", lambda p: p.write_text("{}"))
        self.assertIs(s["real_state_tripwire"]["credentials_dir_unchanged"], False)
        self.assertIs(s["real_state_tripwire"]["credential_unchanged"], True)
        self.assertEqual((s["checks"]["TRIP"]["verdict"], rc), ("FAIL", 1))

    def test_k3_logged_out_when_credential_absent(self):  # reviewer R06 (stat only, content never read)
        (self.acct / ".kimi-code" / "credentials" / CRED_NAME).unlink()
        (self.acct / ".kimi-code" / "region").write_text("mainland-cn")
        ev = self.t / "e"
        self.main("--evid-dir", str(ev))
        k3 = json.loads((ev / "K3.json").read_text())
        self.assertEqual(k3["evidence"]["source"], "region marker (logged out)")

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

    def test_control_needle(self):
        planted = 'import urllib\nshutil.copyfile(kh / "credentials" / b, d)\nC.Plan(net=True)\ns.connect(x)\n'
        self.assertGreaterEqual(len(self.scan(planted)), 4)

    def test_cli_and_collect_clean(self):
        pkg = pathlib.Path(cli.__file__).parent
        for f in ("cli.py", "collect.py"):
            text = (pkg / f).read_text()
            if f == "collect.py":  # the read-only JSON helper is defined (not called) there
                text = text.replace("def read_json_readonly(", "def _defn(")
            self.assertEqual(self.scan(text), [], f)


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

    def test_needs_explicit_kimi_home(self):
        self.assertEqual(cli.main(["relabel-k4", str(self.old), self.sid], acct=str(self.t / "nope")), 3)

    def test_relabels_from_fixture_wire(self):
        out = self.t / "o"
        with open(out, "w") as f, contextlib.redirect_stdout(f):
            rc = cli.main(["relabel-k4", "--kimi-home", str(self.kh), str(self.old), self.sid], acct=str(self.t / "nope"))
        r = json.loads(out.read_text())
        self.assertEqual(rc, 0)
        self.assertEqual((r["verdict"], r["evidence"]["offline_rescore"], r["evidence"]["wires_found"]), ("PROVISIONAL", "PASS", 1))
        self.assertEqual(r["evidence"]["model_calls_by_this_command"], 0)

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

    def test_zero_call_k6_k7(self):
        rc, s = self.run_cli()
        self.assertTrue(s["sandbox_probe"]["ok"], s["sandbox_probe"])
        self.assertEqual(s["checks"]["K6"]["verdict"], "PROVISIONAL")
        self.assertEqual(s["checks"]["K7"]["verdict"], "FAIL")
        self.assertIn("dead_key_mcp_servers", s["checks"]["K7"]["reason"])
        self.assertEqual(s["checks"]["K10"]["evidence"]["siblings"], [".kimi-code-kimi1"])
        for k in ("K1", "K2", "K8"):
            self.assertEqual(s["checks"][k]["evidence"]["unvalidated_verdict"], "PASS", k)
        self.assertEqual(rc, 1)

    def test_jev_in_mcp_json_loads(self):
        (self.kh / "mcp.json").write_text(json.dumps({"mcpServers": {"jev": {"command": "python3"}}}))
        _, s = self.run_cli()
        self.assertEqual(s["checks"]["K7"]["verdict"], "PROVISIONAL")

    def test_server_under_hidden_account_home_is_blind(self):  # F9: the sandbox hides it, so FAIL would be a lie
        srv = self.acct / ".local" / "bin" / "jevsrv"
        srv.parent.mkdir(parents=True)
        srv.write_text("#!/bin/sh\n")
        srv.chmod(0o755)
        (self.kh / "mcp.json").write_text(json.dumps({"mcpServers": {"jev": {"command": str(srv)}}}))
        _, s = self.run_cli()
        self.assertEqual(s["checks"]["K7"]["verdict"], "BLIND")
        self.assertIn("hidden", s["checks"]["K7"]["reason"])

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


if __name__ == "__main__":
    unittest.main()
