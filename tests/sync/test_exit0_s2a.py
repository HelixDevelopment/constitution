#!/usr/bin/env python3
"""tests/sync/test_exit0_s2a.py -- CON-537 exit-0 verification, slice S2a (the decision table, the class map applied, the checker).

Pure functions, nothing wired (S2b wires them): no git, no file system. The whole-space test compares the engine's
table against ORACLE below, a nested-if model written from the case list of the design note that does NOT import
or read the table (the Con537V2Verdict pattern). Out-of-model inputs (layer-2 outcome, R6 sub-reason, conversion flag) have named rule tests. Structural replacement (design rev 3.1): Q has the value missing, the dimensions G and K exist, and the oracle states EQ-1 (a missing chain reads as a real one except the closed list MD-*). The oracle is STRUCTURE ONLY: it restates the design, so it cannot falsify EQ-1; the real-git tests of s2b do. Usage: python3 -I tests/sync/test_exit0_s2a.py   Classification: universal (section 11.4.17).
"""
import importlib.util
import itertools
import os
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
ENGINE = os.environ.get("SYNC_ENGINE_PY") or os.path.join(HERE, "..", "..", "scripts", "sync", "sync_all_upstreams.py")
_spec = importlib.util.spec_from_file_location("sync_engine_s2a", ENGINE)
assert _spec is not None and _spec.loader is not None
E = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(E)

DOM = {"P": ("absent", "f", "x", "l", "g"), "T": ("absent", "f", "x", "l", "g"),
       "W": ("absent", "f", "x", "l", "d", "o", "u", "blocked"), "Q": ("real", "symlink", "nondir", "unreadable", "missing"),
       "I": ("same", "changed", "none", "unreliable"), "H": ("normal", "skip-worktree", "assume-unchanged", "unknown"),
       "X": ("none", " M", " T", " D", "??"), "C": ("yes", "no"), "G": ("pass", "fail"), "K": ("none", "hidden", "unknown")}
KEYS = tuple(DOM)
FXL = ("f", "x", "l")


def _real_oracle(P, T, W, Q, I, H, X, C, G, K, racy_noconv=False):  # noqa: E741 -- the design note's dimension names
    """Verdict required by the stated cases for a real (not missing) chain, nested by topic; reads nothing from the engine."""
    if Q == "unreadable":
        return "unsettled"
    if W == "blocked":
        return "done" if (Q == "real" and C == "yes") else "unsettled"
    if P == "g" and T == "g":
        return "done"
    if P == "g" and T == "absent":
        if W == "d":
            return "done"
        if W in FXL and I == "same":
            return "failed"
    if T == "g":
        if W == "d":
            return "done"
        if W == "absent" and H == "normal":
            return "failed"
        if W == "absent" and H == "skip-worktree":
            return "done"
        if W in FXL and I == "same":
            return "failed"
        if W in FXL and I == "changed":
            return "done"
    if P in FXL and W == P and I == "same":
        return "failed"
    if T == "absent":
        if P != "absent" and W == "absent":
            return "done"
        if W in FXL and I == "changed":
            return "compare-rm"  # R2p (R3-1, O-7 A): old bytes put back at a removed path read unsettled; any other leaf is done
        if W == "d" and I == "changed":
            return "done"
    if T in FXL and W == "absent":
        if H == "normal":
            return "failed"
        if H == "skip-worktree":
            return "done"
        if H == "unknown":
            return "unsettled"
    if T in FXL and W == T and I in ("changed", "none") and K in ("hidden", "unknown"):
        return "compare-strict"  # R5h: X is blind for a hidden path, so only the strict compare may say done
    if T in FXL and I == "changed" and W == T:
        return "compare" if X in (" M", " T") else "done"
    if I == "unreliable":
        # R6: racy age with no conversion configured -> layer 2 raw compare of a file; every other sub-reason or none: fail closed
        # S2b (design review D3): racy, no filter program, a target file and a work-tree file or executable -> the OWN resolver
        # compare-pre (never the R5/R7 one: S2a review F1); every other R6 case stays unsettled
        return "compare-pre" if racy_noconv and T in FXL and W in ("f", "x") else "unsettled"
    if T in FXL and I == "none" and W == T:
        return "compare" if X in (" M", " T") else "done"
    return "unsettled"


def oracle(P, T, W, Q, I, H, X, C, G, K, racy_noconv=False):  # noqa: E741
    """EQ-1 (design rev 3.1): for Q = missing the verdict is the verdict with Q = real, except the closed list MD-* (all unsettled)."""
    if Q == "missing":
        if (I == "unreliable"  # MD-I
                or (W == "absent" and T in FXL + ("g",) and H == "skip-worktree" and G == "fail")  # MD-H
                or (W == "absent" and T in FXL + ("g",) and H == "normal")  # MD-A
                or (T == "absent" and W in FXL)  # MD-RM
                or (T == "g" and W in FXL)):  # MD-GL
            return "unsettled"
        Q = "real"
    return _real_oracle(P, T, W, Q, I, H, X, C, G, K, racy_noconv)


def obs(**kw):
    base = {"P": "f", "T": "f", "W": "f", "Q": "real", "I": "same", "H": "normal", "X": "none", "C": "no", "G": "fail", "K": "none"}
    base.update(kw)
    return base


V = lambda **kw: E.exit0_path_verdict(obs(**kw))  # noqa: E731
R = lambda **kw: E.exit0_path_verdict_rule(obs(**kw))  # noqa: E731  (verdict, provenance rule)


class WholeSpace(unittest.TestCase):
    def test_count_is_960000(self):
        n = 1
        for d in DOM.values():
            n *= len(d)
        self.assertEqual(n, 960000)  # 128000 x 5/4 (Q missing) x 2 (G) x 3 (K)
        self.assertEqual(sum(1 for _ in itertools.product(*DOM.values())), 960000)
        for k, vals in DOM.items():
            self.assertEqual(tuple(E.EXIT0_DIMS[k]), vals)

    def test_every_state_matches_the_oracle(self):
        bad = []
        for st in itertools.product(*DOM.values()):
            o = dict(zip(KEYS, st))
            got = E.exit0_path_verdict(o)
            want = oracle(**o)
            if got != want:
                bad.append((o, got, want))
                if len(bad) > 5:
                    break
        self.assertEqual(bad, [])

    def test_every_state_matches_the_oracle_racy_no_conversion(self):
        bad = []
        for st in itertools.product(*DOM.values()):
            o = dict(zip(KEYS, st))
            got = E.exit0_path_verdict(dict(o, sub="racy", conv=False))
            want = oracle(**o, racy_noconv=True)
            if got != want:
                bad.append((o, got, want))
                if len(bad) > 5:
                    break
        self.assertEqual(bad, [])

    def test_total_and_every_row_live(self):
        used = [0] * len(E.EXIT0_TABLE)
        for st in itertools.product(*DOM.values()):
            idx = E.exit0_first_row(dict(zip(KEYS, st)))
            self.assertIsNotNone(idx)
            used[idx] += 1
        dead = [E.EXIT0_TABLE[i][0] for i, n in enumerate(used) if n == 0]
        self.assertEqual(dead, [], "a row that no state reaches is dead")
        self.assertEqual(E.EXIT0_TABLE[-1][0], "R8")
        self.assertEqual(E.EXIT0_TABLE[-1][1], {})

    def test_verdicts_are_in_the_closed_set(self):
        for name, cond, verdict in E.EXIT0_TABLE:
            self.assertIn(verdict, ("done", "failed", "unsettled", "compare", "compare-strict", "compare-rm", "r6"), name)
            for k, v in cond.items():
                self.assertIn(k, KEYS, name)
                if isinstance(v, str):
                    self.assertIn(v, ("=P", "=T"), name)
                else:
                    for x in v:
                        self.assertIn(x, DOM[k], name)

    def test_missing_key_never_permissive(self):  # S2a review F4 (RV01-RV03); G and K included: no engine default
        for k in KEYS:
            o = obs(P="absent", T="f", W="f", I="none")
            del o[k]
            self.assertEqual(E.exit0_path_verdict(o), "unsettled", k)

    def test_q_missing_follows_EQ1(self):  # replaces test_q_missing_is_unsettled (S2a review F2): the domain has five Q values now
        # MD-A (label only, O-1 A): a missing target leaf under a missing chain stays unsettled where a real chain says failed
        self.assertEqual(V(Q="missing", W="absent", T="f", P="absent", I="none"), "unsettled")
        self.assertEqual(V(Q="real", W="absent", T="f", P="absent", I="none"), "failed")
        self.assertEqual(R(Q="missing", W="absent", T="f", P="absent", I="none"), ("unsettled", "MD-A"))
        # EQ-1 itself: a correct write under a missing chain (R3-1: the false refusal this change removes)
        self.assertEqual(R(Q="missing", W="f", T="f", P="f", I="changed", X="none"), ("done", "EQ1:R5b"))
        self.assertEqual(R(Q="missing", W="f", T="f", P="f", I="changed", X=" M"), ("compare", "EQ1:R5a"))
        self.assertEqual(R(Q="missing", T="g", P="g", W="d", I="same"), ("done", "EQ1:R4a"))  # RM2: a gitlink replaced by a directory
        self.assertEqual(R(Q="missing", T="g", P="f", W="d", I="changed"), ("done", "EQ1:R4d"))
        self.assertEqual(R(Q="real", W="f", T="f", P="f", I="changed", X="none"), ("done", "R5b"))
        # D1 (G pass): a sparse path whose parent git never created, was not in the pre-write index or carried the tag S
        self.assertEqual(R(Q="missing", W="absent", T="f", P="absent", I="none", H="skip-worktree", G="pass"), ("done", "EQ1:R3b"))
        self.assertEqual(R(Q="missing", W="absent", T="f", P="absent", I="none", H="skip-worktree", G="fail"), ("unsettled", "MD-H"))
        self.assertEqual(R(Q="missing", W="absent", T="g", P="f", I="none", H="skip-worktree", G="fail"), ("unsettled", "MD-H"))
        # MD-RM / MD-GL (O-3 A): a file or link at a removed or gitlink path under a missing chain may be old content put back
        for w in FXL:
            self.assertEqual(R(Q="missing", T="absent", P="f", W=w, I="changed"), ("unsettled", "MD-RM"))
            self.assertEqual(R(Q="missing", T="g", P="f", W=w, I="changed"), ("unsettled", "MD-GL"))
            self.assertEqual(R(Q="missing", T="g", P="g", W=w, I="changed"), ("unsettled", "MD-GL"))  # P = g: R4a would say done (DR-7)
        self.assertEqual(R(Q="missing", T="absent", P="f", W="d", I="changed"), ("done", "EQ1:R2b"))  # WH-1R2
        self.assertEqual(R(Q="missing", T="absent", P="f", W="absent", I="none"), ("done", "EQ1:R2a"))  # RM2
        # MD-I: table level only (the builder never emits it)
        self.assertEqual(R(Q="missing", I="unreliable", W="f", sub="racy", conv=False), ("unsettled", "MD-I"))

    def test_MD_I_table_only(self):
        # the deviation is a fail-closed guard: with I = unreliable a missing chain never reaches compare-pre
        o = obs(Q="missing", I="unreliable", W="f", T="f", P="f", sub="racy", conv=False)
        self.assertEqual(E.exit0_path_verdict(o), "unsettled")
        self.assertEqual(E.exit0_path_verdict(dict(o, Q="real")), "compare-pre")

    def test_EQ1_is_a_property_of_the_table(self):
        # metamorphic over the whole space: every Q=missing state that matches no MD-* row has the verdict of its Q=real twin
        n = 0
        for st in itertools.product(*DOM.values()):
            o = dict(zip(KEYS, st))
            if o["Q"] != "missing":
                continue
            v, rule = E.exit0_path_verdict_rule(o)
            if rule.startswith("MD-"):
                self.assertEqual(v, "unsettled", rule)
                continue
            n += 1
            self.assertTrue(rule.startswith("EQ1:"), (o, rule))
            self.assertEqual(v, E.exit0_path_verdict(dict(o, Q="real")), o)
        self.assertGreater(n, 0)

    def test_every_deviation_is_live(self):
        seen = {}
        for st in itertools.product(*DOM.values()):
            o = dict(zip(KEYS, st))
            if o["Q"] == "missing":
                rule = E.exit0_path_verdict_rule(o)[1]
                seen[rule] = seen.get(rule, 0) + 1
        for md in ("MD-I", "MD-H", "MD-A", "MD-RM", "MD-GL"):
            self.assertGreater(seen.get(md, 0), 0, "a dead deviation: " + md)
        # legality: a deviation maps to unsettled and changes at least one state against EQ-1
        self.assertEqual([m[0] for m in E.MISSING_DEVIATIONS], ["MD-I", "MD-H", "MD-A", "MD-RM", "MD-GL"])
        for name, _cond, verdict in E.MISSING_DEVIATIONS:
            self.assertEqual(verdict, "unsettled", name)

    def test_unknown_or_missing_value_fails_closed(self):
        self.assertEqual(E.exit0_path_verdict(obs(W="weird")), "unsettled")
        o = obs()
        del o["H"]
        self.assertEqual(E.exit0_path_verdict(o), "unsettled")
        self.assertEqual(E.exit0_path_verdict(obs(X=None)), "unsettled")

    def test_table_is_immutable_data(self):
        self.assertIsInstance(E.EXIT0_TABLE, tuple)


class Rules(unittest.TestCase):
    def test_R0a_unreadable_parent(self):
        for w in ("absent", "f", "d"):
            self.assertEqual(V(Q="unreadable", W=w, I="changed", T="absent"), "unsettled")

    def test_R0_blocked(self):
        self.assertEqual(V(W="blocked", Q="real", C="yes"), "done")
        self.assertEqual(V(W="blocked", Q="real", C="no"), "unsettled")
        self.assertEqual(V(W="blocked", Q="symlink", C="yes"), "unsettled")
        self.assertEqual(V(W="blocked", Q="nondir", C="yes"), "unsettled")

    def test_R4_gitlink(self):
        self.assertEqual(V(P="g", T="g", W="d", I="same"), "done")  # C24b
        self.assertEqual(V(P="g", T="g", W="absent", I="none"), "done")
        self.assertEqual(V(P="f", T="g", W="d", I="changed"), "done")  # C24
        self.assertEqual(V(P="g", T="absent", W="d"), "done")  # C24c
        self.assertEqual(V(P="g", T="absent", W="f", I="same"), "failed")
        self.assertEqual(V(P="f", T="g", W="absent", H="normal"), "failed")  # C23b
        self.assertEqual(V(P="f", T="g", W="absent", H="skip-worktree"), "done")
        self.assertEqual(V(P="f", T="g", W="f", I="same"), "failed")  # C23
        self.assertEqual(V(P="f", T="g", W="f", I="changed"), "done")

    def test_R4_before_R1(self):
        # Equivalence by construction (S2a review F5, RM-DN1-02): moving R1 above R4a changes no verdict in the 128000
        # states, because a state matching R1 (P in f,x,l) never matches R4a (P=g,T=g); the mutation file proves it mechanically.
        # T=g, P=f, W=f, I=same is also an R1 shape (W is the pre class): both say failed, but P=g,T=g never reaches R1
        self.assertEqual(V(P="g", T="g", W="f", I="same"), "done")

    def test_R1_left_old_copy(self):
        for c in FXL:
            self.assertEqual(V(P=c, T="f" if c != "f" else "x", W=c, I="same"), "failed", c)
        self.assertEqual(V(P="f", T="f", W="f", I="same", H="assume-unchanged"), "failed")
        self.assertEqual(V(P="f", T="f", W="f", I="changed"), "done")  # a rewritten copy

    def test_R2_removal(self):
        self.assertEqual(V(P="f", T="absent", W="absent", I="none"), "done")
        self.assertEqual(V(P="f", T="absent", W="f", I="same"), "failed")  # C4
        self.assertEqual(V(P="f", T="absent", W="f", I="changed"), "compare-rm")  # R2p (R3-1): resolved by the pre compare, see test_removal_resolver
        self.assertEqual(V(P="f", T="absent", W="u", I="changed"), "unsettled")  # BA13
        self.assertEqual(V(P="f", T="absent", W="o", I="changed"), "unsettled")

    def test_R3_never_created(self):
        self.assertEqual(V(P="absent", T="f", W="absent", I="none", H="normal"), "failed")  # C11
        self.assertEqual(V(P="absent", T="f", W="absent", I="none", H="skip-worktree"), "done")  # C30
        self.assertEqual(V(P="absent", T="f", W="absent", I="none", H="unknown"), "unsettled")
        self.assertEqual(V(P="absent", T="f", W="absent", I="none", H="assume-unchanged"), "unsettled")

    def test_R5_changed_matches_target(self):
        self.assertEqual(V(P="f", T="f", W="f", I="changed", X="none"), "done")
        self.assertEqual(V(P="f", T="f", W="f", I="changed", X=" D"), "done")
        self.assertEqual(V(P="f", T="f", W="f", I="changed", X=" M"), "compare")  # C12
        self.assertEqual(V(P="f", T="l", W="l", I="changed", X=" T"), "compare")
        self.assertEqual(V(P="f", T="x", W="f", I="changed"), "unsettled")  # W is not the target class

    def test_R5h_hidden_path_needs_the_strict_compare(self):  # DR-1 / O-7 A: X is blind for a hidden path, for every Q
        for q in ("real", "missing"):
            for k in ("hidden", "unknown"):
                for i in ("changed", "none"):
                    for x in ("none", " M"):
                        self.assertEqual(V(P="f", T="f", W="f", I=i, X=x, K=k, Q=q), "compare-strict", (q, k, i, x))
                        self.assertEqual(R(P="f", T="f", W="f", I=i, X=x, K=k, Q=q)[1], "R5h" if q == "real" else "EQ1:R5h")
            self.assertEqual(V(P="f", T="f", W="f", I="changed", X="none", K="none", Q=q), "done" if q == "real" else "done")
        self.assertEqual(V(P="f", T="f", W="f", I="same", K="hidden"), "failed")  # R1 first: the old copy is failed whatever K says
        self.assertEqual(V(P="f", T="f", W="f", I="unreliable", K="hidden", sub="racy", conv=False), "compare-pre")  # R6 untouched
        self.assertEqual(V(P="f", T="g", W="f", I="changed", K="hidden"), "done")  # R4h before R5h

    def test_layer2_strict_mapping(self):  # only byte equality with the target blob may say done
        m = E.layer2_verdict_strict
        self.assertEqual((m("equal"), m("prefix"), m("other"), m("undecidable"), m("pre"), m("x"), m(None)),
                         ("done", "failed", "unsettled", "unsettled", "unsettled", "unsettled", "unsettled"))
        self.assertEqual(E.exit0_resolve("compare-strict", "other"), "unsettled")
        self.assertEqual(E.exit0_resolve("compare-strict", "equal"), "done")
        self.assertEqual(E.exit0_resolve("compare", "other"), "done")  # the ordinary resolver is unchanged
        self.assertEqual(E.layer2_verdict("pre"), "unsettled")  # O-7 A: pre is unsettled for every Q, ordinary resolver too

    def test_R2p_removal_with_a_leaf_needs_the_pre_compare(self):  # R3-1: a removal that left a regular file may have left the OLD bytes
        for p in ("f", "x", "l", "g", "absent"):
            for w in ("f", "x", "l"):
                self.assertEqual(V(P=p, T="absent", W=w, I="changed"), "compare-rm", (p, w))
                self.assertEqual(R(P=p, T="absent", W=w, I="changed")[1], "R2p")
            self.assertEqual(V(P=p, T="absent", W="d", I="changed"), "done")  # a directory stays R2b
            self.assertEqual(R(P=p, T="absent", W="d", I="changed")[1], "R4b" if p == "g" else "R2b")
        self.assertEqual(V(P="f", T="absent", W="f", I="same"), "failed")  # R1 first
        self.assertEqual(V(P="f", T="absent", W="absent"), "done")  # R2a
        self.assertEqual(V(P="f", T="absent", W="f", I="changed", Q="missing"), "unsettled")  # MD-RM before EQ-1

    def test_removal_resolver(self):
        m = E.exit0_resolve
        self.assertEqual((m("compare-rm", "pre"), m("compare-rm", "equal"), m("compare-rm", "other"), m("compare-rm", "prefix"),
                          m("compare-rm", "undecidable"), m("compare-rm", None)),
                         ("unsettled", "done", "done", "done", "unsettled", "unsettled"))
        self.assertEqual(E.layer2_verdict_rm("pre"), "unsettled")
        self.assertEqual(E.layer2_verdict("pre"), "unsettled")

    def test_R6_unreliable(self):
        self.assertEqual(V(I="unreliable", W="f"), "unsettled")  # no sub-reason given
        for sub, conv, want in (("over", False, "unsettled"), ("over", True, "unsettled"), ("nots", False, "unsettled"),
                                ("nots", True, "unsettled"), ("racy", True, "unsettled"), ("racy", False, "compare-pre"),
                                (None, False, "unsettled"), ("weird", False, "unsettled")):
            o = obs(I="unreliable", W="f", sub=sub, conv=conv)
            self.assertEqual(E.exit0_path_verdict(o), want, (sub, conv))

    def test_R6_racy_with_unknown_conversion_flag_fails_closed(self):
        self.assertEqual(E.exit0_path_verdict(obs(I="unreliable", W="f", sub="racy")), "unsettled")
        self.assertEqual(E.exit0_path_verdict(obs(I="unreliable", W="f", sub="racy", conv=None)), "unsettled")

    def test_R6_racy_no_conversion_never_compares_and_never_reads_done(self):
        # S2a review F1: a racy file the write left OLD (read-only sub/ case) must not come out done through the R5/R7
        # target-blob resolution (compare `other` -> done). For every target (file, absent, gitlink) and every W:
        for t in ("absent", "f", "x", "l", "g"):
            for w in DOM["W"]:
                o = obs(P="f", T=t, W=w, I="unreliable", sub="racy", conv=False, H="unknown")
                v = E.exit0_path_verdict(o)
                if t == "g" and w == "d":
                    continue  # R4d: a directory in place of the gitlink is done
                if t == "absent" and w == "absent":
                    continue  # R2a: the removal is complete
                self.assertEqual(v, "compare-pre" if t in ("f", "x", "l") and w in ("f", "x") else "unsettled", (t, w))
                for outcome in ("equal", "prefix", "other", "undecidable", None):
                    self.assertNotEqual(E.exit0_resolve(v, outcome), "done", (t, w, outcome))
        left_old = obs(P="f", T="f", W="f", I="unreliable", sub="racy", conv=False, X=" M")  # the measured F1 shape
        self.assertEqual(E.exit0_path_verdict(left_old), "compare-pre")  # its own verdict: the R5/R7 resolver never sees it
        self.assertNotEqual(E.exit0_resolve(E.exit0_path_verdict(left_old), "other"), "done")

    def test_R6_unusable_timestamps_beat_racy(self):  # F-B2: the sub-reason is chosen by the caller; both flags -> nots wins
        self.assertEqual(E.r6_sub_reason(over=False, racy=True, usable=False), "nots")
        self.assertEqual(E.r6_sub_reason(over=True, racy=True, usable=False), "over")
        self.assertEqual(E.r6_sub_reason(over=False, racy=True, usable=True), "racy")
        self.assertIsNone(E.r6_sub_reason(over=False, racy=False, usable=True))
        o = obs(I="unreliable", W="f", sub=E.r6_sub_reason(over=False, racy=True, usable=False), conv=False)
        self.assertEqual(E.exit0_path_verdict(o), "unsettled")

    def test_R7_target_adds_path(self):
        self.assertEqual(V(P="absent", T="f", W="f", I="none", X="none"), "done")
        self.assertEqual(V(P="absent", T="f", W="f", I="none", X=" M"), "compare")  # DN2-01
        self.assertEqual(V(P="absent", T="x", W="x", I="none", X=" T"), "compare")
        self.assertEqual(V(P="absent", T="f", W="l", I="none"), "unsettled")  # B1: not the target class
        self.assertEqual(V(P="absent", T="g", W="absent", I="none", H="normal"), "failed")  # R4 before R7

    def test_R8_everything_else(self):
        self.assertEqual(V(P="f", T="f", W="o", I="same"), "unsettled")  # C39 special file
        self.assertEqual(V(P="f", T="f", W="u", I="same"), "unsettled")
        self.assertEqual(V(P="g", T="f", W="d", I="same"), "unsettled")  # the pre class of a gitlink is not guessed


class OutsideModel(unittest.TestCase):
    def test_not_in_A_is_done_golden_false(self):  # C9a: git does not track the mode
        self.assertEqual(E.exit0_path_verdict(obs(in_a=False, W="f", I="same")), "done")
        for bad in (None, 0, "", "no", 1):  # S2a review F3: only a real False means "not affected"
            self.assertEqual(E.exit0_path_verdict(obs(in_a=bad, W="f", I="same")), "unsettled", repr(bad))
        self.assertEqual(E.exit0_path_verdict(obs(in_a=True, W="f", I="same")), "failed")

    def test_layer2_mapping(self):  # C12 / C12b / C13b
        m = E.layer2_verdict
        self.assertEqual((m("equal"), m("prefix"), m("undecidable"), m("other")), ("done", "failed", "unsettled", "done"))
        self.assertEqual(m("anything-else"), "unsettled")
        self.assertEqual(m("absent"), "unsettled")  # F4 / RV05: an absent outcome is never done
        self.assertEqual(m(None), "unsettled")

    def test_resolve_compare(self):
        self.assertEqual(E.exit0_resolve("compare", "prefix"), "failed")
        self.assertEqual(E.exit0_resolve("compare", "equal"), "done")
        self.assertEqual(E.exit0_resolve("compare", None), "unsettled")
        self.assertEqual(E.exit0_resolve("failed", "equal"), "failed")  # the outcome is read only for compare
        self.assertEqual(E.exit0_resolve("done", "prefix"), "done")
        for outcome in ("equal", "prefix", "other", None):  # F4 / RV04: unsettled passes through unchanged
            self.assertEqual(E.exit0_resolve("unsettled", outcome), "unsettled")

    def test_aggregate(self):
        A = E.exit0_aggregate
        self.assertEqual(A([]), {"verdict": "done", "path": None})
        self.assertEqual(A([("a", "done"), ("b", "done")]), {"verdict": "done", "path": None})
        self.assertEqual(A([("a", "done"), ("b", "failed"), ("c", "failed")]), {"verdict": "failed", "path": "b"})
        self.assertEqual(A([("a", "unsettled"), ("b", "done")]), {"verdict": "unsettled", "path": "a"})
        self.assertEqual(A([("a", "unsettled"), ("b", "failed")]), {"verdict": "failed", "path": "b"})  # a named failure wins
        self.assertEqual(A([("a", "compare")]), {"verdict": "unsettled", "path": "a"})  # unresolved compare fails closed
        self.assertEqual(A([("a", "bogus")]), {"verdict": "unsettled", "path": "a"})


class ClassMap(unittest.TestCase):
    def test_every_pair_and_class(self):
        for fm, sl in itertools.product((True, False), repeat=2):
            for c, want_fm, want_sl in (("absent", "absent", "absent"), ("f", "f", "f"), ("g", "g", "g"), ("d", "d", "d"),
                                        ("x", "x" if fm else "f", None), ("l", None, "l" if sl else "f")):
                got = E.apply_class_map(c, (fm, sl))
                if c == "x":
                    self.assertEqual(got, "x" if fm else "f", (fm, sl))
                elif c == "l":
                    self.assertEqual(got, "l" if sl else "f", (fm, sl))
                else:
                    self.assertEqual(got, c)

    def test_unknown_map_marks_dependent_classes(self):
        self.assertIsNone(E.apply_class_map("x", None))
        self.assertIsNone(E.apply_class_map("l", None))
        self.assertEqual(E.apply_class_map("f", None), "f")
        self.assertEqual(E.apply_class_map("g", None), "g")
        self.assertEqual(E.apply_class_map("absent", None), "absent")

    def test_checker_applies_the_map_and_unknown_is_unsettled(self):
        o = obs(P="x", T="x", W="x", I="same", cmap=(False, True))  # fileMode off: x -> f, the left copy is still the pre class
        self.assertEqual(E.exit0_path_verdict(o), "failed")
        o = obs(P="x", T="f", W="f", I="same", cmap=(False, True))  # mapped P=f, T=f: left old copy
        self.assertEqual(E.exit0_path_verdict(o), "failed")
        self.assertEqual(E.exit0_path_verdict(obs(P="x", T="x", W="x", I="same", cmap=None)), "unsettled")
        self.assertEqual(E.exit0_path_verdict(obs(P="l", W="absent", T="absent", I="none", cmap=None)), "unsettled")
        self.assertEqual(E.exit0_path_verdict(obs(P="f", T="f", W="f", I="same", cmap=None)), "failed")  # nothing depends on M


if __name__ == "__main__":
    unittest.main(verbosity=1)
