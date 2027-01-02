#!/usr/bin/env python3
"""secret_canon_cases.py - shared live observation for the custody guards of the
shared credential primitive items (CON-590, CON-591).

Purpose : load the DEPLOYED `scripts/workable-items/secret_canon.py` as a real python3
          module and ask its own `hits()` decision about real credential-shaped text.
          The defects are false NEGATIVES of that decision, so the observation is the
          decision itself, never a grep of the source.
Inputs  : the artifact path; the item (590 or 591).
Payloads: the values are obviously fake (the value the primitive's own test uses) and
          are assembled from fragments, so this file holds no contiguous credential.
Usage   : python3 -I secret_canon_cases.py --artifact <secret_canon.py> --item <590|591>
Output  : `PASS <case> ...` / `FAIL <case> | <reason>` lines and `SUMMARY pass= fail=`;
          lines carry case ids only, so repeated runs are byte-identical.
Exit    : 0 every case passed | 1 a case failed | 2 the artifact cannot be loaded.
Cross   : scripts/workable-items/secret_canon.py (the artifact),
          tests/workable_items/test_secret_canon.py (the primitive's own suite),
          scripts/custody/guards/con590_*, con591_* (the wrappers).
"""
import argparse
import importlib.util
import sys

V = "FA" + "KE" + "c11" + "Qz7wX"  # 12 characters, fake
PW = "pass" + "word"


def load(path):
    spec = importlib.util.spec_from_file_location("secret_canon_under_test", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def cases(item):
    """(case_id, description, text, expect_hit)."""
    common = [
        ("N0", "positive needle: a plain credential assignment is read", PW + "=" + V, True),
        ("N1", "golden-FALSE: prose that only names the word is not read",
         "the " + PW + " field is documented in the guide", False),
    ]
    if item == "590":
        own = [
            ("A0", "an unlisted tail qualifier still carries a credential (password_test)",
             PW + "_test=" + V, True),
            ("A1", "db_password_cluster still carries a credential", "db_" + PW + "_cluster=" + V, True),
            ("A2", "api_token_beta still carries a credential", "api_token_beta=" + V, True),
            ("A3", "class control: a listed tail (password_value) is read",
             PW + "_value=" + V, True),
            ("A4", "golden-FALSE: a property tail still cancels (password_name, password_expires)",
             PW + "_name=" + V + "\n" + PW + "_expires=" + V, False),
        ]
    elif item == "591":
        own = [
            ("A0", "an unquoted IDENTIFIED BY value is read", "CREATE USER b IDENTIFIED" + " BY " + V, True),
            ("A1", "a leet-spelled key is read (p4ssw0rd)", "p4ssw0rd=" + V, True),
            ("A2", "a leet-spelled key is read (pa55word)", "pa55word=" + V, True),
            ("A3", "a rot13-spelled key is read (cnffjbeq)", "cnffjbeq=" + V, True),
            ("A4", "a command-substitution heredoc body is read as the value",
             PW + "=$(cat <<'EOF'\n" + V + "\nEOF\n)", True),
            ("A5", "a single-line heredoc body is read as the value",
             PW + " <<EOF\n" + V + "\nEOF", True),
            ("A6", "golden-FALSE: a multi-line heredoc body is not a value",
             PW + " <<EOF\nthe first line is long\nthe second line too\nEOF", False),
        ]
    else:
        raise SystemExit(2)
    return common + own


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--artifact", required=True)
    ap.add_argument("--item", required=True)
    a = ap.parse_args()
    if a.item not in ("590", "591"):
        print("FAIL usage | unknown item")
        return 2
    try:
        mod = load(a.artifact)
        hits = mod.hits
    except Exception as exc:  # noqa: BLE001 - any load failure means the instrument is unusable
        print(f"FAIL instrument | the artifact could not be loaded: {type(exc).__name__}")
        return 2
    npass = nfail = 0
    for cid, desc, text, want in cases(a.item):
        got = bool(hits(text))
        if got == want:
            npass += 1
            print(f"PASS {cid}: {desc} (hit={'yes' if got else 'no'})")
        else:
            nfail += 1
            print(f"FAIL {cid}: {desc} | expected hit={'yes' if want else 'no'}, got hit={'yes' if got else 'no'}")
    print(f"SUMMARY pass={npass} fail={nfail}")
    return 0 if nfail == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
