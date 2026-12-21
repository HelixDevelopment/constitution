"""Tier A: pure oracle tests over REAL captured kimi shapes (fixtures/kimi_matrix). Gate-logic tests only
(§11.4.289(C)(2)): they prove the oracles decide correctly on real shapes; they are not live evidence."""
import json
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from kimi_matrix import oracles as O  # noqa: E402

FX = pathlib.Path(__file__).resolve().parent / "fixtures" / "kimi_matrix"
NOW = 1_800_000_000


def fx(name):
    return (FX / name).read_text()


def jwt(exp):
    import base64
    b = lambda o: base64.urlsafe_b64encode(json.dumps(o).encode()).decode().rstrip("=")  # noqa: E731
    return b({"alg": "x"}) + "." + b({"exp": exp}) + ".sig"


def census():
    return [json.loads(l) for l in fx("real_wire_turn_failures_census.jsonl").splitlines()]


def by(name, window=None):
    for j in census():
        e = j["error"]
        if e["name"] == name and (window is None or window in e["message"]):
            return j
    raise AssertionError(f"census lacks {name} {window}")


HOSTCFG = {
    "default_model": "kimi-code/kimi-for-coding-highspeed",
    "providers": {"managed:kimi-code": {"type": "kimi", "api_key": "", "base_url": "https://api.kimi.ai/coding/v1",
                                        "oauth": {"storage": "file", "key": "oauth/kimi-code-env-0000000000000000",
                                                  "oauth_host": "https://auth.kimi.ai"}}},
    "hooks": [{"event": "PreToolUse", "command": "bash /x/jev-gate.sh"}],
    "mcp_servers": {"jev": {"command": "python3", "args": ["/x/jev_mcp.py"]}},
}


def cfg(**over):
    c = json.loads(json.dumps(HOSTCFG))
    for k, v in over.items():
        if v is None:
            c.pop(k, None)
        else:
            c[k] = v
    return c


class Vocabulary(unittest.TestCase):
    # oracle: SPECIFIED (requirement: a verdict outside the closed vocabulary (GREEN) must raise ValueError; literal)
    def test_closed_set(self):
        with self.assertRaises(ValueError):
            O.V("GREEN")

    # oracle: SPECIFIED (the exit-code precedence table FAIL1 > BLIND2 > quota/auth 4 > provisional 5 > 0 and empty=2 is hand-written in the test and applied to every pair)
    def test_exit_precedence_every_pair(self):
        order = [("FAIL", 1), ("BLIND", 2), ("BLOCKED_QUOTA_WEEKLY", 4), ("BLOCKED_QUOTA_5H", 4),
                 ("BLOCKED_QUOTA_UNKNOWN", 4), ("BLOCKED_AUTH", 4)]
        for i, (hi, code) in enumerate(order):
            for lo, _ in order[i + 1:]:
                self.assertEqual(O.exit_code([lo, hi, "PASS"]), code, (hi, lo))
            for other in ("PASS", "PROVISIONAL", "SKIP", "NOT_RUN_BUDGET_ZERO", "NEEDS_OPERATOR"):
                self.assertEqual(O.exit_code([other, hi]), code, (hi, other))
        self.assertEqual(O.exit_code(["PASS", "PASS"]), 0)
        for other in ("PROVISIONAL", "SKIP", "NOT_RUN_BUDGET_ZERO", "NEEDS_OPERATOR"):
            self.assertEqual(O.exit_code(["PASS", other]), 5)
        self.assertEqual(O.exit_code([]), 2)


class Identity(unittest.TestCase):
    # oracle: SPECIFIED (the sha256 literal of the validated 2.9.1 binary with the captured version text must give PASS; literal hand-stated expectation)
    def test_validated(self):
        sha = "238682d3febac908feba6777c2fc393fdbba7d7df173c532d2acc8e4d6d87aee"
        self.assertEqual(O.binary_identity(sha, fx("v291_version.out"))["verdict"], "PASS")

    # oracle: SPECIFIED (an all-zero sha is not a validated binary: BLIND; hand-stated)
    def test_unknown_binary_blind(self):
        self.assertEqual(O.binary_identity("0" * 64, "2.9.1\n")["verdict"], "BLIND")

    # oracle: SPECIFIED (a validated sha with version 2.9.0 must be BLIND; hand-stated)
    def test_version_mismatch_blind(self):
        sha = "238682d3febac908feba6777c2fc393fdbba7d7df173c532d2acc8e4d6d87aee"
        self.assertEqual(O.binary_identity(sha, "2.9.0\n")["verdict"], "BLIND")


class K1(unittest.TestCase):
    # oracle: SPECIFIED (captured real doctor output of 2.9.1 (fixture) with rc 0 must be PASS; hand-stated verdict)
    def test_real_host_snapshot_pass(self):
        self.assertEqual(O.k1_doctor(0, fx("v291_doctor_host_snapshot.out"))["verdict"], "PASS")

    # oracle: SPECIFIED (captured real empty-home doctor output (SKIP lines) must be FAIL; hand-stated verdict)
    def test_real_empty_home_skip_is_fail(self):
        self.assertEqual(O.k1_doctor(0, fx("v291_doctor_empty_home.out"))["verdict"], "FAIL")

    # oracle: SPECIFIED (R5-m1/V5: OK text with rc 1 must still be FAIL; hand-stated)
    def test_ok_text_with_nonzero_rc_fails(self):  # R5-m1 / V5
        self.assertEqual(O.k1_doctor(1, fx("v291_doctor_host_snapshot.out"))["verdict"], "FAIL")

    # oracle: SPECIFIED (doctor text lacking the needle lines must be BLIND; hand-stated)
    def test_no_needle_blind(self):
        self.assertEqual(O.k1_doctor(0, "Kimi doctor\nall fine\n")["verdict"], "BLIND")

    # oracle: SPECIFIED (rc None (not run) must be BLIND; hand-stated)
    def test_not_run_blind(self):
        self.assertEqual(O.k1_doctor(None, "")["verdict"], "BLIND")

    # oracle: SPECIFIED (hand-stated key lists: ['mcp_servers'] from the real snapshot, ['foo','mcp_servers'] from a literal sentence, [] from the empty-home capture)
    def test_ignored_keys_parsed(self):
        self.assertEqual(O.doctor_ignored_keys(fx("v291_doctor_host_snapshot.out")), ["mcp_servers"])
        self.assertEqual(O.doctor_ignored_keys("Unknown top-level keys ignored by the v2 engine: foo, mcp_servers.\n"), ["foo", "mcp_servers"])
        self.assertEqual(O.doctor_ignored_keys(fx("v291_doctor_empty_home.out")), [])


class K2(unittest.TestCase):  # R5-I3 / V1
    # oracle: SPECIFIED (captured real provider list (fixture) with rc 0 must be PASS; hand-stated)
    def test_real_pass(self):
        self.assertEqual(O.k2_providers(0, fx("v291_provider_list_host_snapshot.out"))["verdict"], "PASS")

    # oracle: SPECIFIED (captured real empty-home provider list must be FAIL; hand-stated)
    def test_real_empty_fail(self):
        self.assertEqual(O.k2_providers(0, fx("v291_provider_list_empty_home.out"))["verdict"], "FAIL")

    # oracle: SPECIFIED (a valid provider row with rc 1 must be FAIL; hand-stated)
    def test_nonzero_rc_with_row_fails(self):
        self.assertEqual(O.k2_providers(1, fx("v291_provider_list_host_snapshot.out"))["verdict"], "FAIL")

    # oracle: SPECIFIED (error text that names the provider must be FAIL; hand-stated literal input/verdict)
    def test_error_text_naming_provider_fails(self):
        self.assertEqual(O.k2_providers(0, "error: provider managed:kimi-code has no credential configured\n")["verdict"], "FAIL")

    # oracle: SPECIFIED (rc None must be BLIND; hand-stated)
    def test_not_run_blind(self):
        self.assertEqual(O.k2_providers(None, "")["verdict"], "BLIND")


def sd(r):
    """K3 verdicts rest on a precedence read from source (F5): every non-BLIND result is PROVISIONAL and carries
    the source-derived verdict as evidence. BLIND stays BLIND."""
    if r["verdict"] == "BLIND":
        return "BLIND"
    assert r["verdict"] == "PROVISIONAL" and "not captured" in r["reason"], r
    return r["evidence"]["source_derived"]


class K3(unittest.TestCase):
    # oracle: INVARIANT (F5 property: K3 never returns PASS/FAIL directly (always PROVISIONAL with source_derived and its reason) for all three marker/login combinations)
    def test_never_pass_or_fail_without_capture(self):  # F5: precedence has no captured 2.9.1 ground truth
        for marker, logged in (("global", True), ("mainland-cn", True), ("mainland-cn", False)):
            r = O.k3_region(cfg(), marker, logged, [])
            self.assertEqual(r["verdict"], "PROVISIONAL", (marker, logged))
            self.assertIn(r["evidence"]["source_derived"], ("PASS", "FAIL"))
            self.assertIn("source_derived_reason", r["evidence"])

    # oracle: SPECIFIED (hand-stated: logged in, global config and a mainland-cn marker is FAIL with region_marker_stale and effective region global)
    def test_host_shape_logged_in_global_with_stale_marker_fails(self):
        r = O.k3_region(cfg(), "mainland-cn", True, [])
        self.assertEqual(sd(r), "FAIL")
        self.assertIn("region_marker_stale", r["evidence"]["source_derived_reason"])
        self.assertEqual(r["evidence"]["effective_region"], "global")

    # oracle: SPECIFIED (hand-stated: marker 'global' with a global config is PASS)
    def test_marker_matches_pass(self):
        self.assertEqual(sd(O.k3_region(cfg(), "global\n", True, [])), "PASS")

    # oracle: SPECIFIED (hand-stated: no marker with a global config is PASS)
    def test_no_marker_pass(self):
        self.assertEqual(sd(O.k3_region(cfg(), "", True, [])), "PASS")

    # oracle: SPECIFIED (hand-stated: kimi.com base_url against global marker is FAIL)
    def test_host_mismatch_fails(self):
        c = cfg()
        c["providers"]["managed:kimi-code"]["base_url"] = "https://api.kimi.com/coding/v1"
        self.assertEqual(sd(O.k3_region(c, "global", True, [])), "FAIL")

    # oracle: SPECIFIED (mutation O12: 'api.evilkimi.ai' is not *.kimi.ai, so FAIL; hand-stated)
    def test_host_suffix_needs_dot_boundary(self):  # mutation O12: 'evilkimi.ai' is not *.kimi.ai
        c = cfg()
        c["providers"]["managed:kimi-code"]["base_url"] = "https://api.evilkimi.ai/coding/v1"
        self.assertEqual(sd(O.k3_region(c, "global", True, [])), "FAIL")

    # oracle: SPECIFIED (hand-stated: the default oauth key means mainland-cn, so with a global marker FAIL and effective_region mainland-cn)
    def test_oauth_key_default_cn(self):
        c = cfg()
        c["providers"]["managed:kimi-code"]["oauth"] = {"key": "oauth/kimi-code"}
        r = O.k3_region(c, "global", True, [])
        self.assertEqual((sd(r), r["evidence"]["effective_region"]), ("FAIL", "mainland-cn"))

    # oracle: SPECIFIED (hand-stated: with an unrecognised oauth key the source is 'region marker')
    def test_marker_used_without_host_or_key(self):
        c = cfg()
        c["providers"]["managed:kimi-code"]["oauth"] = {"key": "oauth/other"}
        self.assertEqual(O.k3_region(c, "global", True, [])["evidence"]["source"], "region marker")

    # oracle: SPECIFIED (hand-stated: no oauth info and junk marker give source 'default' and FAIL)
    def test_default_without_anything(self):
        c = cfg()
        c["providers"]["managed:kimi-code"]["oauth"] = {}
        r = O.k3_region(c, "junk", True, [])
        self.assertEqual((sd(r), r["evidence"]["source"]), ("FAIL", "default"))

    # oracle: SPECIFIED (hand-stated: whitespace/trailing-slash oauth_host still counts as source 'configured oauth_host')
    def test_trailing_slash_oauth_host(self):
        c = cfg()
        c["providers"]["managed:kimi-code"]["oauth"]["oauth_host"] = " https://auth.kimi.ai/ "
        self.assertEqual(O.k3_region(c, "", True, [])["evidence"]["source"], "configured oauth_host")

    # oracle: SPECIFIED (R3 Q1: logged out with no marker is BLIND; hand-stated)
    def test_logged_out_no_marker_blind(self):  # R3 Q1
        self.assertEqual(sd(O.k3_region(cfg(), "", False, [])), "BLIND")

    # oracle: SPECIFIED (V7: logged out reads the marker, FAIL with source 'region marker (logged out)'; hand-stated)
    def test_logged_out_uses_marker_not_config(self):  # V7
        r = O.k3_region(cfg(), "mainland-cn", False, [])
        self.assertEqual((sd(r), r["evidence"]["source"]), ("FAIL", "region marker (logged out)"))

    # oracle: SPECIFIED (R3 Q2-Q4: each region env variable name (from the oracle's list) present must give BLIND; hand-stated outcome)
    def test_each_region_env_blind(self):  # R3 Q2/Q3/Q4: env is never modelled
        for n in O.REGION_ENV:
            self.assertEqual(sd(O.k3_region(cfg(), "global", True, [n, "PATH"])), "BLIND", n)

    # oracle: SPECIFIED (hand-stated: an unrelated env name (KIMI_DISABLE_TELEMETRY) does not change PASS)
    def test_unrelated_env_ignored(self):
        self.assertEqual(sd(O.k3_region(cfg(), "global", True, ["KIMI_DISABLE_TELEMETRY"])), "PASS")

    # oracle: SPECIFIED (hand-stated: config None, login None and empty providers all give BLIND)
    def test_unreadable_and_unknown_login(self):
        self.assertEqual(sd(O.k3_region(None, "", True, [])), "BLIND")
        self.assertEqual(sd(O.k3_region(cfg(), "", None, [])), "BLIND")
        self.assertEqual(sd(O.k3_region(cfg(providers={}), "", True, [])), "BLIND")


class Wires(unittest.TestCase):  # R5-I4 / V3, R3-I1
    # oracle: SPECIFIED (hand-built 7-row input; the single expected own wire path is stated by hand (name match, after start, main agent, known mtime))
    def test_only_own_session_after_start(self):
        rows = [
            ("sessions/wd_run_ab12_0c1e/session_1/agents/main/wire.jsonl", 2000),
            ("sessions/wd_other_0c1e/session_2/agents/main/wire.jsonl", 2000),
            ("sessions/wd_run_ab12_ff/session_3/agents/main/wire.jsonl", 999),
            ("sessions/wm_run_ab12_0c1e/session_4/agents/main/wire.jsonl", 2000),
            ("sessions/wd_run_ab12_def_0c1e/session_5/agents/main/wire.jsonl", 2000),
            ("sessions/wd_run_ab12_0c1e/session_6/agents/sub/wire.jsonl", 2000),
            ("sessions/wd_run_ab12_0c1e/session_7/agents/main/wire.jsonl", None),
        ]
        self.assertEqual(O.own_wires(rows, "run_ab12", 1000), ["sessions/wd_run_ab12_0c1e/session_1/agents/main/wire.jsonl"])

    # oracle: SPECIFIED (run name 'run.ab' must not match 'runXab' (metachar not a wildcard): expected [])
    def test_regex_metachar_in_name(self):
        rows = [("sessions/wd_runXab_0c/session_1/agents/main/wire.jsonl", 5)]
        self.assertEqual(O.own_wires(rows, "run.ab", 0), [])

    # oracle: GOLDEN_MASTER (captured real zero-call wire fixture must parse readable with discovered server ['kmcanary']; malformed JSON lines must be unreadable)
    def test_real_wire_parses(self):
        ev = O.wire_events(fx("v291_wire_zero_call_host_snapshot.jsonl"))
        self.assertTrue(O.wire_readable(ev))
        self.assertEqual(O.discovered_servers(ev), ["kmcanary"])
        self.assertFalse(O.wire_readable(O.wire_events('{"type":"turn.prompt"}\n[1]\nnot json\n')))


class K6(unittest.TestCase):
    # oracle: SPECIFIED (hand-stated: canary seen and gate hook present gives PROVISIONAL)
    def test_canary_and_gate_provisional(self):
        self.assertEqual(O.k6_hooks(cfg(), True, True)["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (hand-stated: wire readable but canary missing gives FAIL)
    def test_canary_missing_fails(self):
        self.assertEqual(O.k6_hooks(cfg(), True, False)["verdict"], "FAIL")

    # oracle: SPECIFIED (hand-stated: no readable wire gives BLIND)
    def test_no_wire_blind(self):
        self.assertEqual(O.k6_hooks(cfg(), False, True)["verdict"], "BLIND")

    # oracle: SPECIFIED (hand-stated: hooks without a PreToolUse jev-gate (wrong event, None, non-list) give FAIL)
    def test_no_gate_fails(self):
        self.assertEqual(O.k6_hooks(cfg(hooks=[{"event": "SessionStart", "command": "jev-gate"}]), True, True)["verdict"], "FAIL")
        self.assertEqual(O.k6_hooks(cfg(hooks=None), True, True)["verdict"], "FAIL")
        self.assertEqual(O.k6_hooks(cfg(hooks="x"), True, True)["verdict"], "FAIL")

    # oracle: SPECIFIED (hand-stated: unreadable config (None) gives BLIND)
    def test_unreadable_blind(self):
        self.assertEqual(O.k6_hooks(None, True, True)["verdict"], "BLIND")


class K7(unittest.TestCase):
    def ev(self, *servers, meta=True):
        e = [{"type": "metadata"}] if meta else []
        return e + [{"type": "mcp.tools_discovered", "serverName": s} for s in servers]

    # oracle: SPECIFIED (NEW-1 decided on captured real doctor and wire fixtures: expected FAIL with dead_key_mcp_servers, hand-stated)
    def test_real_host_dead_key_fails(self):  # NEW-1 decided on the real binary
        ev = O.wire_events(fx("v291_wire_zero_call_host_snapshot.jsonl"))
        r = O.k7_mcp(cfg(), fx("v291_doctor_host_snapshot.out"), None, ev, "kmcanary")
        self.assertEqual(r["verdict"], "FAIL")
        self.assertIn("dead_key_mcp_servers", r["reason"])

    # oracle: SPECIFIED (hand-stated: jev and canary both discovered gives PROVISIONAL)
    def test_loaded_provisional(self):
        mj = {"mcpServers": {"jev": {}}}
        self.assertEqual(O.k7_mcp(cfg(mcp_servers=None), "", mj, self.ev("kmcanary", "jev"), "kmcanary")["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (hand-stated: canary not discovered means the instrument is blind: BLIND)
    def test_canary_absent_blind(self):
        self.assertEqual(O.k7_mcp(cfg(), "", None, self.ev("jev"), "kmcanary")["verdict"], "BLIND")

    # oracle: SPECIFIED (hand-stated: a wire without a metadata record is BLIND)
    def test_no_metadata_blind(self):
        self.assertEqual(O.k7_mcp(cfg(), "", None, self.ev("kmcanary", "jev", meta=False), "kmcanary")["verdict"], "BLIND")

    MJ = {"mcpServers": {"jev": {"command": "/opt/jev/jevsrv"}}}
    GATE = dict(snapshot_status="complete", resolution=["lit"], canary_resolution=list(O.CANARY_RESOLUTION))

    def not_loaded(self, **kw):
        args = dict(self.GATE, **kw)
        return O.k7_mcp(cfg(mcp_servers=None), "", self.MJ,
                        self.ev("kmcanary") + [{"type": "mcp.server_failed", "serverName": "jev", "error": "boom"}],
                        "kmcanary", **args)

    # oracle: SPECIFIED (hand-stated: server registered in mcp.json, every gate open, not discovered gives FAIL without dead_key, resolution ['lit'], failed count '1')
    def test_in_mcp_json_not_loaded_fails(self):  # every gate open: jev does not work for the user (kimi or the server; the run cannot tell which)
        r = self.not_loaded()
        self.assertEqual(r["verdict"], "FAIL")
        self.assertNotIn("dead_key", r["reason"])
        self.assertEqual((r["evidence"]["resolution"], r["evidence"]["server_failed_count"]), (["lit"], "1"))

    # oracle: SPECIFIED (R3-I5: wrong top-level mcp.json shapes must not register the server: FAIL with 'not registered'; hand-listed shapes)
    def test_wrong_mcp_json_key_not_counted(self):  # R3-I5
        for mj in ({"servers": {"jev": {}}}, {"mcp_servers": {"jev": {}}}, {"jev": {}}, [1]):
            r = O.k7_mcp(cfg(mcp_servers=None), "", mj, self.ev("kmcanary"), "kmcanary", **self.GATE)
            self.assertEqual(r["verdict"], "FAIL")
            self.assertIn("not registered", r["reason"])

    # oracle: SPECIFIED (R2-04: hand-listed unresolved resolution class lists must give BLIND and be echoed in evidence)
    def test_unresolved_in_sandbox_is_blind(self):  # R2-04: decided by the in-sandbox resolver, never by host paths
        for cls in (["no"], ["exp"], ["rel"], ["lit", "no"], ["lit", "rel"]):
            r = self.not_loaded(resolution=cls)
            self.assertEqual(r["verdict"], "BLIND", cls)
            self.assertEqual(r["evidence"]["resolution"], cls)

    # oracle: SPECIFIED (dual of F-A: resolved lists of lit/flag only still reach FAIL; hand-listed)
    def test_flags_and_existing_paths_still_fail(self):  # the dual of F-A: FAIL stays reachable
        for res in (["lit", "flag", "lit"], ["lit", "flag"], ["lit"], ["lit", "lit"]):
            self.assertEqual(self.not_loaded(resolution=res)["verdict"], "FAIL", res)

    # oracle: SPECIFIED (F-A round 3: hand-listed resolution lists containing 'bare' must be BLIND (the reasons in the comment justify it))
    def test_bare_arguments_are_blind(self):  # F-A (round 3): a bare argument is never resolved without a check
        # python3 -m mod, python3 server.py, uvx pkg, npx -y pkg, node --port 8080: each needs something the sandbox
        # may lack (site-packages, the server's cwd, network, a cache), so kimi not listing it says nothing.
        for res in (["lit", "flag", "bare"], ["lit", "bare"], ["lit", "flag", "bare", "flag"], ["lit", "bare", "lit"],
                    ["lit", "flag", "bare", "flag", "bare"]):
            r = self.not_loaded(resolution=res)
            self.assertEqual(r["verdict"], "BLIND", res)

    # oracle: SPECIFIED (hand-listed out-of-set classes ('arg','maybe',None) must give BLIND)
    def test_class_outside_the_closed_set_is_blind(self):  # the retired "arg" class, or anything else, is BLIND
        for res in (["lit", "arg"], ["lit", "maybe"], [None]):
            self.assertEqual(self.not_loaded(resolution=res)["verdict"], "BLIND", res)

    # oracle: SPECIFIED (hand-listed resolver failures (None, [], 'lit') must give BLIND)
    def test_resolver_failure_is_blind(self):
        for res in (None, [], "lit"):
            self.assertEqual(self.not_loaded(resolution=res)["verdict"], "BLIND", res)

    # oracle: SPECIFIED (hand-listed bad canary resolutions must give BLIND with 'canary' in the reason (control needle failed))
    def test_canary_resolution_is_the_control_needle(self):
        for cr in (None, [], ["no", "flag", "lit"], ["lit", "flag", "no"], ["lit", "arg", "lit"], ["lit", "bare", "lit"]):
            r = self.not_loaded(canary_resolution=cr)
            self.assertEqual(r["verdict"], "BLIND", cr)
            self.assertIn("canary", r["reason"])

    # oracle: SPECIFIED (R2-02: reduced/dropped/None snapshot status must give BLIND; hand-listed)
    def test_snapshot_changed_server_is_blind(self):  # R2-02: kimi saw a reduced/dropped entry, not the host's
        for st in ("reduced", "dropped", None):
            r = self.not_loaded(snapshot_status=st)
            self.assertEqual(r["verdict"], "BLIND", st)

    # oracle: INVARIANT (closed vocabulary: the host command path planted by the test never appears in the serialised result)
    def test_no_host_path_in_k7_evidence(self):  # evidence is closed vocabulary only
        r = self.not_loaded()
        self.assertNotIn("/opt/jev/jevsrv", json.dumps(r))

    # oracle: SPECIFIED (other discovered server count must be '1' and the planted name must not appear; hand-stated)
    def test_other_server_names_counted_not_copied(self):
        r = O.k7_mcp(cfg(mcp_servers=None), "", {"mcpServers": {"jev": {}}},
                     self.ev("kmcanary", "jev", "KIMI_EXFIL_9f3a"), "kmcanary")
        self.assertEqual(r["evidence"]["discovered_other_count"], "1")
        self.assertNotIn("KIMI_EXFIL", json.dumps(r))

    # oracle: SPECIFIED (hand-stated: doctor text without the ignored-key sentence gives plain FAIL, no dead_key)
    def test_dead_key_needs_doctor_word(self):
        r = O.k7_mcp(cfg(), "OK config.toml x\n", None, self.ev("kmcanary"), "kmcanary")
        self.assertEqual(r["verdict"], "FAIL")
        self.assertNotIn("dead_key", r["reason"])

    # oracle: SPECIFIED (hand-stated: unreadable config (None) gives BLIND)
    def test_unreadable_blind(self):
        self.assertEqual(O.k7_mcp(None, "", None, self.ev("kmcanary"), "kmcanary")["verdict"], "BLIND")


class K8(unittest.TestCase):
    # oracle: SPECIFIED (captured real ACP initialize reply must be PASS with agent_version 2.9.1 and agent_name_present True; hand-stated)
    def test_real_pass(self):
        r = O.k8_acp(0, fx("v291_acp_initialize.out"))
        self.assertEqual(r["verdict"], "PASS")
        self.assertEqual((r["evidence"]["agent_version"], r["evidence"]["agent_name_present"]), ("2.9.1", True))

    # oracle: SPECIFIED (R2-07: with config_present False the real reply is BLIND; hand-stated)
    def test_no_config_is_blind(self):  # R2-07: kimi on built-in defaults says nothing about the account's config
        self.assertEqual(O.k8_acp(0, fx("v291_acp_initialize.out"), config_present=False)["verdict"], "BLIND")

    # oracle: SPECIFIED (closed vocabulary: unknown name/version from a hostile reply gives PASS with version UNRECOGNISED and the planted needle absent)
    def test_agent_text_not_copied(self):  # closed vocabulary: an unknown version and the agent name never leak
        out = json.dumps({"jsonrpc": "2.0", "id": 1, "result": {"protocolVersion": 1,
                          "agentInfo": {"name": "KIMI_EXFIL_name", "version": "KIMI_EXFIL_ver"}}})
        r = O.k8_acp(0, out)
        self.assertEqual((r["verdict"], r["evidence"]["agent_version"]), ("PASS", O.UNRECOGNISED))
        self.assertNotIn("KIMI_EXFIL", json.dumps(r))

    # oracle: SPECIFIED (R5-m2/V8: agentInfo without a name must be FAIL; hand-built reply)
    def test_agentinfo_without_name_fails(self):  # R5-m2 / V8
        out = json.dumps({"jsonrpc": "2.0", "id": 1, "result": {"protocolVersion": 1, "agentInfo": {"version": "2.9.1"}}})
        self.assertEqual(O.k8_acp(0, out)["verdict"], "FAIL")

    # oracle: SPECIFIED (a blank agent name must be FAIL; hand-built reply)
    def test_empty_name_fails(self):
        out = json.dumps({"jsonrpc": "2.0", "id": 1, "result": {"protocolVersion": 1, "agentInfo": {"name": " "}}})
        self.assertEqual(O.k8_acp(0, out)["verdict"], "FAIL")

    # oracle: SPECIFIED (a JSON-RPC error alongside a result must be FAIL; hand-built reply)
    def test_error_reply_fails(self):
        out = json.dumps({"jsonrpc": "2.0", "id": 1, "error": {"code": -1}, "result": {"protocolVersion": 1, "agentInfo": {"name": "K"}}})
        self.assertEqual(O.k8_acp(0, out)["verdict"], "FAIL")

    # oracle: SPECIFIED (a reply with id 2 for request 1 must be FAIL; hand-built reply)
    def test_wrong_id_fails(self):
        out = json.dumps({"jsonrpc": "2.0", "id": 2, "result": {"protocolVersion": 1, "agentInfo": {"name": "K"}}})
        self.assertEqual(O.k8_acp(0, out)["verdict"], "FAIL")

    # oracle: SPECIFIED (R3 X2: hand-listed malformed result shapes must each yield FAIL without raising)
    def test_bad_shapes_never_crash(self):  # R3 X2
        for res in ({"protocolVersion": 1, "agentInfo": ["x"]}, {"protocolVersion": "1", "agentInfo": {"name": "K"}},
                    {"protocolVersion": True, "agentInfo": {"name": "K"}}, ["x"]):
            self.assertEqual(O.k8_acp(0, json.dumps({"id": 1, "result": res}))["verdict"], "FAIL", res)

    # oracle: SPECIFIED (rc None must be BLIND; hand-stated)
    def test_not_run_blind(self):
        self.assertEqual(O.k8_acp(None, "")["verdict"], "BLIND")


class K9(unittest.TestCase):
    def c(self, access, refresh="ok", **extra):
        d = {"access_token": jwt(access), "expires_at": access}
        if refresh == "ok":
            d["refresh_token"] = jwt(NOW + 86400 * 30)
        elif refresh == "dead":
            d["refresh_token"] = jwt(NOW - 86400)
        elif refresh == "junk":
            d["refresh_token"] = "not-a-jwt"
        d.update(extra)
        return d

    # oracle: SPECIFIED (hand-written 7-row (access expiry, refresh state) to verdict table with tokens built by the test's own jwt())
    def test_matrix(self):
        cases = [(NOW + 60, "ok", "PASS"), (NOW - 60, "ok", "PROVISIONAL"), (NOW - 60, "dead", "FAIL"),
                 (NOW + 60, "dead", "FAIL"),  # R5-m5 / V6: valid access, dead refresh
                 (NOW + 60, "none", "PASS"), (NOW - 60, "none", "FAIL"), (NOW + 60, "junk", "BLIND")]
        for access, refresh, want in cases:
            self.assertEqual(O.k9_token(self.c(access, refresh), NOW)["verdict"], want, (access - NOW, refresh))

    # oracle: SPECIFIED (an expires_at given in milliseconds equal to NOW+60s must be PASS; hand-built)
    def test_milliseconds(self):
        self.assertEqual(O.k9_token(self.c(NOW + 60, expires_at=(NOW + 60) * 1000), NOW)["verdict"], "PASS")

    # oracle: SPECIFIED (R3 X1: hand-listed absurd expiries (1e20, 'soon', None, True, -5) must be BLIND)
    def test_bad_expiry_blind(self):  # R3 X1
        for x in (1e20, "soon", None, True, -5):
            self.assertEqual(O.k9_token(self.c(NOW + 60, expires_at=x), NOW)["verdict"], "BLIND", x)

    # oracle: SPECIFIED (R3 X3: a refresh token whose payload is a JSON list must be BLIND; hand-built)
    def test_refresh_payload_list_blind(self):  # R3 X3
        import base64
        bad = "a." + base64.urlsafe_b64encode(b"[1]").decode().rstrip("=") + ".s"
        self.assertEqual(O.k9_token(self.c(NOW + 60, refresh_token=bad), NOW)["verdict"], "BLIND")

    # oracle: SPECIFIED (non-dict credentials (None, [1]) must be BLIND; hand-stated)
    def test_not_dict_blind(self):
        self.assertEqual(O.k9_token(None, NOW)["verdict"], "BLIND")
        self.assertEqual(O.k9_token([1], NOW)["verdict"], "BLIND")

    # oracle: SPECIFIED (hand-stated basename kimi-code-env-0000000000000000.json from the HOSTCFG oauth key; bad keys (None, '', 'oauth/', 5) give None)
    def test_credential_basename(self):
        self.assertEqual(O.credential_basename(cfg()), "kimi-code-env-0000000000000000.json")
        for key in (None, "", "oauth/", 5):
            c = cfg()
            c["providers"]["managed:kimi-code"]["oauth"]["key"] = key
            self.assertIsNone(O.credential_basename(c), key)


class K10(unittest.TestCase):
    # oracle: SPECIFIED (no sibling accounts must be SKIP; hand-stated)
    def test_none_skip(self):
        self.assertEqual(O.k10_accounts([])["verdict"], "SKIP")

    # oracle: SPECIFIED (F4: siblings listed by name in a SKIP verdict with 'not read' in the reason; hand-stated list)
    def test_siblings_listed_by_name_only(self):  # F4: sibling credentials are never read
        r = O.k10_accounts([".kimi-code-kimi1", ".kimi-code-kimi2"])
        self.assertEqual(r["verdict"], "SKIP")
        self.assertEqual(r["evidence"]["siblings"], [".kimi-code-kimi1", ".kimi-code-kimi2"])
        self.assertIn("not read", r["reason"])


class K4(unittest.TestCase):  # wire-first; stderr never decides (R5-I2 / V2 cannot exist)
    # oracle: SPECIFIED (R09: a wire without metadata (the test filters it out of the captured wire) must be BLIND)
    def test_turn_ended_without_metadata_blind(self):  # reviewer R09: an unreadable wire is never classified
        ev = [e for e in O.wire_events(fx("real_wire_completed_turn_r3c1.jsonl")) if e["type"] != "metadata"]
        self.assertTrue(any(e["type"] == "turn.ended" for e in ev))
        r = O.k4_turn(1, 0, fx("real_p_completed_r3c1.out"), ev, "session_e0ad8a40-71a1-42ac-8313-54c1bd6bfe5d")
        self.assertEqual(r["verdict"], "BLIND")

    def wire_fail(self, rec):
        return [{"type": "metadata"}, rec]

    # oracle: SPECIFIED (budget 0 gives NOT_RUN_BUDGET_ZERO; rc None gives BLIND; hand-stated)
    def test_budget_zero(self):
        self.assertEqual(O.k4_turn(0, None, "", [], None)["verdict"], "NOT_RUN_BUDGET_ZERO")
        self.assertEqual(O.k4_turn(None, None, "", [], None)["verdict"], "BLIND")

    # oracle: GOLDEN_MASTER (expected class per real failure in the checked-in captured census (quota 5h/weekly, server error FAIL, OAuth FAIL) hand-recorded in the want table)
    def test_real_census_classified(self):
        want = {("APIProviderQuotaExhaustedError", "5-hour"): "BLOCKED_QUOTA_5H",
                ("APIProviderQuotaExhaustedError", "weekly"): "BLOCKED_QUOTA_WEEKLY",
                ("APIStatusError", "5-hour"): "BLOCKED_QUOTA_5H",
                ("APIStatusError", "server had an error"): "FAIL",
                ("ChatProviderError", "OAuth"): "FAIL",
                ("OAuthConnectionError", "OAuth"): "FAIL"}
        for (name, win), v in want.items():
            self.assertEqual(O.k4_turn(1, 1, "", self.wire_fail(by(name, win)), "s")["verdict"], v, (name, win))

    # oracle: SPECIFIED (R3M8: a 403 auth message and a 401 status must give BLOCKED_AUTH, never a quota label; hand-stated)
    def test_non_quota_auth_403_is_blocked_auth(self):  # R3M8 class: a dead token never hides behind a quota label
        rec = json.loads(json.dumps(by("APIStatusError", "5-hour")))
        rec["error"]["message"] = "403 Invalid authentication"
        self.assertEqual(O.k4_turn(1, 1, "", self.wire_fail(rec), "s")["verdict"], "BLOCKED_AUTH")
        rec["error"]["details"]["statusCode"] = 401
        rec["error"]["code"] = "provider.api_error"
        self.assertEqual(O.k4_turn(1, 1, "", self.wire_fail(rec), "s")["verdict"], "BLOCKED_AUTH")

    # oracle: SPECIFIED (hand-stated: quota wording without status is FAIL; with status 429 it is BLOCKED_QUOTA_UNKNOWN)
    def test_quota_message_needs_status(self):
        rec = json.loads(json.dumps(by("APIStatusError", "server had an error")))
        rec["error"]["message"] = "quota table corrupted"
        self.assertEqual(O.k4_turn(1, 1, "", self.wire_fail(rec), "s")["verdict"], "FAIL")
        rec["error"]["details"]["statusCode"] = 429
        self.assertEqual(O.k4_turn(1, 1, "", self.wire_fail(rec), "s")["verdict"], "BLOCKED_QUOTA_UNKNOWN")

    # oracle: SPECIFIED (mutation O23 (synthetic shape): a quota error name with an unfamiliar message is BLOCKED_QUOTA_UNKNOWN; hand-stated)
    def test_quota_by_error_name_alone(self):  # mutation O23; SYNTHETIC shape (name + unfamiliar message), not captured
        rec = json.loads(json.dumps(by("APIProviderQuotaExhaustedError", "5-hour")))
        rec["error"]["message"] = "Too many requests for this plan"
        self.assertEqual(O.k4_turn(1, 1, "", self.wire_fail(rec), "s")["verdict"], "BLOCKED_QUOTA_UNKNOWN")

    # oracle: SPECIFIED (stderr text claiming a weekly limit must not decide: with a metadata-only wire the verdict is BLIND; hand-stated)
    def test_quota_needs_wire_not_stderr(self):
        err = "error: failed to run prompt: provider.api_error: You've reached your weekly (7-day) usage limit.\n"
        self.assertEqual(O.k4_turn(1, 1, err, [{"type": "metadata"}], "s")["verdict"], "BLIND")

    # oracle: GOLDEN_MASTER (captured real completed turn wire and -p output (r3c1) must be PASS with usage model kimi-code/kimi-for-coding-highspeed)
    def test_real_completed_pass(self):
        ev = O.wire_events(fx("real_wire_completed_turn_r3c1.jsonl"))
        out = fx("real_p_completed_r3c1.out")
        r = O.k4_turn(1, 0, out, ev, "session_e0ad8a40-71a1-42ac-8313-54c1bd6bfe5d")
        self.assertEqual(r["verdict"], "PASS")
        self.assertEqual(r["evidence"]["usage_model"], "kimi-code/kimi-for-coding-highspeed")

    # oracle: SPECIFIED (T3: identity must match the run's own session, otherwise PROVISIONAL; hand-stated)
    def test_completed_wrong_session_provisional(self):  # T3: identity must match the run's own session dir
        ev = O.wire_events(fx("real_wire_completed_turn_r3c1.jsonl"))
        self.assertEqual(O.k4_turn(1, 0, fx("real_p_completed_r3c1.out"), ev, "session_other")["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (with usage.record removed by the test from the captured wire the verdict is PROVISIONAL; hand-stated)
    def test_completed_without_usage_provisional(self):
        ev = [e for e in O.wire_events(fx("real_wire_completed_turn_r3c1.jsonl")) if e["type"] != "usage.record"]
        sid = "session_e0ad8a40-71a1-42ac-8313-54c1bd6bfe5d"
        self.assertEqual(O.k4_turn(1, 0, fx("real_p_completed_r3c1.out"), ev, sid)["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (R5-m3/V12: answers 'NOT OK', 'OK, done', 'ok?', '' must FAIL while 'OK.' PASSes; hand-listed)
    def test_answer_must_equal_ok(self):  # R5-m3 / V12
        ev = O.wire_events(fx("real_wire_completed_turn_r3c1.jsonl"))
        sid = "session_e0ad8a40-71a1-42ac-8313-54c1bd6bfe5d"
        for said in ("NOT OK", "OK, done", "ok?", ""):
            out = fx("real_p_completed_r3c1.out").replace('"content":"OK"', json.dumps({"c": said})[1:-1].replace('"c"', '"content"'))
            self.assertEqual(O.k4_turn(1, 0, out, ev, sid)["verdict"], "FAIL", said)
        self.assertEqual(O.k4_turn(1, 0, fx("real_p_completed_r3c1.out").replace('"OK"', '"OK."'), ev, sid)["verdict"], "PASS")

    # oracle: SPECIFIED (a second assistant answer appended by the test must give FAIL)
    def test_two_answers_fail(self):
        ev = O.wire_events(fx("real_wire_completed_turn_r3c1.jsonl"))
        out = fx("real_p_completed_r3c1.out") + '{"role":"assistant","content":"OK"}\n'
        self.assertEqual(O.k4_turn(1, 0, out, ev, "session_e0ad8a40-71a1-42ac-8313-54c1bd6bfe5d")["verdict"], "FAIL")

    # oracle: GOLDEN_MASTER (captured real cancelled-turn wire (v290 fixture) with rc 124 must be FAIL)
    def test_real_cancelled_fails(self):
        self.assertEqual(O.k4_turn(1, 124, "", O.wire_events(fx("v290_wire_zero_call_cancelled.jsonl")), "s")["verdict"], "FAIL")

    # oracle: SPECIFIED (R3 X4: hand-listed malformed error shapes must give FAIL or BLOCKED_AUTH, never raise)
    def test_bad_shapes_never_crash(self):  # R3 X4
        for err in ({"details": [1]}, [1], "x", {"details": {"statusCode": "429"}, "message": 5}):
            r = O.k4_turn(1, 1, "", [{"type": "metadata"}, {"type": "turn.ended", "reason": "failed", "error": err}], "s")
            self.assertIn(r["verdict"], ("FAIL", "BLOCKED_AUTH"), err)

    # oracle: SPECIFIED (V9: removing 'retryable' from a captured weekly-quota record must not change BLOCKED_QUOTA_WEEKLY)
    def test_missing_retryable_irrelevant(self):  # V9: retryable is not an input any more
        rec = json.loads(json.dumps(by("APIProviderQuotaExhaustedError", "weekly")))
        rec["error"].pop("retryable")
        self.assertEqual(O.k4_turn(1, 1, "", self.wire_fail(rec), "s")["verdict"], "BLOCKED_QUOTA_WEEKLY")


class ShapeGate(unittest.TestCase):  # F6: validation is per check, never per binary
    # oracle: SPECIFIED (F6: PASS on version 2.9.1 for K1/K2/K8 stays PASS; hand-stated)
    def test_pass_on_validated_version_kept(self):
        for k in ("K1", "K2", "K8"):
            self.assertEqual(O.shape_gate(k, O.V("PASS", rc=0), "2.9.1")["verdict"], "PASS", k)

    # oracle: SPECIFIED (F6: PASS on unvalidated versions becomes PROVISIONAL carrying unvalidated_verdict PASS; hand-listed)
    def test_pass_on_unvalidated_version_provisional(self):
        for k, ver in (("K1", "2.9.0"), ("K2", None), ("K8", "9.9.9")):
            r = O.shape_gate(k, O.V("PASS", rc=0), ver)
            self.assertEqual(r["verdict"], "PROVISIONAL", (k, ver))
            self.assertEqual(r["evidence"]["unvalidated_verdict"], "PASS")

    # oracle: SPECIFIED (hand-stated: K4/K5 shapes validated for no version (empty tuples) so a K4 PASS is PROVISIONAL)
    def test_k4_k5_validated_for_no_version(self):  # the turn shapes come from pre-2.9.1 captures only
        self.assertEqual(O.SHAPES_VALIDATED["K4"], ())
        self.assertEqual(O.SHAPES_VALIDATED["K5"], ())
        self.assertEqual(O.shape_gate("K4", O.V("PASS"), "2.9.1")["verdict"], "PROVISIONAL")

    # oracle: SPECIFIED (R2-09: FAIL on an unvalidated shape is PROVISIONAL with unvalidated_verdict FAIL and effective FAIL; hand-stated)
    def test_fail_on_unvalidated_version_provisional(self):  # R2-09: an unvalidated shape proves neither direction
        r = O.shape_gate("K7", O.V("FAIL", "x"), None)
        self.assertEqual((r["verdict"], r["evidence"]["unvalidated_verdict"], O.effective_verdict(r)), ("PROVISIONAL", "FAIL", "FAIL"))

    # oracle: SPECIFIED (BLIND/SKIP/NEEDS_OPERATOR pass through the gate unchanged and FAIL on 2.9.1 stays FAIL; hand-stated)
    def test_non_verdicts_untouched(self):
        for v in ("BLIND", "SKIP", "NEEDS_OPERATOR"):
            self.assertEqual(O.shape_gate("K1", O.V(v), None)["verdict"], v)
        self.assertEqual(O.shape_gate("K1", O.V("FAIL"), "2.9.1")["verdict"], "FAIL")

    # oracle: SPECIFIED (a plain BLIND verdict has effective verdict BLIND; hand-stated)
    def test_effective_verdict_plain(self):
        self.assertEqual(O.effective_verdict(O.V("BLIND")), "BLIND")


class ClosedVocabulary(unittest.TestCase):  # kimi-supplied text is an exfiltration sink
    # oracle: SPECIFIED ('2.9.1\n' gives '2.9.1'; hostile, empty, None and unvalidated '9.9.9' give UNRECOGNISED; hand-listed)
    def test_closed_version(self):
        self.assertEqual(O.closed_version("2.9.1\n"), "2.9.1")
        for t in ("KIMI_EXFIL", "2.9.1 KIMI_EXFIL", "", None, "9.9.9"):
            self.assertEqual(O.closed_version(t), O.UNRECOGNISED, t)

    # oracle: INVARIANT (closed vocabulary: planted needle version text never appears in the record; version evidence is UNRECOGNISED)
    def test_binary_identity_never_copies_version_text(self):
        r = O.binary_identity("0" * 64, "KIMI_EXFIL_9f3a\n")
        self.assertNotIn("KIMI_EXFIL", json.dumps(r))
        self.assertEqual(r["evidence"]["version"], O.UNRECOGNISED)

    # oracle: INVARIANT (closed vocabulary: planted needle line never appears and no first_line key exists)
    def test_k2_keeps_no_first_line(self):
        r = O.k2_providers(0, "KIMI_EXFIL_line\n")
        self.assertNotIn("KIMI_EXFIL", json.dumps(r))
        self.assertNotIn("first_line", r["evidence"])

    # oracle: SPECIFIED (a valid model name is kept verbatim; a hostile multi-line string is not returned as is; hand-stated)
    def test_shaped(self):
        self.assertEqual(O._shaped("kimi-code/k3", O.MODEL_SHAPE), "kimi-code/k3")
        self.assertNotEqual(O._shaped("x y\nKIMI EXFIL", O.MODEL_SHAPE), "x y\nKIMI EXFIL")


class K5(unittest.TestCase):  # V13
    # oracle: SPECIFIED (V13: hand-written derivation table from K4 verdict to K5 verdict (quota/budget/needs-operator pass through; others SKIP))
    def test_derivation(self):
        self.assertEqual(O.k5_quota(O.V("BLOCKED_QUOTA_WEEKLY"))["verdict"], "BLOCKED_QUOTA_WEEKLY")
        self.assertEqual(O.k5_quota(O.V("NOT_RUN_BUDGET_ZERO"))["verdict"], "NOT_RUN_BUDGET_ZERO")
        self.assertEqual(O.k5_quota(O.V("NEEDS_OPERATOR"))["verdict"], "NEEDS_OPERATOR")
        for v in ("PASS", "FAIL", "BLOCKED_AUTH", "PROVISIONAL"):
            self.assertEqual(O.k5_quota(O.V(v))["verdict"], "SKIP", v)

    # oracle: SPECIFIED (F10: BLIND K4 gives BLIND K5 and the reason must not say 'did not hit')
    def test_blind_k4_is_blind_not_a_quota_claim(self):  # F10: nothing observed is not "no quota hit"
        r = O.k5_quota(O.V("BLIND"))
        self.assertEqual(r["verdict"], "BLIND")
        self.assertNotIn("did not hit", r["reason"])


# ------------------------------------------------------------------ round 4 (F-B): kimi-chosen numbers are closed
HEX64 = __import__("re").compile(r"[0-9a-f]{64}")
DIGITS3 = __import__("re").compile(r"[0-9]{3,}")


def open_values(o, path=()):
    """Independent of O.evidence_violations: every int/float, and every string carrying a run of 3+ digits (other
    than a 64-hex digest), anywhere in a record. A closed vocabulary needs neither."""
    if isinstance(o, dict):
        for k, v in o.items():
            yield from open_values(v, path + (k,))
    elif isinstance(o, (list, tuple)):
        for x in o:
            yield from open_values(x, path)
    elif isinstance(o, bool) or o is None:
        return
    elif isinstance(o, (int, float)):
        yield path, o
    elif isinstance(o, str) and DIGITS3.search(o) and not HEX64.fullmatch(o):
        yield path, o


def hostile_records():
    """Every kimi-derived oracle fed values kimi chooses (rc, protocolVersion, counts of listed servers)."""
    jev = [{"event": "PreToolUse", "command": "bash /x/jev-gate.sh"}] * 7
    k7ev = ([{"type": "metadata"}] + [{"type": "mcp.tools_discovered", "serverName": n} for n in ["kmcanary"] + [f"s{i}" for i in range(300)]]
            + [{"type": "mcp.server_failed", "serverName": "jev"}] * 420)
    gate = dict(snapshot_status="complete", resolution=["lit"], canary_resolution=list(O.CANARY_RESOLUTION))
    acp = lambda pv, rid=1: json.dumps({"jsonrpc": "2.0", "id": rid, "result": {"protocolVersion": pv, "agentInfo": {"name": "K", "version": "2.9.1"}}})  # noqa: E731
    recs = {
        "K0 unknown": O.binary_identity("0" * 64, "987654"),
        "K0 mismatch": O.binary_identity("238682d3febac908feba6777c2fc393fdbba7d7df173c532d2acc8e4d6d87aee", "2.9.0"),
        "K1 rc 173": O.k1_doctor(173, "FAIL config.toml x\n"),
        "K1 rc -9": O.k1_doctor(-9, "OK config.toml x\n"),
        "K1 status": O.k1_doctor(0, "SKIP config.toml x\n"),
        "K2 rc 203": O.k2_providers(203, ""),
        "K2 no row": O.k2_providers(0, "x\n"),
        "K6 7 gates": O.k6_hooks(cfg(hooks=jev), True, True),
        "K7 not loaded": O.k7_mcp(cfg(mcp_servers=None), "", {"mcpServers": {"jev": {}}}, k7ev, "kmcanary", **gate),
        "K7 dead key": O.k7_mcp(cfg(), "Unknown top-level key ignored by the v2 engine: mcp_servers\n", None, k7ev, "kmcanary"),
        "K8 pv 987654": O.k8_acp(201, acp(987654)),
        "K8 pv -7": O.k8_acp(0, acp(-7)),
        "K8 error": O.k8_acp(250, json.dumps({"id": 1, "error": {"code": -32000}})),
    }
    recs.update({f"{k} gated": O.shape_gate(k.split()[0], v, None) for k, v in list(recs.items())})
    return recs


class EvidenceClosed(unittest.TestCase):  # F-B: every number kimi can choose reaches evidence only as a closed value
    # oracle: DERIVED (independent walker open_values() (written separately from O.evidence_violations) finds no int/float/3+digit string in any hostile record, cross-checked with the oracle's own violation check)
    def test_no_open_value_in_any_kimi_check(self):
        for name, rec in hostile_records().items():
            with self.subTest(name):
                self.assertEqual(list(open_values(rec)), [], rec)
                self.assertEqual(O.evidence_violations(rec), [], rec)

    # oracle: SPECIFIED (positive control with hand-stated buckets (rc class 'nonzero'/'signal', '2+' counts, protocol flags) proving hostile inputs reached the oracles)
    def test_hostile_values_still_decide(self):  # positive control: the hostile inputs really reached the oracles
        r = hostile_records()
        self.assertEqual((r["K1 rc 173"]["verdict"], r["K1 rc 173"]["evidence"]["rc"]), ("FAIL", "nonzero"))
        self.assertEqual(r["K1 rc -9"]["evidence"]["rc"], "signal")
        self.assertEqual(r["K8 pv 987654"]["verdict"], "PASS")
        self.assertFalse(r["K8 pv 987654"]["evidence"]["protocol_version_is_requested"])
        self.assertTrue(O.k8_acp(0, fx("v291_acp_initialize.out"))["evidence"]["protocol_version_is_requested"])
        self.assertEqual(r["K7 not loaded"]["evidence"]["discovered_other_count"], "2+")
        self.assertEqual(r["K7 not loaded"]["evidence"]["server_failed_count"], "2+")
        self.assertEqual(r["K6 7 gates"]["evidence"]["jev_gate_hooks"], "2+")

    # oracle: SPECIFIED (hand-stated rc_class and bucket tables for fixed inputs)
    def test_closed_helpers(self):
        self.assertEqual([O.rc_class(x) for x in (None, 0, 1, 255, -9)], ["none", "zero", "nonzero", "nonzero", "signal"])
        self.assertEqual([O.bucket(x) for x in (0, 1, 2, 10**9)], ["0", "1", "2+", "2+"])

    # oracle: SPECIFIED (golden-bad: ten hand-built open-value records must each give a non-empty violation list; golden-good record gives [])
    def test_walker_flags_open_values(self):  # golden-bad: the walker the CLI relies on must see every member
        bad = {
            "int": O.V("PASS", "", rc=173),
            "float": O.V("PASS", "", rc=1.5),
            "nested int": O.V("PASS", "", x={"rc": 7}),
            "int in list": O.V("BLIND", "", resolution=["lit", 4]),
            "unknown key": O.V("PASS", "", leak="KIMI_EXFIL"),
            "value outside its set": O.V("PASS", "", rc="173"),
            "digits in reason": O.V("FAIL", "doctor exited 173"),
            "digits in unvalidated reason": O.V("PROVISIONAL", "", unvalidated_verdict="FAIL", unvalidated_reason="exit 987654"),
            "bad iterations": dict(O.V("PASS"), iterations=["PASS", "987654"]),
            "bad digest": O.V("BLIND", "", sha256="not-a-digest"),
        }
        for name, rec in bad.items():
            with self.subTest(name):
                self.assertNotEqual(O.evidence_violations(rec), [], rec)
        self.assertEqual(O.evidence_violations(O.V("PASS", "", sha256="0" * 64, version="2.9.1")), [])  # golden-good

    # oracle: INVARIANT (violation output never contains the planted numeric/needle values)
    def test_violation_paths_never_carry_values(self):
        out = O.evidence_violations(O.V("PASS", "", rc=987654, leak="KIMI_EXFIL_9f3a"))
        self.assertTrue(out)
        self.assertNotIn("987654", json.dumps(out))
        self.assertNotIn("KIMI_EXFIL", json.dumps(out))


if __name__ == "__main__":
    unittest.main()
