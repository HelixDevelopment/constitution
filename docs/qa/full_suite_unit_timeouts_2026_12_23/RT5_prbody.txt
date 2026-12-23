Draft: sweep-3 retest fixes (CON-PENDING-RETEST-FIXES-5). Based on main 69f6dd10; every unit was reproduced red in the runner's clean env (env -i, fresh HOME) before the fix.

Green after the fix (measured, runner or direct run): 739, 740, 752 (136 mutants killed, PASS), 772 (states runner PASS killed=19 survived=0), 778, 791, 792, 799 (ownership test 235 PASS, rc 0), 800 B1, 802, runner tests test_run_full_suite_go (80/0) and _preflight.

Not applied: 759 (test_render_register is green on main, TMPDIR-under-HOME is by design since #109); 758.sql (756-758 pass on main; the sweep failure was a missing sqlite3 on the sweep PATH; no DB edit; if ever needed it goes through `workable-items update --description`).

Round 1 review fixes (b515d512): F1 ownership B4 now keeps a live user alias, a live foreign link and a sibling-prefix dangling link (red under the reviewer mutant, green without); F2 GOPROXY=off for non-Go units that get the host Go caches (GOCACHE too, disclosed); F3 runner guide Isolation updated; F4 runner test pins the passthrough; F5 comment softened; tests/test_cli_agent_plugins.sh fixture fixed (12/15 -> 16/0); LA-T4 was a real containment defect (MCP/instructions/hooks axes wrote through an escaping .pi symlink) and is fixed in install_agent_extensions.sh (test_link_authority 8/0; extension tests install 18/0, integration 62/0, ownership_e01 150/0; test_attacks has 1 pre-existing 'bidi' failure identical on base).

Round 3: positive control (d) now runs `--platforms claude` alone and fails on any REFUSED row (the earlier version could pass with CLAUDE.md refused because the pi row wrote AGENTS.md first); mutant 'refuse every symlink leaf' = 21 pass / 1 fail, unmutated 22/0; 'out' dirs renamed out_t7_<n>.

Round 2 fixes: LA-T7 (leaf links live/dangling, sibling-prefix, escaping .claude dir, positive control; mutants H1/H2/H4/H5 each red, unmutated 22/0); B4 live alias for the second reap (mutant red); guide revision 35; leaf-file refusal documented.

Follow-up placeholders: (a) pre-existing, not from this PR: with `.claude` -> `cfg/c` inside the project, 12 skill links get a wrong relative target (reported failed); (b) R3-4 (CON-PENDING follow-up, pre-existing): `--only` documents a `skills` axis but `has_axis skills` is never consulted, so `--only mcp,instructions,hooks` still wires skill links; (b2) --dry-run skips the containment check (R2-5, writes nothing); (c) 767 per-unit timeout above 900s or sharding.

Open / operator questions:
1. 800 test_register B2 ("user symlink at our path: rc non-zero / untouched") stays red on purpose: since CON-655 the link authority relinks any symlink at our skill path (LA-T3 self-healing), the old test expects refusal. Which side is right is an operator decision.
2. 767 created_at runner is NOT green: a direct run ended rc=124 at 3000s; the `-timeout 25m` change has no green run behind it. Follow-up: needs a per-unit timeout above 900s or sharding of its mutants.
3. tests/test_run_full_suite.sh shows 5 SNAPSHOT failures identically on pristine main (not caused by this PR).
4. Follow-up: the delegated installer drops the authority's CONFLICT detail from its operator-facing message.

Note: the sweep launches units with SIGINT ignored when backgrounded; the ownership test F-SIG/python INT check only passes with SIGINT at default (artifact of the launch chain, not a defect).

🤖 Generated with [Claude Code](https://claude.com/claude-code)
