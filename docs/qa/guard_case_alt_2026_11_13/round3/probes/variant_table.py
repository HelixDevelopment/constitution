"""variant_table.py - round-3 fixer: the mutant table of the round-3 README from the generator's list and the run summary.

Usage: python3 -I variant_table.py MUTANTS_LIST SUMMARY_TSV VARIANT_OUT_DIR [SUMMARY_TSV VARIANT_OUT_DIR ...]
  MUTANTS_LIST     the generator's stdout (id <TAB> description), one line per mutant
  SUMMARY_TSV      run summary (id, killed|SURVIVED, final summary line, first FAIL line)
  VARIANT_OUT_DIR  the per-mutant outputs (<id>.txt) the summary was made from
  A later (SUMMARY_TSV, VARIANT_OUT_DIR) pair replaces an earlier one's row for the same mutant (a re-run of
  the survivors on a later test file); the Evidence column names the directory the row was read from.
Prints a Markdown table. A mutant counts as killed only when its output holds at least one FAIL line and the
test's final summary line (a crash or a BLIND run is not a kill); a survivor must have an equivalence argument
below, else the row says NOT JUSTIFIED and the exit status is 1. Also exits 1 when a listed mutant has no
summary row, or the summary has a row the list does not name.
"""
import os
import sys

EQUIV = {
    "RV01": "equivalent: every caller records the `|` separator event with `alt.note` before it calls `ok`, so the "
            "last-event check never decides; kept as a defensive check (N1, comment in `_AltTrack.ok`)",
    "RV06": "equivalent on every input measured: `h_pipe` is set only on a fallback path that no probe, test or survey "
            "file reaches (UNCONFIRMED for every input); kept as a defensive check (N1, comment at the `h_pipe` line)",
    "RV11": "equivalent: the head before the first pattern is already required to end in `in` by "
            "`_CASE_HDR_FIRST_RE` before `_alt_statement` runs; kept as a defensive check (N1)",
}


def main():
    lst, pairs = sys.argv[1], sys.argv[2:]
    if not pairs or len(pairs) % 2:
        print(__doc__)
        return 2
    names = []
    desc = {}
    for ln in open(lst, encoding="utf-8").read().splitlines():
        f = ln.split("\t", 1)
        if len(f) == 2 and f[0][:2] in ("RV", "R3"):
            names.append(f[0])
            desc[f[0]] = f[1]
    rows, src = {}, {}
    for summ, vdir in zip(pairs[0::2], pairs[1::2]):
        for ln in open(summ, encoding="utf-8").read().splitlines():
            f = ln.split("\t")
            if len(f) >= 2:
                rows[f[0]] = f
                src[f[0]] = vdir
    rc = 0
    extra = sorted(set(rows) - set(names))
    if extra:
        print("summary rows not in the list: %s" % ", ".join(extra), file=sys.stderr)
        rc = 1
    print("| Mutant | What it changes | Result | Evidence |")
    print("|---|---|---|---|")
    counts = {"killed": 0, "equivalent": 0, "bad": 0}
    for mid in names:
        f = rows.get(mid)
        if f is None:
            print("| %s | %s | NO RUN | - |" % (mid, desc[mid]))
            counts["bad"] += 1
            rc = 1
            continue
        text = ""
        try:
            text = open(os.path.join(src[mid], mid + ".txt"), encoding="utf-8").read()
        except OSError:
            pass
        fails = [ln for ln in text.splitlines() if ln.startswith("FAIL")]
        has_summary = any(ln.startswith("case-alternation tests") for ln in text.splitlines())
        d = desc[mid].replace("|", "\\|")
        if f[1] == "killed" and fails and has_summary:
            first = fails[0].split(":", 1)[0].replace("|", "\\|")
            print("| %s | %s | killed | %d FAIL lines, first `%s` (%s) |"
                  % (mid, d, len(fails), first[:60], os.path.basename(src[mid].rstrip("/"))))
            counts["killed"] += 1
        elif f[1] == "killed":
            print("| %s | %s | NOT A KILL (exit != 0 without a FAIL line and summary) | see %s/%s.txt |"
                  % (mid, d, os.path.basename(src[mid].rstrip("/")), mid))
            counts["bad"] += 1
            rc = 1
        elif mid in EQUIV:
            print("| %s | %s | survives, %s | %s |" % (mid, d, "justified", EQUIV[mid].replace("|", "\\|")))
            counts["equivalent"] += 1
        else:
            print("| %s | %s | SURVIVES, NOT JUSTIFIED | - |" % (mid, d))
            counts["bad"] += 1
            rc = 1
    print()
    print("Totals: %d mutants, %d killed, %d survive with an equivalence argument, %d not accounted for."
          % (len(names), counts["killed"], counts["equivalent"], counts["bad"]))
    return rc


if __name__ == "__main__":
    sys.exit(main())
