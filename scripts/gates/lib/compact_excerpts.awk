# compact_excerpts.awk — sentence segmentation and compact-line reconstruction for the compact-excerpt step of the
# covenant propagation engine (covenant_propagation_engine.sh, _cpe_compact_excerpts). Added 2026-12-08 (second
# structural round of §11.4.305, review findings F6 and F7).
#
# Purpose: the compact carrier block of an anchor in excerpt mode is a FUNCTION of the canonical block and of the
# selection rows in covenant_compact_excerpt_anchors.tsv. This program computes that function and, in check mode,
# compares a carrier line with it byte for byte.
#
# Run with LC_ALL=C (every length and position is in bytes) under any POSIX awk (tested with gawk and mawk):
#   awk -v mode=print -v anchor=11.4.305 -f compact_excerpts.awk CANON_BLOCK SELECTION
#   awk -v mode=check -v anchor=11.4.305 -f compact_excerpts.awk CANON_BLOCK SELECTION CARRIER_LINE
#   awk -v mode=segments -f compact_excerpts.awk CANON_BLOCK          (one segment per output line, for review)
# CANON_BLOCK: the canonical block, first line "### §<anchor> — <title>". SELECTION: rows "<n> TAB <count> TAB <lead>"
# for this anchor only, n = 1, 2, … in order. CARRIER_LINE: one line, the carrier's compact block.
#
# Sentence rule (the canonical text states it in the §11.4.305 gate paragraph): in every non-blank line after the
# heading, a sentence ends at ".", "?" or "!", optionally followed by "**", a double quote or ")", where one space and
# then an upper-case letter, a digit, "(", "*", a backtick, a double quote or the first byte of "§" (0xC2) follow; the
# end of a line also ends a sentence. A selected run is `count` consecutive sentences of one line, starting at the
# first sentence after the previous run whose text starts with `lead`. Runs are joined by one space when they are
# adjacent in one line (the selection must merge such runs instead) and by " […] " otherwise.
#
# Output: print mode prints the expected compact line. check mode prints "VIOL <message>" lines and then
# "RESULT OK <runs>" or "RESULT FAIL <violations>". A malformed selection prints "VIOL" lines too. Exit status 0 in
# every case the input could be read; the caller reads the RESULT line (a missing RESULT line is BLIND).
function startok(ch) { return (ch ~ /^[A-Z0-9(*`"]$/) || ch == "\302" }
function viol(m) { nviol++; print "VIOL " m }
function count(s, t,   n, p) { n = 0; while ((p = index(s, t)) > 0) { n++; s = substr(s, p + length(t)) } return n }
FNR == 1 { fileno++ }
fileno == 1 {
    if (FNR == 1) {
        pre = "### §" anchor " — "
        if (mode != "segments" && index($0, pre) != 1) { bad_head = 1 }
        title = substr($0, length(pre) + 1); next
    }
    if ($0 ~ /^[ \t]*$/) next
    np++; para[np] = $0; L = length($0); s = 1; i = 1
    while (i <= L) {
        c = substr($0, i, 1)
        if (c == "." || c == "?" || c == "!") {
            k = i + 1
            if (substr($0, k, 2) == "**") k += 2
            else if (substr($0, k, 1) == "\"" || substr($0, k, 1) == ")") k += 1
            if (substr($0, k, 1) == " " && k < L && startok(substr($0, k + 1, 1))) {
                ns++; spara[ns] = np; sbeg[ns] = s; send[ns] = k - 1; s = k + 1; i = k + 1; continue
            }
        }
        i++
    }
    if (s <= L) { ns++; spara[ns] = np; sbeg[ns] = s; send[ns] = L }
    next
}
fileno == 2 { nsel++; split($0, f, "\t"); selno[nsel] = f[1]; selcnt[nsel] = f[2]; sellead[nsel] = f[3]; next }
fileno == 3 { if (FNR == 1) carrier = $0; else extra = 1; next }
END {
    if (mode == "segments") {
        for (g = 1; g <= ns; g++) print g "\t" spara[g] "\t" substr(para[spara[g]], sbeg[g], send[g] - sbeg[g] + 1)
        exit 0
    }
    if (bad_head) { print "VIOL the canonical block does not start with «### §" anchor " — »"; print "RESULT FAIL 1"; exit 0 }
    if (nsel == 0) viol("no selection rows")
    prev = 0; out = ""
    for (n = 1; n <= nsel; n++) {
        if (selno[n] != n) viol("selection row " n " has place «" selno[n] "»; places must be 1, 2, 3 … in order")
        if (selcnt[n] !~ /^[1-9][0-9]*$/) { viol("selection row " n " has a sentence count that is not a positive integer"); continue }
        if (sellead[n] == "") { viol("selection row " n " has an empty lead"); continue }
        g0 = 0
        for (g = prev + 1; g <= ns; g++) if (index(substr(para[spara[g]], sbeg[g], send[g] - sbeg[g] + 1), sellead[n]) == 1) { g0 = g; break }
        if (!g0) { viol("selection row " n ": no canonical sentence after the previous run starts with «" sellead[n] "»"); continue }
        g1 = g0 + selcnt[n] - 1
        if (g1 > ns || spara[g1] != spara[g0]) { viol("selection row " n ": a run of " selcnt[n] " sentences from «" sellead[n] "» leaves its canonical paragraph"); continue }
        run = substr(para[spara[g0]], sbeg[g0], send[g1] - sbeg[g0] + 1)
        if (count(run, "**") % 2) viol("selection row " n ": unbalanced «**» in «" substr(run, 1, 60) "…»")
        if (count(run, "`") % 2) viol("selection row " n ": unbalanced backticks in «" substr(run, 1, 60) "…»")
        if (count(run, "(") != count(run, ")")) viol("selection row " n ": unbalanced parentheses in «" substr(run, 1, 60) "…»")
        if (prev > 0 && g0 == prev + 1 && spara[g0] == spara[prev]) viol("selection rows " (n - 1) " and " n " are adjacent in one paragraph; merge them so that «[…]» always marks an omission")
        out = out (prev > 0 ? " […] " : "") run
        prev = g1
    }
    expected = "**§" anchor " — " title ".** " out
    if (mode == "print") { if (nviol) { print "RESULT FAIL " nviol; exit 0 } print expected; exit 0 }
    if (extra) viol("the carrier input has more than one line")
    if (carrier != expected) {
        m = 1; while (m <= length(expected) && substr(carrier, m, 1) == substr(expected, m, 1)) m++
        viol("the carrier line differs from the line rebuilt from the selection at byte " m ": carrier «" substr(carrier, (m > 40 ? m - 40 : 1), 100) "» / expected «" substr(expected, (m > 40 ? m - 40 : 1), 100) "»")
    }
    if (nviol) print "RESULT FAIL " nviol; else print "RESULT OK " nsel
}
