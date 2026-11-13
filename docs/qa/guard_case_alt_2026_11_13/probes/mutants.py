"""Own mutants of the case-alternation fix. Each must make test_guard_case_alternation.py FAIL."""
import os, subprocess, sys
W = sys.argv[1]
src = open(os.path.join(W, "repo/scripts/hooks/guard-destructive-paths.py")).read()
test = os.path.join(W, "repo/scripts/hooks/test_guard_case_alternation.py")
M = {
 "M1 widen to every single |": ("    if not _CASE_NEXT_RE.match(text, j):\n        return False\n", "    return True\n"),
 "M2 drop the single-word condition": ('    if not _CASE_WORD_RE.fullmatch(word) or word == "esac":', '    if word == "esac":'),
 "M3 drop the case-context condition": ("    seps, k = [prev_sep], len(segs) - 1\n", "    return True\n    seps, k = [prev_sep], len(segs) - 1\n"),
 "M4 allow esac as a pattern word": ('    if not _CASE_WORD_RE.fullmatch(word) or word == "esac":', '    if not _CASE_WORD_RE.fullmatch(word):'),
 "M5 quotes and $ as pattern chars": ('_CASE_PAT_CHARS = r"A-Za-z0-9_.*?\\[\\]+\\-/:=@%,^~!"', '_CASE_PAT_CHARS = r"A-Za-z0-9_.*?\\[\\]+\\-/:=@%,^~!\'\\"$"'),
 "M6 drop the newline lookahead": ("    if not _CASE_NEXT_RE.match(text, j):\n        return False\n", ""),
 "M7 drop the ;; terminator context": ("        return True  # first pattern of the next clause", "        return False"),
 "M8 drop the case-header context": ("    return k >= 0 and bool(_CASE_HDR_RE.fullmatch(segs[k][0]))", "    return False"),
 "M9 drop the alternation-chain context": ("        return True  # `...|word|`: an earlier bar of the same pattern list", "        pass"),
 "M10 plain ; accepted as a terminator": ('_CASE_TERMINATORS = (";;", ";&", ";;&")', '_CASE_TERMINATORS = (";;", ";&", ";;&", ";")'),
 "M11 header found anywhere (unanchored)": ("    if _CASE_HDR_FIRST_RE.fullmatch(cur_text):", "    if _CASE_HDR_FIRST_RE.search(cur_text):"),
 "M12 || treated like |": ('            if run_sep == "|" and _case_alternation(', '            if run_sep in ("|", "||") and _case_alternation('),
 "M13 alternation separator is a pipe": ('CASE_ALT_SEP = "case-alt"', 'CASE_ALT_SEP = "|"'),
 "M14 one-line header takes any text": ('_CASE_HDR_FIRST_RE = re.compile(_CASE_HDR + r"[ \\t]+" + _CASE_PAT_WORD + r"[ \\t]*")', '_CASE_HDR_FIRST_RE = re.compile(_CASE_HDR + r"[ \\t]+.*")'),
 "M15 any separator may sit between clauses": ('    if any(s != "\\n" and s not in _CASE_TERMINATORS for s in seps):\n        return False\n', ""),
 "M17 esac allowed as the first pattern word": ('        return cur_text.split()[-1] != "esac"', '        return True'),
 "M16 header with any text after in": ('_CASE_HDR_RE = re.compile(_CASE_HDR + r"[ \\t]*")', '_CASE_HDR_RE = re.compile(_CASE_HDR + r".*")'),
}
rows = []
for name, (a, b) in M.items():
    n = src.count(a)
    if n != 1:
        rows.append((name, "SED-MISS(%d)" % n, "")); continue
    path = os.path.join(W, "probe/mut", name.split()[0] + ".py")
    open(path, "w").write(src.replace(a, b))
    p = subprocess.run([sys.executable, "-I", test], capture_output=True, text=True,
                       env={"PATH": "/usr/bin:/bin", "HOME": "/home/milosvasic", "GUARD": path}, timeout=1800)
    last = p.stdout.strip().splitlines()[-1] if p.stdout.strip() else p.stderr[-200:]
    first = next((l for l in p.stdout.splitlines() if l.startswith("FAIL")), "")
    rows.append((name, "KILLED" if p.returncode != 0 else "SURVIVED", last + " :: " + first[:150]))
for r in rows:
    print("%-45s %-10s %s" % r)
