"""Classify the outcome of one mutant run of test_fastcycle_r6_mutations.sh (§11.4.3 / §11.4.69).

A mutant is CAUGHT when its oracle test failed AND printed the wanted `NOT ok ...` line.  Otherwise it is a SURVIVOR,
unless the oracle cell itself printed an honest `SKIP <tag> ... [reason=<code>]` line with a closed topology reason:
then the mutant was never given a chance to be observed on this host and is reported SKIPPED(host-topology), never
counted as a survivor and never as a kill.  The skip is derived from the oracle's OWN recorded marker -- the tag of the
wanted line -- not from an id list.  A SKIP line without a closed topology code, or for another cell, does not excuse.
"""
import re

HOST_REASONS = ("topology_unsupported", "hardware_not_present")
_REASON = re.compile(r"\[reason=([a-z_]+)\]\s*$")


def oracle_tag(want):
    """The cell tag of a wanted failure line: `NOT ok <tag>` -> `<tag>` (None when it has no such form)."""
    return want[len("NOT ok "):] if want.startswith("NOT ok ") and len(want) > 7 else None


def classify(rc, out, want):
    """-> ("CAUGHT", line) | ("SKIPPED", reason_code) | ("SURVIVED", None)."""
    lines = out.splitlines()
    hit = [l for l in lines if l.startswith(want)]
    if rc != 0 and hit:
        return "CAUGHT", hit[0]
    tag = oracle_tag(want)
    if tag and not hit:
        for l in lines:
            if l.startswith("SKIP ") and tag in l:
                m = _REASON.search(l)
                if m and m.group(1) in HOST_REASONS:
                    return "SKIPPED", m.group(1)
    return "SURVIVED", None
