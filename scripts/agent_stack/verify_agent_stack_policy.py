#!/usr/bin/env python3
"""scripts/agent_stack/verify_agent_stack_policy.py

Purpose : READ-ONLY verifier for the agent-stack security posture. Answers one
          question with evidence: "is every declared agent platform configured the
          way policy.tsv requires, and if not, exactly which key, in which file,
          must change?" It never writes, never launches an agent, never reads a
          credential value.
          Findings come from three CLASSES, not three instances (§11.4.224):
            fail-open default · duplicate config authority · unbounded hook
          plus the SC-12 dangling-MCP-grant class. A NEW instance of a known
          class fails the same check the moment it is declared in policy.tsv.
Usage   : verify_agent_stack_policy.py [--home DIR] [--root DIR] [--project DIR]...
                                     [--policy FILE] [--json] [--selftest] [--quiet]
          default --home $HOME --root <the repository this script lives in>
          --selftest runs the golden-good / golden-bad / negative-control fixtures
            in a throwaway temp dir (never the real $HOME) and reports them; it is
            the gate's own proof that the classes fire AND that they do not
            over-fire (§11.4.201(1): a false refusal is as serious as a false pass).
Inputs  : policy.tsv (HELIX_AGENT_STACK_POLICY), the platform config files, $HOME
          for home-root detection.
Outputs : stdout: one "<STATUS>\t<RULE>\t<PATH>\t<KEY>" line per finding + a
          SUMMARY line (or JSON with --json).
Exit    : 0 PASS · 1 FAIL · 2 BLIND (undecided: the files could not be judged) ·
          3 SKIP-only · 4 usage/internal error. 4 is never a pass.
Side-effects: NONE (read-only). --selftest writes only inside mktemp -d and
          removes it on exit.
Deps    : python3 >= 3.8 (stdlib only).
Cross-refs: §11.4.252 · §11.4.201(6)(7) · §11.4.287 · §11.4.232 · §11.4.106 ·
          §11.4.280 · docs/manuals/agent_stack_policy_manual.md ·
          docs/guides/agent_stack_safe_defaults_guide.md
Classification: universal (§11.4.17).
"""

import argparse
import json
import os
import shutil
import sys
import tempfile

SELF_DIR = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, SELF_DIR)

import agent_stack_lib as L  # noqa: E402  (path set above on purpose)

REPO_ROOT = os.path.dirname(os.path.dirname(SELF_DIR))


def run(home, root, projects, policy_file, constitution_root=None):
    rows = L.load_policy(policy_file)
    return L.analyze(
        rows,
        home,
        root,
        projects,
        constitution_root=constitution_root if constitution_root is not None else REPO_ROOT,
    )


# ── fixtures (§11.4.201(1): golden-good AND golden-bad AND a negative control) ─
def _write(path, payload):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as fh:
        if isinstance(payload, str):
            fh.write(payload)
        else:
            json.dump(payload, fh, indent=2)
            fh.write("\n")


def fixture_golden_bad(home, root):
    """Every class in its dangerous state. Each targeted rule MUST FAIL."""
    _write(
        os.path.join(home, ".claude", "settings.local.json"),
        {
            "enabledMcpjsonServers": ["jev"],
            "enableAllProjectMcpServers": True,
            "hooks": {
                "PreToolUse": [
                    {"matcher": "Bash", "hooks": [{"type": "command", "command": "echo guard"}]}
                ],
                "UserPromptSubmit": [
                    {"hooks": [{"type": "command", "command": "echo prompt"}]}
                ],
            },
        },
    )
    _write(
        os.path.join(home, ".claude", "settings.json"),
        {
            "enableAllProjectMcpServers": True,
            "permissions": {"allow": ["mcp__ghost__*"], "defaultMode": "bypassPermissions"},
            "hooks": {"PreToolUse": [{"hooks": [{"type": "command", "command": "echo g"}]}]},
        },
    )
    _write(
        os.path.join(home, ".qwen", "settings.json"),
        {
            "mcp": {"enableAllProjectMcpServers": True},
            "general": {"defaultPermissionMode": "dont_ask"},
            "permissions": {"trustDirectories": [home]},
        },
    )
    _write(os.path.join(home, ".claude.json"), {"mcpServers": {"alpha": {"command": "a"}}})
    _write(os.path.join(home, ".claude", ".mcp.json"), {"mcpServers": {"beta": {"command": "b"}}})
    _write(
        os.path.join(home, ".config", "opencode", "opencode.json"),
        {"mcp": {"alpha": {"type": "local"}}, "permission": "allow"},
    )
    _write(
        os.path.join(home, ".config", "opencode", "opencode.jsonc"),
        {"mcp": {"servers": {"gamma": {"type": "local"}}}},
    )
    _write(os.path.join(home, ".config", "opencode", "plugin", "jev.js"), "// gate one\n")
    _write(os.path.join(home, ".config", "opencode", "plugins", "jev-gate.js"), "// gate two\n")
    _write(os.path.join(home, ".pi", "agent", "mcp.json"), {"mcpServers": {"delta": {}}})
    _write(os.path.join(root, ".mcp.json"), {"mcpServers": {}})
    # The repo-scope emitter rows need a fixture emitter, or their verdict is BLIND
    # rather than a class result. golden-bad's emitter writes hooks with NO budget.
    _write(os.path.join(root, "scripts", "install_action_prefix.sh"), "#!/bin/sh\n# hook emitter with no budget\n")
    _write(
        os.path.join(root, "scripts", "label-sync", "install_label_sync.sh"),
        "#!/bin/sh\n# ${timeout} is present here, so this half passes\n",
    )


def fixture_golden_good(home, root):
    """Every class in its safe state. NOTHING may FAIL (the false-refusal guard)."""
    _write(
        os.path.join(home, ".claude", "settings.local.json"),
        {"enabledMcpjsonServers": ["jev"], "enableAllProjectMcpServers": False},
    )
    _write(
        os.path.join(home, ".claude", "settings.json"),
        {
            "enableAllProjectMcpServers": False,
            "permissions": {"defaultMode": "default", "allow": ["mcp__alpha__query"]},
            "hooks": {
                "PreToolUse": [
                    {
                        "matcher": "Bash",
                        "hooks": [{"type": "command", "command": "echo guard", "timeout": 10}],
                    }
                ],
                "UserPromptSubmit": [
                    {"hooks": [{"type": "command", "command": "echo prompt", "timeout": 5}]}
                ],
            },
        },
    )
    _write(
        os.path.join(home, ".qwen", "settings.json"),
        {
            "mcp": {"enableAllProjectMcpServers": False},
            "general": {"defaultPermissionMode": "ask"},
            "permissions": {"trustDirectories": [os.path.join(home, "Projects", "one")]},
        },
    )
    _write(os.path.join(home, ".claude.json"), {"mcpServers": {"alpha": {"command": "a"}}})
    _write(os.path.join(home, ".config", "opencode", "opencode.json"), {"mcp": {"alpha": {}}, "permission": "ask"})
    _write(os.path.join(home, ".pi", "agent", "mcp.json"), {"mcpServers": {"delta": {}}})
    _write(os.path.join(root, ".mcp.json"), {"mcpServers": {}})
    _write(
        os.path.join(root, "scripts", "install_action_prefix.sh"),
        '#!/bin/sh\n# every entry carries "timeout": 10\n',
    )
    _write(
        os.path.join(root, "scripts", "label-sync", "install_label_sync.sh"),
        '#!/bin/sh\n# every entry carries "timeout": 5\n',
    )
def fixture_blind(home, root):
    """An unreadable settings file MUST be BLIND — never a PASS (§11.4.201(6))."""
    _write(os.path.join(home, ".claude", "settings.local.json"), "{ this is not json")


def _rules_at(findings, status):
    """The set of rule ids that produced `status` (a named-assertion read)."""
    return {f.rule for f in findings if f.status == status}


def selftest(policy_file):
    """Run the fixtures and assert the classes fire — and do not over-fire."""
    checks = []
    tmp = tempfile.mkdtemp(prefix="cm_agent_stack_selftest.")
    try:
        # ── golden-bad: every targeted rule must FAIL ──────────────────────
        bad_home = os.path.join(tmp, "bad", "home")
        bad_root = os.path.join(tmp, "bad", "proj")
        fixture_golden_bad(bad_home, bad_root)
        bad_findings, _ = run(bad_home, bad_root, [bad_root], policy_file, constitution_root=bad_root)
        bad_verdict, _counts = L.summarize(bad_findings)
        bad_failed = _rules_at(bad_findings, L.FAIL)
        expected_bad = {
            "FAILOPEN-CLAUDE-ENABLEALLPROJECTMCPSERVERS",
            "FAILOPEN-CLAUDE-PERMISSIONSDEFAULTMODE",
            "FAILOPEN-QWEN-MCPENABLEALLPROJECTMCPSERVERS",
            "FAILOPEN-QWEN-GENERALDEFAULTPERMISSIONMODE",
            "FAILOPEN-QWEN-PERMISSIONSTRUSTDIRECTORIES",
            "FAILOPEN-OPENCODE-PERMISSION",
            "HOOK-CLAUDE-TIMEOUT",
            "AUTH-CLAUDE-MCPSERVERS",
            "AUTH-OPENCODE-MCP",
            "GRANT-CLAUDE-PERMISSIONSALLOW",
            "EMITTER-CLAUDE-TIMEOUT",
            "PLUGINDIR-OPENCODE",
        }
        missing = sorted(expected_bad - bad_failed)
        rendered = ("; MISSING: " + ", ".join(missing)) if missing else ""
        checks.append(
            (
                "GOOD-BAD-CLASSES-FIRE",
                not missing and bad_verdict == L.FAIL,
                (f"verdict={bad_verdict}; {len(expected_bad) - len(missing)} of "
                 f"{len(expected_bad)} targeted rules FAIL{rendered}"),
            )
        )

        # ── golden-good: nothing may FAIL (the false-refusal guard) ────────
        good_home = os.path.join(tmp, "good", "home")
        good_root = os.path.join(tmp, "good", "proj")
        fixture_golden_good(good_home, good_root)
        good_findings, _ = run(good_home, good_root, [good_root], policy_file, constitution_root=good_root)
        good_verdict, _ = L.summarize(good_findings)
        good_failed = _rules_at(good_findings, L.FAIL)
        good_blind = _rules_at(good_findings, L.BLIND)
        checks.append(
            (
                "GOOD-GOOD-NO-FALSE-REFUSAL",
                not good_failed and not good_blind and good_verdict == L.PASS,
                (f"verdict={good_verdict}; FAIL={sorted(good_failed) or 'none'} "
                 f"BLIND={sorted(good_blind) or 'none'} (a verifier that refuses a correct "
                 f"stack is itself the defect, §11.4.201(1))"),
            )
        )

        # ── negative control: a granted server that IS declared must not fire ─
        declared = L.declared_servers(
            [L.load_config(os.path.join(good_home, ".claude.json"))]
        )
        status, detail, offs = L.evaluate_grant(
            L.load_config(os.path.join(good_home, ".claude", "settings.json")),
            "permissions.allow",
            declared,
        )
        checks.append(
            (
                "NEGATIVE-CONTROL-DECLARED-GRANT-PASSES",
                status == L.PASS and not offs,
                (f"a grant naming the DECLARED server `alpha` is {status} ({detail}) — the rule "
                 f"must not fire on a resolvable grant"),
            )
        )

        # ── blind: an unparseable file must be BLIND, never PASS ───────────
        blind_home = os.path.join(tmp, "blind", "home")
        blind_root = os.path.join(tmp, "blind", "proj")
        fixture_blind(blind_home, blind_root)
        blind_findings, _ = run(blind_home, blind_root, [blind_root], policy_file, constitution_root=blind_root)
        blind_verdict, _ = L.summarize(blind_findings)
        blind_rules = _rules_at(blind_findings, L.BLIND)
        checks.append(
            (
                "BLIND-NOT-PASS",
                blind_verdict in (L.BLIND, L.FAIL)
                and "FAILOPEN-CLAUDE-ENABLEALLPROJECTMCPSERVERS" in blind_rules,
                (f"an unparseable settings file yields BLIND for its rules "
                 f"(verdict={blind_verdict}, rules={sorted(blind_rules) or 'none'}): undecided "
                 f"is never reported as safe"),
            )
        )
    finally:
        # The only directory this script ever deletes is the mktemp -d it created;
        # assert that before deleting, so a future edit cannot turn this into a
        # recursive delete of something else (§11.4.287).
        if os.path.abspath(tmp).startswith(os.path.abspath(tempfile.gettempdir()) + os.sep):
            shutil.rmtree(tmp, ignore_errors=True)

    failed = [c for c in checks if not c[1]]
    for name, ok, detail in checks:
        print(f"{'PASS' if ok else 'FAIL'}\t{name}\t{detail}")
    verdict = L.FAIL if failed else L.PASS
    print(f"SUMMARY\t{verdict}\t{len(checks) - len(failed)} of {len(checks)} selftest checks hold")
    return L.exit_code_for(verdict)


def main(argv):
    ap = argparse.ArgumentParser(add_help=True, description="read-only agent-stack posture verifier")
    ap.add_argument("--home", default=os.environ.get("HOME", ""))
    ap.add_argument("--root", default=REPO_ROOT)
    ap.add_argument("--project", action="append", default=None, help="project root to check (repeatable; default: --root)")
    ap.add_argument("--policy", default="")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--quiet", action="store_true", help="only the SUMMARY line")
    args = ap.parse_args(argv)

    # The policy ships BESIDE this script (it is the mechanism's own DATA), so the
    # default is never resolved against the project being CHECKED: a consumer that
    # vendors the constitution would otherwise silently fall back to no policy.
    policy_file = args.policy or os.environ.get(L.POLICY_ENV) or os.path.join(SELF_DIR, "policy.tsv")
    if args.selftest:
        return selftest(policy_file)
    if not args.home:
        print("verify_agent_stack_policy: no --home and $HOME is empty — cannot judge home-root rules", file=sys.stderr)
        return 4
    projects = args.project or [args.root]
    try:
        findings, _offenders = run(os.path.abspath(args.home), os.path.abspath(args.root), projects, policy_file)
    except L.PolicyError as exc:
        print(f"verify_agent_stack_policy: POLICY ERROR: {exc}", file=sys.stderr)
        return 4
    if args.json:
        status, counts = L.summarize(findings)
        print(json.dumps({"status": status, "counts": counts, "findings": [f.as_dict() for f in findings]}, indent=2))
    elif args.quiet:
        status, counts = L.summarize(findings)
        rendered = " ".join(f"{k}={counts[k]}" for k in sorted(counts))
        print(f"SUMMARY\t{status}\t{rendered}")
    else:
        L.emit(findings)
    status, _counts = L.summarize(findings)
    return L.exit_code_for(status)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
