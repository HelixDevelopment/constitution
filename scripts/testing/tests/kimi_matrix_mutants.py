#!/usr/bin/env python3
"""Paired mutations for the structural Kimi matrix harness. Each mutant applies EXACTLY ONE textual replacement
(the old text must occur exactly once) to a scratch copy of scripts/testing, then runs test_kimi_live_matrix.sh
on that copy (tier A in the outer trap sandbox; tier B as well for mutants marked B). A mutant is KILLED when
the suite exits non-zero. An unmutated copy runs first as the control needle (it must pass). Every run must
leave the account-kimi trap untouched. Usage: kimi_matrix_mutants.py [--json OUT] [--only ID,ID]"""
import json
import os
import pathlib
import shutil
import signal
import subprocess
import sys
import tempfile

HERE = pathlib.Path(__file__).resolve().parent
TT = HERE.parent
RUNNER = HERE / "test_kimi_live_matrix.sh"
O, C, L = "kimi_matrix/oracles.py", "kimi_matrix/collect.py", "kimi_matrix/cli.py"

# (id, old finding class/member it guards, file, old, new, tier)
MUTANTS = [
    ("O01", "exit precedence (FAIL first)", O, '    if "FAIL" in vs:\n        return 1', '    if "FAIL" in vs:\n        return 2', "A"),
    ("O02", "empty set is BLIND, never PASS", O, "return 2  # nothing measured", "return 0  # nothing measured", "A"),
    ("O03", "BLOCKED is not PASS", O, "if vs & set(BLOCKED):\n        return 4", "if vs & set(BLOCKED):\n        return 0", "A"),
    ("O04", "A: binary identity", O, "    if known != v:", "    if False:", "A"),
    ("O05", "E/V5: doctor rc", O, '    if rc != 0:\n        return V("FAIL", f"doctor exited', '    if False:\n        return V("FAIL", f"doctor exited', "A"),
    ("O06", "D: doctor control needle", O, "    if not m:  # control needle", "    if False and not m:  # control needle", "A"),
    ("O07", "R5-I3/V1: K2 row", O, '    if not _PROV_LINE.search(out or ""):', "    if False:", "A"),
    ("O08", "R5-I3/V1: K2 rc", O, '    if rc != 0:\n        return V("FAIL", f"provider list exited', '    if False:\n        return V("FAIL", f"provider list exited', "A"),
    ("O09", "B: ambient region env", O, "    if env:\n", "    if False:\n", "A"),
    ("O10", "NEW-4: stale region marker", O, "    if marker and marker != eff:", "    if False:", "A"),
    ("O11", "Q: base_url host mismatch", O, '    if not (host == want or host.endswith("." + want)):', "    if False:", "A"),
    ("O12", "Q: host suffix boundary", O, 'host.endswith("." + want)', "host.endswith(want)", "A"),
    ("O13", "R5-I4/V3: wire selector escaping", O, 'r"^sessions/wd_" + re.escape(run_name)', 'r"^sessions/wd_" + run_name', "A"),
    ("O14", "H: wire created after start", O, "and created >= started_ms", "", "A"),
    ("O15", "D: K7 canary needle", O, "    if canary not in found:", "    if False:", "A"),
    ("O16", "K7 dead key needs doctor proof", O, ' and "mcp_servers" in doctor_ignored_keys(doctor_out)', "", "A"),
    ("O17", "K6 hook canary", O, "    if not canary_fired:", "    if False:", "A"),
    ("O18", "V8: ACP reply id", O, '        if j.get("id") != 1:', "        if False:", "A"),
    ("O19", "V8: ACP agent name non-empty", O, "and isinstance(name, str) and name.strip()", "and isinstance(name, str)", "A"),
    ("O20", "V6: dead refresh token", O, "    if rexp < now:", "    if False:", "A"),
    ("O21", "K9 expired, no refresh", O, '        if exp >= now:\n            return V("PASS", "access token unexpired; no refresh token"',
     '        if True:\n            return V("PASS", "access token unexpired; no refresh token"', "A"),
    ("O22", "R5-I2/V2: weekly quota window", O, '    if re.search(r"weekly|7-day", msg, re.I):', "    if False:", "A"),
    ("O23", "R5-I2/V2: quota by error name", O, 'e.get("name") == "APIProviderQuotaExhaustedError" or ', "", "A"),
    ("O24", "V12: exact OK", O, '        if said != ["OK"]:', "        if not said:", "A"),
    ("O25", "H: stdout session id must match", O, "sid and sid == session_dir_name)", "sid)", "A"),
    ("O26", "auth refusal is not FAIL/quota", O, '    if ev["error"]["status_code"] == "unauthorized" or', '    if False and', "A"),
    ("O27", "V13: K5 derived from K4", O, '    if v.startswith("BLOCKED_QUOTA"):', "    if False:", "A"),
    ("O28", "P1: budget 0 means no turn", O, "    if budget < 1:", "    if budget < 0:", "A"),
    ("C01", "P1/S: --unshare-net", C, '    a.append("--unshare-net")', "    pass", "A"),
    ("C02", "P2/B: --clearenv", C, '"--new-session", "--clearenv"]', '"--new-session"]', "A"),
    ("C03", "P2/B: exact env allowlist", C, '"TERM": "dumb"}', '"TERM": "dumb", **os.environ}', "A"),
    ("C04", "C/S: account home replaced by fixture", C, '"--bind", plan.fixture_home, plan.account_home,', '"--bind", plan.fixture_home, plan.fixture_home,', "A"),
    ("C05", "C: fixture outside account home", C, '    if fh == ah or fh.startswith(ah + "/"):', "    if False:", "A"),
    ("C08", "F: timeout is a capture", C, '        return Captured(None, "", "timeout", True)', "        raise", "A"),
    ("C09", "D: sandbox probe sees the network", C, 'ifaces == ["lo"] and ', "", "B"),
    ("L06", "G/m: overrides never write docs/qa", L, "    if (a.kimi_home or a.bin) and (not a.evid_dir or _inside(a.evid_dir, docs_qa)):", "    if False:", "A"),
    ("L07", "determinism: N iterations agree", L, "        if len(set(vs)) != 1:", "        if False:", "A"),
    ("L10", "S: real-state tripwire", L, '    if not summary["real_state_tripwire"]["all_unchanged"]:', "    if False:", "A"),
    ("L11", "S: scratch removed", L, "        r.cleanup()", "        pass", "A"),
    ("L12", "D: canaries planted", L, '    C.add_canaries(fh / ".kimi-code", home_view, home_view + "/.kmcanary.py")', "    pass", "B"),
    ("L13", "evidence dir must be new", L, "    if evid.exists():", "    if False:", "A"),
    ("L14", "K10 siblings of the target home only", L, 'r.kh.parent.glob(r.kh.name + "-*")', 'pathlib.Path(acct).glob(".kimi-code-*")', "B"),
    # ---- R2 guards (F1 seal, F2/F14 no live mode, F4 no credential read, F5/F6/F9/F10 oracle honesty, F7 probe, F8 redaction)
    ("O29", "F6: shape gate (PASS only for a captured version)", O, "or version in SHAPES_VALIDATED[check]:", "or True:", "A"),
    ("O30", "F5: K3 never PASS/FAIL without capture", O, '    if r["verdict"] == "BLIND":\n        return r\n    return V("PROVISIONAL"', '    if True:\n        return r\n    return V("PROVISIONAL"', "A"),
    ("O33", "F10: K5 BLIND when K4 BLIND", O, '    if v == "BLIND":\n        return V("BLIND", "derived from K4', '    if False:\n        return V("BLIND", "derived from K4', "A"),
    ("O34", "F10: K5 NEEDS_OPERATOR passthrough", O, '    if v == "NEEDS_OPERATOR":', "    if False:", "A"),
    ("C10", "F1: sha re-check before every use", C, "        if sha != plan.binary.sha256:", "        if False:", "A"),
    ("C12", "F1: memfd sealed against writes", C, "fcntl.F_SEAL_WRITE | fcntl.F_SEAL_GROW | fcntl.F_SEAL_SHRINK | fcntl.F_SEAL_SEAL", "fcntl.F_SEAL_SEAL", "B"),
    ("C13", "F7: probe socket needle exact", C, "    sockets_ok = socks == [needle_sock]", "    sockets_ok = needle_sock in socks", "A"),
    ("C14", "F7: probe mounts allowed", C, "    mounts_ok = bool(mounts) and all(_mount_allowed(m, acct) for m in mounts)", "    mounts_ok = True", "A"),
    ("C15", "F7: probe needles must be seen", C, "    needles_seen = needle_sock in socks and needle_cred in creds", "    needles_seen = True", "A"),
    ("C16", "F7: --unshare-pid (probe PIDS)", C, '    pid_ns_ok = kv.get("PIDS", "").isdigit() and int(kv["PIDS"]) <= 8', "    pid_ns_ok = True", "A"),
    ("C17", "F7: --new-session (probe SID)", C, 'kv.get("SID", "0").strip() != "0"', "True", "A"),
    ("C18", "F7: minimal root (no host /)", C, '    binds, links = ["/usr", "/etc"], []', '    binds, links = ["/", "/usr", "/etc"], []', "B"),
    ("L03", "F2: K4 is NEEDS_OPERATOR, not a quiet budget-zero", L, '            checks["K4"] = O.V("NEEDS_OPERATOR", LIVE_BLOCKED)', '            checks["K4"] = O.V("NOT_RUN_BUDGET_ZERO", LIVE_BLOCKED)', "A"),
    ("L04", "F4: login state by stat, content never read", L, '    elif not (r.kh / "credentials" / base).is_file():', '    elif not (r.kh / "credentials" / base).read_text():', "A"),
    ("L05", "F6: static checks shape-gated", L, "    return {k: O.shape_gate(k, v, version) for k, v in raw.items()}, doc.out", "    return raw, doc.out", "A"),
    ("L09", "R05: credentials dir listed in the tripwire", L, '    out["credentials_dir"] = {n: C.stat_sig(d / n) for n in sorted(os.listdir(d))} if d.is_dir() else None', '    out["credentials_dir"] = None', "A"),
    ("L16", "F1: evidence names the sealed bytes' sha", L, '"kimi_bin_sha256": r.sealed.sha256,', '"kimi_bin_sha256": "0" * 64,', "A"),
    ("L17", "evidence never names the account (home masked)", L, "    checks, summary = mask_home(checks, acct), mask_home(summary, acct)\n", "", "A"),
    # ---- round 3 (R2-01..R2-14): retargeted and new guards; N01/N09/N11/N13 adopted verbatim from the r2 review
    ("N01", "R2-06: seal opens the source O_NOFOLLOW", C, "src = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)", "src = os.open(path, os.O_RDONLY)", "A"),
    ("N09", "R2-06: region marker must be a bare word", C, 'if not re.fullmatch(r"[A-Za-z-]{1,32}\\s*", text):', "if False:", "A"),
    ("N11", "R2-06: two own wires are BLIND", L, "    if len(wires) > 1:\n        k6 = k7", "    if False:\n        k6 = k7", "A"),
    ("N13", "R2-06: remove_tree stays under its root", C, '    if not u or u == "/" or not p.startswith(u + os.sep):', '    if not u or u == "/":', "A"),
    ("C07", "P2: runner env", C, 'env={"PATH": HOST_PATH}, pass_fds=(fd, *extra))', "env=None, pass_fds=(fd, *extra))", "A"),
    ("C11", "F1: binary passed as the verified per-call fd", C, '"--file", str(bin_fd), BIN_VIEW]', '"--file", str(plan.binary.fd), BIN_VIEW]', "A"),
    ("C19", "R2-02: allowlist leaf rejects secretish values", C, "and re.fullmatch(x, v) is not None and not secretish(v)", "and re.fullmatch(x, v) is not None", "A"),
    ("C20", "R2-02: keys outside the schema are dropped", C, "            if spec is None:\n                self.dropped += 1\n                continue", "            if spec is None:\n                out[k] = v\n                continue", "A"),
    ("C21", "R2-02: secretish random-segment rule", C, "    return any(len(seg) >= 20", "    return False and any(len(seg) >= 20", "A"),
    ("C22", "R2-02: leak check after writing", C, "    if leaks or not reparsed_ok:", "    if not reparsed_ok:", "A"),
    ("C23", "R2-02: value after a secret flag drops the server", C, '            return None, "dropped"  # a value after a secret-named flag', '            pass  # a value after a secret-named flag', "A"),
    ("C24", "R2-02: secretish mcp arg not copied", C, "        if secretish(a):\n            reduced = True", "        if False:\n            reduced = True", "A"),
    ("C25", "R2-02: leak check catches a survivor inside a kept string", C, "            if inside or whole_elsewhere or", "            if whole_elsewhere or", "A"),
    ("C26", "R2-05: seccomp denies every keyring syscall", C, 'DENIED_SYSCALLS = {"add_key": 248, "request_key": 249, "keyctl": 250}', 'DENIED_SYSCALLS = {"request_key": 249}', "A"),
    ("C27", "R2-05: seccomp filter installed", C, '    a += ["--seccomp", str(seccomp_fd)]', "    pass", "A"),
    ("C28", "R2-05: UTS namespace + fixed hostname", C, '"--unshare-uts", "--hostname", SANDBOX_HOSTNAME, ', "", "A"),
    ("C29", "R2-05: nested user namespaces disabled", C, '"--disable-userns", ', "", "A"),
    ("C30", "R2-05: side-channel needles gate the probe", C, "    ok = ok and cap2.rc == 0 and all(side.values())", "    ok = ok and cap2.rc == 0", "A"),
    ("C31", "R2-05: keyctl needle", C, '"keyring_keyctl_denied": kv.get("KEYCTL") == "EPERM",', '"keyring_keyctl_denied": True,', "A"),
    ("C32", "R2-05: /proc/keys emptied", C, '    for fd, dest in zip(empty_fds, EMPTIED_PROC):\n        a += ["--ro-bind-data", str(fd), dest]', "    pass", "B"),
    ("C33", "R2-01: leaf opened O_NOFOLLOW", C, "os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=dfd)", "os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC, dir_fd=dfd)", "A"),
    ("C34", "R2-01: directories opened O_NOFOLLOW", C, "_DIR = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW | os.O_CLOEXEC", "_DIR = os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC", "A"),
    ("C35", "R2-01: symlink entries refused when listing", C, "                if e.is_symlink():\n                    raise", "                if False:\n                    raise", "A"),
    ("C36", "R2-01: non-regular leaf refused", C, '            raise Unsafe(f"not_a_regular_file:{parts[-1]}")', "            pass", "A"),
    ("C38", "R2-04: resolver output validated", C, "    if cap.rc != 0 or any(c not in RESOLUTION_CLASSES for c in out):", "    if False:", "A"),
    ("C39", "R2-04: ~/ form expanded inside the sandbox", C, """"~/"*|'$HOME/'*|""", """'$HOME/'*|""", "B"),
    ("C40", "R3: oauth.key is a name leaf, not vetoed by secretish()", C, '"oauth": {"key": ("name", ', '"oauth": {"key": ("re", ', "A"),
    ("C41", "R3: name leaf exact (no smuggling)", C, 'r"oauth/kimi-code(?:-env-[0-9a-f]{16})?"', 'r"oauth/[A-Za-z0-9][A-Za-z0-9_.-]{0,95}"', "A"),
    ("C42", "R3: leak check name exemption", C, 'secretish(c) and not own_name)', 'secretish(c))', "A"),
    ("C43", "R3: name exemption own path only", C, 'own_name = path in NAME_LEAVES and', 'own_name = True or', "A"),
    ("C44", "R3: models entries kimi needs are kept", C, '"models": {"*key": _MODEL_ID', '"_models": {"*key": _MODEL_ID', "A"),
    ("C45", "R3: bool is not an int leaf", C, 'not isinstance(v, bool) and x <= v', 'x <= v', "A"),
    ("C46", "R3: list items vetted by secretish()", C, '                                                                    and not secretish(e) for e in v', '                                                                    for e in v', "A"),
    ("C47", "R3: wildcard keys vetted by secretish()", C, ' and not secretish(k):', ':', "A"),
    ("C48", "R3: bool leaf is type-exact", C, 'if kind == "bool":\n            return isinstance(v, bool)', 'if kind == "bool":\n            return True', "A"),
    ("O31", "R2-04: unresolved server is BLIND", O, "    if any(c in UNRESOLVED for c in resolution):", "    if False:", "A"),
    ("O32", "R2-04: resolver control needle (canary)", O, "    if canary_resolution != CANARY_RESOLUTION:", "    if False:", "A"),
    ("O35", "R2-02: changed snapshot entry is BLIND", O, '    if snapshot_status != "complete":', "    if False:", "A"),
    ("O36", "R2-04: empty resolution is instrument failure", O, "    if not isinstance(resolution, list) or not resolution:", "    if not isinstance(resolution, list):", "A"),
    ("O37", "R2-07: K8 without config is BLIND", O, "    if not config_present:", "    if False:", "A"),
    ("O38", "closed vocabulary: version text", O, "    return v if v in VALIDATED_BINARIES.values() else UNRECOGNISED", "    return v", "A"),
    ("O39", "closed vocabulary: other server names counted", O, '"discovered_known": [x for x in found if x in (canary, server)],', '"discovered_known": found,', "A"),
    ("O40", "closed vocabulary: shaped fields", O, "    return v if isinstance(v, str) and re.fullmatch(pattern, v) else UNRECOGNISED", "    return v", "A"),
    ("L01", "F2/F14: no live mode (refuse every live flag)", L, "    if a.live or a.approval is not None or a.pin_sha is not None or a.budget > 0:", "    if a.live and a.budget > 0:", "A"),
    ("L02", "F14: an approval file alone is refused", L, "    if a.live or a.approval is not None or a.pin_sha is not None or a.budget > 0:", "    if a.live or a.budget > 0:", "A"),
    ("L08", "R2-03: failed probe runs no kimi (K0 included)", L, "        if not r.isolation_proven:\n            for k in", "        if False:\n            for k in", "A"),
    ("L15", "R2-04: in-sandbox resolution passed to K7", L, "resolution=jev_res, canary_resolution=canary_res)", 'resolution=["lit"], canary_resolution=canary_res)', "A"),
    ("L18", "R2-03: Run.kimi refuses before the probe passed", L, "        if not self.isolation_proven:\n            raise", "        if False:\n            raise", "A"),
    ("L19", "R2-10: empty flag values refused", L, "    if a.live or a.approval is not None or a.pin_sha is not None or a.budget > 0:", "    if a.live or a.approval or a.pin_sha or a.budget > 0:", "A"),
    ("L20", "R2-01: refused read makes K6/K7 BLIND", L, "    except C.Unsafe as e:\n        v = O.V(", "    except ZeroDivisionError as e:\n        v = O.V(", "A"),
    ("L21", "R2-03: a tainted fixture is never prepared again", L, "        if str(fh) in self.tainted:", "        if False:", "A"),
    ("L22", "R2-11: source/sealed sha mismatch makes K0 BLIND", L, "            if r.source_sha != r.sealed.sha256:", "            if False:", "A"),
    # ---- round 4: reviewer-authored mutants R3M1..R3M7 (review round 3, F-G), adopted verbatim
    # R3M1 retargeted (round 4, F-B): the clamped integer it guarded no longer exists; the evidence is now a closed
    # boolean. The mutant keeps the reviewer's intent verbatim: put kimi's raw protocolVersion into the evidence.
    ("R3M1", "K8 protocolVersion clamp (exfiltration bound)", O,
     "protocol_version_is_requested=pv == ACP_PROTOCOL_VERSION", "protocol_version_is_requested=pv", "A"),
    ("R3M2", "mcp.json arg path: '..' component refused", C,
     '(ARG_PATH.fullmatch(a) and ".." not in a.split("/"))', "ARG_PATH.fullmatch(a)", "A"),
    ("R3M3", "seccomp: foreign arch jumps to KILL", C,
     "ins(jeq, 0, 4 + len(nrs), AUDIT_ARCH_X86_64)", "ins(jeq, 0, 0, AUDIT_ARCH_X86_64)", "A"),
    ("R3M4", "nested userns needle: only a closed set of errnos counts as denied", C,
     '"nested_userns_denied": kv.get("USERNS") in USERNS_DENIED,', '"nested_userns_denied": kv.get("USERNS") != "created",', "A"),
    ("R3M5", "iterations compared by effective (unvalidated) verdict", L,
     "vs = [O.effective_verdict(x[k]) for x in runs]", 'vs = [x[k]["verdict"] for x in runs]', "A"),
    ("R3M6", "mount allowlist: path-component boundary", C,
     'return any(m == p or m.startswith(p + "/") for p in ("/dev", "/proc") + ROOT_RO_BINDS)',
     'return any(m == p or m.startswith(p) for p in ("/dev", "/proc") + ROOT_RO_BINDS)', "A"),
    ("R3M7", "Run.kimi taints the fixture it runs in", L,
     "        self.tainted.add(p.fixture_home)\n        self.invocations.append",
     "        self.invocations.append", "A"),
    # ---- round 4: own mutants for the round-4 fixes (F-A .. F-E, D-1)
    ("O41", "F-A: a bare argument is unresolved", O, 'UNRESOLVED = ("no", "exp", "rel", "bare")', 'UNRESOLVED = ("no", "exp", "rel")', "A"),
    ("O45", "F-A: a class outside the closed set is BLIND", O, "    if any(c not in RESOLUTION_CLASSES for c in resolution):\n        return V(\"BLIND\"", "    if False:\n        return V(\"BLIND\"", "A"),
    ("C49", "F-A: resolver says bare, not resolved", C, "       else r=bare; fi ;;", "       else r=flag; fi ;;", "A"),
    ("C50", "F-A: first token must be an absolute executable (no builtin)", C, 'case "$p" in /*) if [ -x "$p" ]; then r=lit; else r=no; fi ;; *) r=no ;; esac', 'if [ -n "$p" ]; then r=lit; else r=no; fi', "A"),
    ("O42", "F-B: rc reaches evidence as a closed class", O, '    return "zero" if rc == 0 else "signal" if rc < 0 else "nonzero"', "    return rc", "A"),
    ("O44", "F-B: counts reach evidence as buckets", O, '    return "0" if n == 0 else "1" if n == 1 else "2+"', "    return n", "A"),
    ("O43", "F-B: walker rejects values outside a field's set", O, "            if not all(isinstance(x, str) and not isinstance(x, bool) and x in _CLOSED[key] for x in items):", "            if False:", "A"),
    ("O46", "F-B: no kimi number in a reason", O, 'f"doctor exited {rc_class(rc)}"', 'f"doctor exited {rc}"', "A"),
    ("L24", "F-B: CLI closes a leaking check to BLIND", L, "        if k in out and O.evidence_violations(out[k]):", "        if False:", "A"),
    ("L25", "F-B: failed-probe evidence is closed", L, 'kimi was not run", probe_ok=False)', 'kimi was not run", probe=probe)', "A"),
    ("C51", "F-D: every open failure is a refusal", C, '    return Unsafe(f"unreadable:{name}")\n\n\ndef _refusing', "    return e\n\n\ndef _refusing", "A"),
    ("C53", "F-D: OSError while reading is a refusal", C, "@_refusing\ndef read_beneath", "def read_beneath", "A"),
    ("C54", "F-D: OSError while listing is a refusal", C, "@_refusing\ndef _subdirs", "def _subdirs", "A"),
    ("C52", "F-D: cleanup unlocks mode-000 directories", C, "    _unlock_tree(p)\n    shutil.rmtree(p)", "    shutil.rmtree(p)", "A"),
    ("C55", "D-1: EINVAL is not a userns denial", C, 'USERNS_DENIED = ("ENOSPC", "EPERM")', 'USERNS_DENIED = ("ENOSPC", "EPERM", "EINVAL")', "A"),
    ("C56", "D-1: add_key needle uses the thread keyring", C, 'b"x", 1, -1)))', 'b"x", 1, -3)))', "A"),
    ("L23", "R2-08: unexpected error is exit 2", L, '        print(f"ERROR: harness failed: {type(e).__name__}; no verdict is claimed", file=sys.stderr)\n        return 2', '        raise', "A"),
    # ---- round 5: reviewer-authored mutants RV4M1..RV4M14 (review round 4, F4-B/F4-F), adopted verbatim
    ('RV4M1', 'schema: a reason with a 3+ digit run is refused', O,
     '            if not isinstance(v, str) or re.search(r"[0-9]{3,}", v):',
     '            if not isinstance(v, str):', "A"),
    ('RV4M2', 'schema: top-level keys other than verdict/evidence are walked', O,
     '        else:\n            leaf(k, k, v)\n    return out',
     '        else:\n            pass\n    return out', "A"),
    ('RV4M3', 'schema: K6 is a kimi-influenced check', O,
     'KIMI_CHECKS = ("K0", "K1", "K2", "K6", "K7", "K8")',
     'KIMI_CHECKS = ("K0", "K1", "K2", "K7", "K8")', "A"),
    ('RV4M4', 'schema: K0 is a kimi-influenced check', O,
     'KIMI_CHECKS = ("K0", "K1", "K2", "K6", "K7", "K8")',
     'KIMI_CHECKS = ("K1", "K2", "K6", "K7", "K8")', "A"),
    ('RV4M5', 'CLI: the BLIND replacement carries no value of the offending record', L,
     '                         closed_set_violation=True)\n    return out',
     '                         closed_set_violation=True, **out[k]["evidence"])\n    return out', "A"),
    ('RV4M6', 'schema: a boolean field refuses integers', O,
     '        if key in _BOOLS:\n            if not isinstance(v, bool):',
     '        if key in _BOOLS:\n            if not isinstance(v, (bool, int)):', "A"),
    ('RV4M7', 'schema: lists only where the field is a list', O,
     '            items = v if isinstance(v, list) and key in ("iterations", "discovered_known", "resolution",\n                                                         "canary_resolution") else [v]',
     '            items = v if isinstance(v, list) else [v]', "A"),
    ('RV4M8', 'schema: the verdict key is checked against the closed set', O,
     '        if k == "verdict":\n            if v not in VERDICTS:\n                out.append(k)',
     '        if k == "verdict":\n            pass', "A"),
    ('RV4M9', 'resolver: a first-token flag is not resolved', C,
     '    -*) if [ "$i" = 0 ]; then r=no; else r=flag; fi ;;',
     '    -*) r=flag ;;', "A"),
    ('RV4M10', 'resolver: an absolute token must exist inside the sandbox', C,
     '    /*) if [ -e "$t" ]; then r=lit; else r=no; fi ;;',
     '    /*) r=lit ;;', "A"),
    ('RV4M11', 'cleanup: every real directory of the tree is unlocked, not only the root', C,
     '                        if stat.S_ISDIR(os.fstat(cfd).st_mode):\n                            stack.append(cfd)',
     '                        if False:\n                            stack.append(cfd)', "A"),
    ('RV4M12', 'relabel-k4: a ValueError is a refusal (exit 3), not an unexpected error (exit 2)', L,
     '        except (ValueError, C.Unsafe) as e:',
     '        except C.Unsafe as e:', "A"),
    ('RV4M13', 'resolver: ~/ expansion is exp (unresolved), never lit', C,
     '      if [ -e "$e" ]; then r=exp; else r=no; fi ;;',
     '      if [ -e "$e" ]; then r=lit; else r=no; fi ;;', "A"),
    ('RV4M14', 'schema: kimi-chosen TEXT never reaches a reason (K8 error message)', O,
     '            return V("FAIL", "initialize returned an error", rc=rc_class(rc))',
     '            return V("FAIL", "initialize returned an error " + str(_dict(j.get("error")).get("message", "")), rc=rc_class(rc))', "A"),
    # ---- round 5: author mutants for the round-5 fixes (F4-A, F4-D, F4-E, F4-C, O-1)
    ('A5M1', 'F4-A: registered + resolved + not listed is BLIND, never a FAIL about the host', O,
     '    return V("BLIND", f"{server} is in mcp.json, copied unchanged and its tokens resolve',
     '    return V("FAIL", f"{server} is in mcp.json, copied unchanged and its tokens resolve', "A"),
    ('A5M2', 'F4-D: K3 compares the parsed host, never the netloc (userinfo/port)', O,
     '        host = u.hostname', '        host = u.netloc', "A"),
    ('A5M3', 'F4-D: a host of the other kimi region is its own closed class', O,
     '"other_kimi_region" if other else "not_kimi"', '"not_kimi"', "A"),
    ('A5M4', 'F4-D: K3 host match is suffix-on-a-dot, not substring', O,
     '    if not (host == want or host.endswith("." + want)):', '    if not (want in host):', "A"),
    ('A5M5', 'F4-D: only an http(s) base_url has a host', O,
     '    return host if u.scheme in ("http", "https") and host else None', '    return host if host else None', "A"),
    ('A5M6', 'F4-D: K10 counts siblings, never names them', O,
     '             sibling_count=bucket(len(siblings)))', '             siblings=sorted(siblings))', "A"),
    ('A5M7', 'F4-D: close_evidence walks the host-derived checks too', L,
     '    for k in O.KIMI_CHECKS + O.HOST_CHECKS:', '    for k in O.KIMI_CHECKS:', "A"),
    ('A5M8', 'F4-D: a closed-list field refuses items outside its set', O,
     '            if not (isinstance(v, list) and v and all(isinstance(x, str) and x in _CLOSED_LISTS[key] for x in v)):',
     '            if not isinstance(v, list):', "A"),
    ('A5M9', 'F4-E: two wires for one session id relabel nothing', L,
     '    if len(files) != 1:  # F4-E', '    if not files:  # F4-E', "A"),
    ('A5M10', 'F4-E: the relabel verdict is never above the offline rescore', L,
     '    if rescore["verdict"] not in ("PASS", "PROVISIONAL"):', '    if False:', "A"),
    ('A5M11', 'O-1: a deeply nested stdout line is unparseable, not a crash', O,
     '        except (ValueError, RecursionError):  # O-1: a deeply nested line is unparseable, not fatal\n            continue\n        if isinstance(j, dict):\n',
     '        except ValueError:\n            continue\n        if isinstance(j, dict):\n', "A"),
    ('A5M12', 'O-1: a deeply nested wire line is unparseable, not a crash', O,
     '        except (ValueError, RecursionError):  # O-1: a deeply nested line is unparseable, not fatal\n            continue\n        if isinstance(j, dict) and',
     '        except ValueError:\n            continue\n        if isinstance(j, dict) and', "A"),
    ('A5M13', 'F4-C: the ssh host keys are named as readable residuals', C,
     'the ssh host public keys /etc/ssh/ssh_host_ed25519_key.pub, ', 'the ssh host public keys ', "A"),
    ('A5M14', 'F4-C: the closed-value channel is stated, not denied', C,
     '    "closed_value_channel": "closed values', '    "closed_value_channel_dropped": "closed values', "A"),
]


def copy_tree(dst):
    root = pathlib.Path(dst, "tree")
    t = root / "scripts" / "testing"
    t.mkdir(parents=True)
    shutil.copytree(TT / "kimi_matrix", t / "kimi_matrix", ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copytree(TT / "tests", t / "tests", ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copy2(TT / "kimi_live_matrix.py", t / "kimi_live_matrix.py")
    return root


def run_suite(tree, tier, scratch):
    env = dict(os.environ, KM_TRAP_COUNT_FILE=str(pathlib.Path(scratch, "traps")))
    env.pop("KM_TIER_B", None)
    if tier == "A":
        env["KM_SKIP_TIER_B"] = "1"
    proc = subprocess.Popen(["bash", str(RUNNER), str(tree)], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            text=True, env=env, start_new_session=True)
    try:
        stdout, _ = proc.communicate(timeout=900)
        rc = proc.returncode
    except subprocess.TimeoutExpired:
        # A suite that never finishes is not a pass: the mutant is detected (KILLED, by timeout).
        # The runner was started in its own session, so its group id is its own pid; never signal a
        # group id <= 1 (§11.4.263).
        # TERM first so the runner's EXIT trap removes its scratch roots; KILL only if it does not stop.
        pgid = os.getpgid(proc.pid)
        if isinstance(pgid, int) and pgid > 1 and pgid == proc.pid:
            os.killpg(pgid, signal.SIGTERM)
            try:
                stdout, _ = proc.communicate(timeout=30)
            except subprocess.TimeoutExpired:
                os.killpg(pgid, signal.SIGKILL)
                stdout, _ = proc.communicate()
        else:
            stdout, _ = proc.communicate()
        rc = "timeout"
    traps = pathlib.Path(scratch, "traps").read_text().strip() if pathlib.Path(scratch, "traps").exists() else "UNKNOWN"
    return rc, traps, (stdout or "")[-600:]


def main(argv):
    out = argv[argv.index("--json") + 1] if "--json" in argv else None
    only = set(argv[argv.index("--only") + 1].split(",")) if "--only" in argv else None
    results, killed, survived, bad = [], 0, [], []
    with tempfile.TemporaryDirectory(prefix="kmmut_") as base:
        cdir = pathlib.Path(base, "control")
        tree = copy_tree(cdir)
        rc, traps, tail = run_suite(tree, "B", cdir)
        print(f"control (unmutated, tiers A+B): rc={rc} traps={traps}")
        if rc != 0 or traps != "0":
            print("BLIND: the unmutated copy does not pass; mutation results would mean nothing\n" + tail)
            return 2
        for mid, guards, rel, old, new, tier in MUTANTS:
            if only and mid not in only:
                continue
            d = pathlib.Path(base, mid)
            tree = copy_tree(d)
            f = tree / "scripts" / "testing" / rel
            src = f.read_text()
            n = src.count(old)
            if n != 1:
                bad.append(mid)
                results.append({"id": mid, "guards": guards, "status": f"INVALID (old text occurs {n} times)"})
                print(f"{mid} INVALID count={n}")
                continue
            f.write_text(src.replace(old, new))
            rc, traps, _ = run_suite(tree, tier, d)
            st = "KILLED" if rc != 0 else "SURVIVED"
            killed += st == "KILLED"
            if st == "SURVIVED":
                survived.append(mid)
            results.append({"id": mid, "guards": guards, "file": rel, "tier": tier, "status": st, "suite_rc": rc, "trap_invocations": traps})
            print(f"{mid} {st:8s} rc={rc} traps={traps} tier={tier}  {guards}")
            shutil.rmtree(d)
    total = sum(1 for r in results if r["status"] in ("KILLED", "SURVIVED"))
    summary = {"killed": killed, "total": total, "survived": survived, "invalid": bad,
               "trap_invocations_nonzero": [r["id"] for r in results if r.get("trap_invocations") not in ("0", None)],
               "results": results}
    print(f"KILLED {killed}/{total}; survived={survived}; invalid={bad}; nonzero traps={summary['trap_invocations_nonzero']}")
    if out:
        pathlib.Path(out).write_text(json.dumps(summary, indent=2) + "\n")
    return 0 if killed == total and not bad and not summary["trap_invocations_nonzero"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
