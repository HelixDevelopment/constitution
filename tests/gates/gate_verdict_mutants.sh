#!/usr/bin/env bash
# gate_verdict_mutants.sh — MECHANICAL mutant derivation over the verdict-bearing parts of a shell gate/engine
# (review gm_s5 class: mutants were hand-picked per round, so each round's reviewer found a branch no fixture pinned).
#
# EXIT/RETURN mode (default): a verdict-bearing branch is a line (inside --first/--last) holding `exit N` or `return N` in code, not in a
#   comment. One mutant per such line flips every status on it: 0 -> 1, any other -> 0.
# SUBSTITUTION mode (--sub FROM TO, repeatable): every OCCURRENCE of the fixed string FROM inside --first/--last is replaced by TO, one
#   occurrence per mutant (a regex quantifier, a boundary class, a literal). The census IS the occurrence list.
# A mutant is KILLED when a test command exits non-zero, SURVIVED otherwise. A survivor fails this tool (exit 1) unless it is listed with
# --equiv 'LINE[#K]|substring-of-that-line|reason' (the substring must match, so a shifted line is a SETUP error, never a silent pass).
#
# Usage: gate_verdict_mutants.sh --file F --env VAR [--first N] [--last N] [--sub FROM TO]... [--equiv 'L|text|reason']... [--list]
#                                -- <test-cmd> [<test-cmd>...]
#   Each test command is a quoted shell string run with `VAR=<mutated gate path>`. The UNMUTATED file must pass every test first
#   (else BLIND, exit 2). Mutants run strictly one at a time (--jobs 1; nothing in parallel). Output: one `KILLED|SURVIVED|EQUIVALENT Lnn
#   <line>` per mutant, then `SUMMARY derived=N killed=N equivalent=N survived=N`; exit 0 only when survived=0. `--list` prints the census.
set -u
# BARE MODE (no arguments): print usage on stdout and exit 64 (EX_USAGE) without reading, creating or running anything. 64 is distinct
# from the verdict statuses (0 all killed, 1 survivor, 2 setup/blind), so a runner or a person cannot take a bare run for a verdict.
[ $# -eq 0 ] && { printf '%s\n' 'usage: gate_verdict_mutants.sh --file F --env VAR [--first N] [--last N] [--sub FROM TO]... [--equiv L|text|reason]... [--list] -- <test-cmd>...' 'bare run: nothing was read or run (see the header of this file for the modes)'; exit 64; }
file="" ; envvar="" ; first=1 ; last=999999 ; list=0 ; equivs=() ; subs=()
while [ $# -gt 0 ]; do
    case "$1" in
        --file) file="$2"; shift 2 ;; --env) envvar="$2"; shift 2 ;;
        --first) first="$2"; shift 2 ;; --last) last="$2"; shift 2 ;;
        --equiv) equivs+=("$2"); shift 2 ;; --sub) subs+=("$2" "$3"); shift 3 ;; --list) list=1; shift ;;
        --) shift; break ;; *) echo "usage: see header" >&2; exit 2 ;;
    esac
done
[ -r "$file" ] && file="$(realpath -- "$file")"
[ -r "$file" ] && [ -n "$envvar" ] || { echo "SETUP: --file and --env required" >&2; exit 2; }
[ "$list" = 1 ] || [ $# -ge 1 ] || { echo "SETUP: a test command is required after --" >&2; exit 2; }
work="$(mktemp -d)" || exit 2
trap 'rm -rf -- "${work:?}"' EXIT
# the generator: writes $work/mut/<n>.sh and $work/manifest.tsv (n, line, k, line text); never touches the original
python3 -I - "$file" "$first" "$last" "$work" "${subs[@]:-}" <<'PY' || exit 2
import os, re, sys
f, a, b, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
subs = [x for x in sys.argv[5:] if x != ""]
pairs = list(zip(subs[0::2], subs[1::2]))
src = open(f, encoding="utf-8", newline="").read().split("\n")
os.makedirs(os.path.join(w, "mut"), exist_ok=True)
out, n = [], 0
def emit(lineno, k, newline_text):
    global n
    n += 1
    lines = list(src); lines[lineno - 1] = newline_text
    open(os.path.join(w, "mut", "%d.sh" % n), "w", encoding="utf-8", newline="").write("\n".join(lines))
    out.append("%d\t%d\t%d\t%s" % (n, lineno, k, src[lineno - 1].strip()[:100].replace("\t", " ")))
st = re.compile(r'((?:^|[^A-Za-z0-9_$-])(?:exit|return) )(\d+)(?!\d)')
for i, line in enumerate(src, 1):
    if i < a or i > b:
        continue
    if pairs:
        for frm, to in pairs:
            pos, k = 0, 0
            while True:
                j = line.find(frm, pos)
                if j < 0: break
                k += 1
                emit(i, k, line[:j] + to + line[j + len(frm):])
                pos = j + 1
    else:
        if line.lstrip().startswith("#"):
            continue
        if st.search(line):
            emit(i, 1, st.sub(lambda m: m.group(1) + ("1" if m.group(2) == "0" else "0"), line))
open(os.path.join(w, "manifest.tsv"), "w", encoding="utf-8").write("\n".join(out) + ("\n" if out else ""))
PY
[ -s "$work/manifest.tsv" ] || { echo "BLIND: zero mutation sites in $file lines $first-$last — the census instrument saw nothing"; exit 2; }
if [ "$list" = 1 ]; then cat "$work/manifest.tsv"; exit 0; fi
for t in "$@"; do
    if ! env "$envvar=$file" bash -c "$t" >"$work/ctl.out" 2>&1; then echo "BLIND: the UNMUTATED file fails test [$t] — mutants cannot be told from the baseline"; tail -5 "$work/ctl.out"; exit 2; fi
done
n=0; killed=0; equiv=0; surv=0
while IFS=$'\t' read -r idx L K text; do
    n=$((n+1))
    mdir="$work/mdir"; rm -rf "$mdir"; mkdir -p "$mdir/scripts/gates" "$mdir/scripts/lib"
    cp "$work/mut/$idx.sh" "$mdir/scripts/gates/$(basename "$file")"
    [ -d "$(dirname "$file")/../lib" ] && cp -r "$(dirname "$file")/../lib/." "$mdir/scripts/lib/" 2>/dev/null
    chmod +x "$mdir/scripts/gates/$(basename "$file")"
    if cmp -s "$work/mut/$idx.sh" "$file"; then echo "SETUP: mutant $idx is identical to the original"; exit 2; fi
    verdict=SURVIVED
    for t in "$@"; do
        if ! env "$envvar=$mdir/scripts/gates/$(basename "$file")" bash -c "$t" >"$work/mut.out" 2>&1; then verdict=KILLED; break; fi
    done
    if [ "$verdict" = SURVIVED ]; then
        for e in "${equivs[@]:-}"; do
            [ -n "$e" ] || continue
            ekey="${e%%|*}"; rest="${e#*|}"; etext="${rest%%|*}"
            el="${ekey%%#*}"; ek=""; case "$ekey" in *'#'*) ek="${ekey#*#}" ;; esac
            if [ "$el" = "$L" ] && { [ -z "$ek" ] || [ "$ek" = "$K" ]; }; then
                case "$text" in *"$etext"*) verdict=EQUIVALENT ;; *) echo "SETUP: --equiv for L$L no longer matches its line text"; exit 2 ;; esac
            fi
        done
    fi
    case "$verdict" in KILLED) killed=$((killed+1)) ;; EQUIVALENT) equiv=$((equiv+1)) ;; SURVIVED) surv=$((surv+1)) ;; esac
    printf '%s L%s#%s %s\n' "$verdict" "$L" "$K" "$text"
done < "$work/manifest.tsv"
echo "SUMMARY derived=$n killed=$killed equivalent=$equiv survived=$surv"
[ "$surv" -eq 0 ]
