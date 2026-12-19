#!/bin/sh
# chain_control_needle.sh — shared CONTROL-NEEDLE helper for the evidence-chain
# gates (T324, §11.4.201(6)(7)).
#
# ── The rule this file mechanises ────────────────────────────────────────────
# §11.4.201(7)(b): a NULL IS NOT EVIDENCE until a control needle proves the
# instrument can see through the SAME path. Every absence a gate reports MUST
# cite a class-matched needle result. A zero with no needle is reported as
# INSTRUMENT_BLIND — never as a clean artifact.
#
# The null is the dangerous direction: a blind instrument and a genuinely clean
# artifact return the identical quiet zero, so "0 hits" alone can never
# distinguish "the thing is not there" from "I could not have seen it".
#
# ── Why a BARE-LITERAL needle is not enough ──────────────────────────────────
# §11.4.201(7)(b) requires the needle to share the certified query's
# LOAD-BEARING FEATURES. A literal needle certifies only the layers a literal
# crosses. Three traps MEASURED on this host (ugrep 7.8.4), each of which a
# literal needle sails straight through while the real query dies:
#
#   (1) ANCHORING.   `^\[PASS\]` counted 1 against a file holding THREE present
#                    `[PASS]` verdicts, because two of them were INDENTED. The
#                    zero-ish answer was an artifact of the anchor, not of the
#                    content.
#   (2) ERE DIALECT. `foo\|bar` counted 0 against a file holding both `foo` and
#                    `bar`: under ERE `\|` is a LITERAL pipe, so the query
#                    searched for a string nobody wrote. `foo|bar` counted 2.
#   (3) PIPELINE.    `grep -q X file | head -1` reports status 0 even when grep
#                    found nothing — a pipeline returns its LAST stage's status.
#
# So this library (a) classifies a pattern's structural features, (b) REFUSES a
# needle whose feature set does not cover the query's, and (c) never reads an
# exit status through a pipeline: every status is captured DIRECTLY into CN_RC
# on the line after the command that produced it.
#
# ── Honest boundary (§11.4.6) — read before trusting a certification ─────────
# A certified ABSENT means: this tool, with these flags, over these targets,
# COULD see a construct of the query's class, and still found none of the
# query. It does NOT mean the query expressed what its author intended. Trap
# (2) above is exactly that residue: `foo\|bar` is a perfectly visible literal
# query, so a class-matched needle can certify its zero honestly while the
# author's ALTERNATION intent was never searched for at all. Intent is a review
# question (§11.4.142/§11.4.194), not something a needle can decide.
#
# Nor does a certification say anything about whether the thing found is the
# THING or merely a CARRIER that mentions it (§11.4.201(7)(a)) — that is what
# cn_count_noncarrier and cn_certified_absence_noncarrier are for.
#
# ── Public API ───────────────────────────────────────────────────────────────
#   cn_pattern_class <pattern>              -> prints structural feature tokens
#   cn_needle_covers <query> <needle>       -> rc 0 iff needle covers query
#   cn_count <flags> <pattern> <target...>  -> CN_COUNT, CN_RC
#   cn_count_noncarrier <flags> <pattern> <target...>
#                                           -> CN_COUNT (carriers excluded; CN_RC 2 = blind)
#   cn_count_noncarrier_scoped <scope> <flags> <pattern> <file>
#   cn_certified_absence <flags> <needle> <pattern> <target...>
#   cn_certified_absence_noncarrier <flags> <needle> <pattern> <target...>
#   cn_certified_absence_noncarrier_scoped <scope> <flags> <needle> <pattern> <file>
#   cn_certified_emission <seam> <flags> <needle> <query> <pos-token> <reader> [<drive>...]
#        the RUNTIME ORACLE (round 5): sources the reader in a sandboxed bash, calls the seam under the drives
#        and judges what it PRINTED; the lexical result is a pre-filter that never decides PASS (see the block
#        'The RUNTIME ORACLE' below). Sets CN_RESULT, CN_DETAIL, CN_ORACLE_RESULT, CN_LEXICAL_RESULT.
#        all three set CN_RESULT to one of
#            PRESENT | ABSENT | INSTRUMENT_BLIND | NEEDLE_CLASS_MISMATCH
#        and return  0 (PRESENT/ABSENT) | 3 (blind) | 4 (class mismatch)
#   cn_reset / cn_pass / cn_fail / cn_blind / cn_skip / cn_summary
#   cn_verdict_of <file> <id>               -> prints one assertion's verdict
#
# ── Verdict line format (deliberately trap-proof) ────────────────────────────
#   CN-VERDICT<TAB><ID><TAB><PASS|FAIL|BLIND|SKIP><TAB><message>
# Always flush-left, never coloured, tab-separated. Trap (1) above is precisely
# what happens to a reader anchored at `^` when the emitter indents or colours,
# so this emitter does neither, and cn_verdict_of reads a specific assertion by
# ID rather than counting `[PASS]`-shaped text.
#
# ── Usage ────────────────────────────────────────────────────────────────────
#   . "$(dirname "$0")/lib/chain_control_needle.sh"     # source it
#   sh chain_control_needle.sh --selftest               # run its own fixtures
#
# ── Side-effects ─────────────────────────────────────────────────────────────
#   Read-only. --selftest writes ONLY inside a mktemp -d it removes on exit.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
#   POSIX sh, grep (ugrep-compatible), awk, mktemp.

CN_TAB=$(printf '\t')
CN_BS='\'

# ---------------------------------------------------------------------------
# Pattern classification
# ---------------------------------------------------------------------------

# _cn_strip_escaped_pipes <string> — removes every two-character `\|` sequence.
# Implemented with parameter expansion rather than sed on purpose: GNU sed's
# BRE treats `\|` as ALTERNATION, so using sed to reason about `\|` would
# reproduce trap (2) inside the very code meant to detect it.
_cn_strip_escaped_pipes() {
    _cn_s=$1
    _cn_esc="$CN_BS|"
    _cn_acc=''
    while :; do
        case $_cn_s in
            *"$_cn_esc"*)
                _cn_acc="$_cn_acc${_cn_s%%"$_cn_esc"*}"
                _cn_s=${_cn_s#*"$_cn_esc"}
                ;;
            *)
                _cn_acc="$_cn_acc$_cn_s"
                break
                ;;
        esac
    done
    printf '%s' "$_cn_acc"
}

# cn_pattern_class <pattern> — prints the pattern's structural feature tokens,
# space-separated, from the closed set:
#   anchor alternation group class escape quantifier literal
#
# Over-detection is the SAFE direction: claiming a feature the pattern does not
# use only makes the needle requirement stricter (§11.4.101 — the conservative
# choice is the reversible one). Under-detection would let a weak needle
# certify a query it never exercised, which is the failure this file exists to
# prevent.
cn_pattern_class() {
    _cn_p=$1
    _cn_c=''
    case $_cn_p in *'^'*|*'$'*) _cn_c="$_cn_c anchor" ;; esac

    # Bare `|` is ERE alternation; `\|` is a literal pipe and is NOT.
    _cn_bare=$(_cn_strip_escaped_pipes "$_cn_p")
    case $_cn_bare in *'|'*) _cn_c="$_cn_c alternation" ;; esac

    case $_cn_p in *'('*|*')'*) _cn_c="$_cn_c group" ;; esac
    case $_cn_p in *'['*|*']'*) _cn_c="$_cn_c class" ;; esac
    case $_cn_p in *"$CN_BS"*) _cn_c="$_cn_c escape" ;; esac
    case $_cn_p in *'*'*|*'+'*|*'?'*|*'{'*) _cn_c="$_cn_c quantifier" ;; esac

    if [ -z "$_cn_c" ]; then
        printf 'literal\n'
    else
        printf '%s\n' "${_cn_c# }"
    fi
}

# cn_needle_covers <query> <needle> — rc 0 iff every STRUCTURAL feature of the
# query also appears in the needle. `literal` imposes no requirement: any
# needle crosses the layers a bare literal crosses.
cn_needle_covers() {
    _cn_q=$(cn_pattern_class "$1")
    _cn_n=$(cn_pattern_class "$2")
    CN_QUERY_CLASS=$_cn_q
    CN_NEEDLE_CLASS=$_cn_n
    for _cn_f in $_cn_q; do
        [ "$_cn_f" = literal ] && continue
        case " $_cn_n " in
            *" $_cn_f "*) ;;
            *) CN_MISSING_CLASS=$_cn_f; return 1 ;;
        esac
    done
    CN_MISSING_CLASS=''
    return 0
}

# ---------------------------------------------------------------------------
# Counting — exit status captured DIRECTLY, never through a pipeline
# ---------------------------------------------------------------------------

# cn_count <flags> <pattern> <target...>
#   CN_RC    grep's own status: 0 matched, 1 no match, >=2 tool/target error
#   CN_COUNT total matching lines across all targets
cn_count() {
    _cn_flags=$1; shift
    _cn_pat=$1;   shift
    # Word-splitting of $_cn_flags is deliberate: it is a caller-supplied flag
    # list, not data.
    # shellcheck disable=SC2086
    _cn_out=$(grep $_cn_flags -h -c -e "$_cn_pat" "$@" 2>/dev/null)
    CN_RC=$?
    CN_COUNT=$(printf '%s\n' "$_cn_out" | awk '
        { n = $0; sub(/^.*:/, "", n); s += n + 0 }
        END { print s + 0 }')
    return 0
}

# ---------------------------------------------------------------------------
# Carrier-vs-code decision table (§11.4.201(7)(a), closed by PROPERTY not by
# instance, §11.4.276(C)). A match counts ONLY if it survives the stripper; the
# stripper removes exactly the text that is not executable/runtime content:
#
#   shape                                   shell      Go
#   --------------------------------------  ---------  ---------
#   whole-line comment (# or //)            carrier    carrier
#   TRAILING comment after real code        carrier    carrier   (code kept)
#   comment marker inside '...' "..." `...` code       code      (quoted data)
#   '#' not at a word start ($# ${#x} a#b)  code       n/a
#   block comment /* ... */ (any lines)     n/a        carrier
#   line starting with '*' (case arm *) ,   code       code      (NOT a comment
#     deref *p = f(), glob)                                       unless inside /* */)
#   heredoc body introduced by ':' / 'true' carrier    n/a       (no-op doc block)
#   any other heredoc body (cat <<EOF ...)  code       n/a       (emitted data)
#
# Language: decided by the target's file extension ONLY (*.go -> go, everything
#           else -> sh). There is NO ambient language or scope variable: a
#           stripper steered by the environment is an uncovered ambient read.
# Scope:    the *_scoped entry points take the seam function NAME as an ARGUMENT
#           (shell only, exactly one regular-file target). Both the needle and the
#           query are then confined to that function's body, header included, so a
#           seam's identity is part of the instrument: an emitter in a sibling
#           function never satisfies it. The LAST top-level definition of the name
#           wins (the one the shell finally binds). An absent seam is BLIND.
#
# FAIL-CLOSED: the shell stripper is a real tokenizer (quotes, $() ${} $(( ))
# [[ ]] backticks, heredocs, case, continuations). Any construct it does not
# model, and any unterminated quote/frame/heredoc/seam, yields a BLIND marker
# instead of a guessed classification: a carrier decision the tool cannot make is
# reported as INSTRUMENT_BLIND, never as a clean artifact.
# ---------------------------------------------------------------------------
_cn_strip_awk='# Carrier stripper (shell: a real tokenizer, Go: a line lexer). Fail-closed: anything unmodelled yields a BLIND marker.
BEGIN { Q = sprintf("%c", 39); US = sprintf("%c", 31); N = 0; BM = "CN-STRIP-BLIND" US }
{ L[++N] = $0 }
END {
    if (lang == "go") run_go(); else run_sh()
}
function mark(r) { print BM r }

# ---------------------------------------------------------------- Go
function strip_go(line,   n,i,c,out,e) {
    n = length(line); out = ""; i = 1
    while (i <= n) {
        c = substr(line, i, 1)
        if (blk) {
            if (c == "*" && substr(line, i + 1, 1) == "/") { blk = 0; i += 2; out = out " "; continue }
            i++; continue
        }
        if (raw) { out = out c; if (c == "`") raw = 0; i++; continue }
        if (c == "/" && substr(line, i + 1, 1) == "/") break
        if (c == "/" && substr(line, i + 1, 1) == "*") { blk = 1; i += 2; continue }
        if (c == "`") { raw = 1; out = out c; i++; continue }
        if (c == "\"" || c == Q) {
            e = c; out = out c; i++
            while (i <= n) {
                c = substr(line, i, 1)
                if (c == "\\") { out = out substr(line, i, 2); i += 2; continue }
                out = out c; i++
                if (c == e) break
            }
            continue
        }
        out = out c; i++
    }
    return out
}
function run_go(   i) {
    blk = 0; raw = 0
    for (i = 1; i <= N; i++) print strip_go(L[i])
    if (blk || raw) mark("unterminated block comment or raw string at end of file")
}

# ---------------------------------------------------------------- shell
function um(r, l) { if (UM == "") { UM = r; UML = (l == "") ? ln : l } halt = 1 }
function suppressed() {
    if (!noarg) return 0
    if (fd == nad) return 1
    if (FT[fd] == "D" && FSU[fd]) return 1
    return 0
}
function emit(s) { if (!suppressed()) cur_out = cur_out s }
function emitS(s) { cur_out = cur_out s }
function wmark() {
    if (W == "") { WP = 1; WSC = length(cur_out) + 1; WSL = ln; WCMD = cmdpos; WPF = patfirst }
    W = W "~"; WP = 0
}
function wadd(c, plain) {
    if (W == "") { WP = 1; WSC = length(cur_out) + 1; WSL = ln; WCMD = cmdpos; WPF = patfirst }
    W = W c
    if (!plain) WP = 0
    emit(c)
}
function push(t, x, y,   s) {
    s = suppressed()
    SW[fd] = W; SWP[fd] = WP; SWC[fd] = WSC; SWL[fd] = WSL; SWM[fd] = WCMD; SCP[fd] = cmdpos
    SRP[fd] = redirpend; SRS[fd] = redirsave; SNA[fd] = noarg; SNAD[fd] = nad; SFP[fd] = fnpend
    fd++; FT[fd] = t; FX[fd] = x; FY[fd] = y; FSU[fd] = s; FL[fd] = ln
    W = ""; WP = 1; noarg = 0; redirpend = 0; fnpend = 0
}
function pop(   f) {
    f = fd
    while (cs > 0 && CSd[cs] >= f) { um("case statement not closed inside a nested construct"); cs-- }
    fd--
    W = SW[fd]; WP = SWP[fd]; WSC = SWC[fd]; WSL = SWL[fd]; WCMD = SWM[fd]; cmdpos = SCP[fd]
    redirpend = SRP[fd]; redirsave = SRS[fd]; noarg = SNA[fd]; nad = SNAD[fd]; fnpend = SFP[fd]
}
function nl() {
    O[ln] = cur_out; cur_out = ""; ln++; col = 1
    if (ln <= N) { cur = L[ln]; len = length(cur) } else { cur = ""; len = 0 }
}
function heredoc_bodies(   k, line, t, found) {
    O[ln] = cur_out; cur_out = ""
    for (k = 1; k <= hdn; k++) {
        found = 0
        while (ln + 1 <= N) {
            ln++; line = L[ln]
            t = line
            if (HDs[k]) sub(/^\t+/, "", t)
            if (t == HD[k]) { O[ln] = ""; found = 1; break }
            O[ln] = HDc[k] ? "" : line
            if (HDc[k] && !HDq[k] && (index(line, "$(") > 0 || index(line, "`") > 0 || index(line, "${") > 0)) { um("expansion inside an unquoted no-op here-document body (bash runs it)", ln); return }
        }
        if (!found) { um("unterminated here-document", HDl[k]); return }
    }
    hdn = 0
    ln++; col = 1
    if (ln <= N) { cur = L[ln]; len = length(cur) } else { cur = ""; len = 0 }
}
function sqspan(   sl) {
    sl = ln
    emit(Q); col++
    while (1) {
        if (col > len) { if (ln >= N) { um("unterminated single-quoted string", sl); return } nl(); continue }
        c = substr(cur, col, 1)
        emit(c); col++
        if (c == Q) return
    }
}
function ansispan(   sl, c) {
    sl = ln
    emit(Q); col++
    while (1) {
        if (col > len) { if (ln >= N) { um("unterminated $-quoted string", sl); return } nl(); continue }
        c = substr(cur, col, 1)
        if (c == "\\") { emit(substr(cur, col, 2)); col += 2; continue }
        emit(c); col++
        if (c == Q) return
    }
}
function bq(   sl, c) {
    sl = ln
    emit("`"); col++
    while (1) {
        if (col > len) { um("backquoted command substitution spanning lines", sl); return }
        c = substr(cur, col, 1)
        if (c == "\\") { emit(substr(cur, col, 2)); col += 2; continue }
        if (c == Q || c == "\"" || c == "#" || (c == "$" && substr(cur, col + 1, 1) == "(")) { um("quote, comment or nested substitution inside backquotes", sl); return }
        emit(c); col++
        if (c == "`") return
    }
}
# dollar forms shared by every frame that expands: sets wmark first when the frame owns a word
function dollar(own,   c2, c3) {
    c2 = substr(cur, col + 1, 1); c3 = substr(cur, col + 2, 1)
    if (c2 == "(" && c3 == "(") { if (own) wmark(); emitS("$(("); col += 3; push("A", 2, "w"); return }
    if (c2 == "(") { if (own) wmark(); emitS("$("); col += 2; push("C", 0, ""); cmdpos = 1; return }
    if (c2 == "{") { if (own) wmark(); emitS("${"); col += 2; push("B", (FT[fd] == "D" || (FT[fd] == "B" && FX[fd])) ? 1 : 0, ""); return }
    if (c2 == "[") { um("old-style $[ ] arithmetic"); return }
    if (own && c2 == Q) { wmark(); emit("$"); col++; ansispan(); return }
    if (own) wmark()
    emit("$"); col++
}
function begin_candidate(sc, sl) {
    if (cdepth != 0 || gdepth != 0 || fd != 1) { um("seam definition nested in a compound command or group (a conditional definition is undecidable)"); return }
    scst = 1; CSC = sc; CSL = sl
}
function open_region() { Rn++; RSl[Rn] = CSL; RSc[Rn] = CSC }
function close_region() { REl[Rn] = ln; REc[Rn] = length(cur_out); scst = 0; ndef++ }
function word_event(w, wc, wp,   ncp, rest, asg) {
    if (FT[fd] == "K") { if (w == "]]" && wp) { pop(); cmdpos = 0 } ; return }
    ncp = 0
    if (scst == 1 || scst == 2) {
        if (wp && w == "{") { gdepth++; scst = 3; open_region(); cmdpos = 1; fnpend = 0; return }
        um("seam header not followed by a brace group or a subshell body"); return
    }
    if (wc && !fnpend) {
        asg = (w ~ /^[A-Za-z_][A-Za-z0-9_]*=/)
        if (asg) { cmdpos = 1; return }
    }
    if (fnpend && !wc) {
        fnpend = 0
        if (scope != "" && wp && w == scope) { begin_candidate(FNSC, FNSL); cmdpos = 0 }
        else cmdpos = 1
        return
    }
    fnpend = 0
    if (wc) {
        cmdw = w
        if (wp && (w == ":" || w == "true")) { noarg = 1; nad = fd } else noarg = 0
    }
    if (wc && wp) {
        if (w == "{") { gdepth++; ncp = 1 }
        else if (w == "}") { if (gdepth > 0) gdepth--; ncp = 0; if (scst == 3 && gdepth == 0) close_region() }
        else if (w == "then" || w == "do" || w == "else" || w == "elif" || w == "!" || w == "time") ncp = 1
        else if (w == "if" || w == "while" || w == "until") { cdepth++; ncp = 1 }
        else if (w == "for" || w == "select") { cdepth++; ncp = 0 }
        else if (w == "fi" || w == "done") { if (cdepth > 0) cdepth--; ncp = 0 }
        else if (w == "case") { cs++; CSd[cs] = fd; CSs[cs] = 1; cdepth++; ncp = 0 }
        else if (w == "esac") { if (cs > 0 && CSd[cs] == fd) { cs--; if (cdepth > 0) cdepth-- } ncp = 0 }
        else if (w == "function") { fnpend = 1; FNSC = WSC; FNSL = WSL; ncp = 0 }
        else if (w == "[[") { cmdpos = 0; push("K", 0, ""); return }
        else if (scope != "" && w == scope) {
            rest = substr(cur, col)
            if (rest ~ /^[ \t]*\([ \t]*\)/) begin_candidate(WSC, WSL)
            ncp = 0
        }
        else ncp = 0
        cmdpos = ncp; return
    }
    if (cs > 0 && CSd[cs] == fd && CSs[cs] == 1 && wp && w == "in") { CSs[cs] = 2; patfirst = 1; cmdpos = 1; return }
    if (wc && cs > 0 && CSd[cs] == fd && CSs[cs] == 2 && wp && w == "esac") { cs--; if (cdepth > 0) cdepth--; cmdpos = 0; return }
    cmdpos = ncp
}
function wend(   w, wc, wp) {
    if (W == "") return
    w = W; wc = WCMD; wp = WP; W = ""; WP = 1
    if (redirpend) { redirpend = 0; cmdpos = redirsave; return }
    word_event(w, wc, wp)
}
function heredoc_op(   j, strip, d, c, q, k, car, hq) {
    j = col + 2; strip = 0
    if (substr(cur, j, 1) == "-") { strip = 1; j++ }
    while (substr(cur, j, 1) ~ /^[ \t]$/) j++
    d = ""; hq = 0
    while (j <= len) {
        c = substr(cur, j, 1)
        if (c == Q || c == "\"" || c == "\\") hq = 1
        if (c == Q) { k = index(substr(cur, j + 1), Q); if (k == 0) { um("heredoc delimiter quote not closed"); return } d = d substr(cur, j + 1, k - 1); j += k + 1; continue }
        if (c == "\"") { k = index(substr(cur, j + 1), "\""); if (k == 0) { um("heredoc delimiter quote not closed"); return } d = d substr(cur, j + 1, k - 1); j += k + 1; continue }
        if (c == "\\") { d = d substr(cur, j + 1, 1); j += 2; continue }
        if (c ~ /^[ \t;&|()<>]$/) break
        d = d c; j++
    }
    if (d == "") { um("here-document delimiter not understood"); return }
    hdn++; HD[hdn] = d; HDs[hdn] = strip; HDq[hdn] = hq; HDc[hdn] = noarg ? 1 : 0; HDl[hdn] = ln
    emitS(substr(cur, col, j - col)); col = j
}
function step_normal(   c, c2, c3, t) {
    if (col > len) {
        wend()
        if (hdn > 0) heredoc_bodies(); else nl()
        cmdpos = 1; noarg = 0
        if (cs > 0 && CSd[cs] == fd && CSs[cs] == 2) patfirst = 1
        return
    }
    c = substr(cur, col, 1)
    if (c == "\\") {
        if (col == len) { emitS(c); col++; CONT[ln] = 1; nl(); return }
        wmark(); emit(substr(cur, col, 2)); col += 2; return
    }
    if (c == Q) { wmark(); sqspan(); return }
    if (c == "\"") { wmark(); emit(c); col++; push("D", 0, ""); return }
    if (c == "`") { wmark(); bq(); return }
    if (c == "$") { dollar(1); return }
    if (c == "#") {
        if (W == "") { col = len + 1; return }
        wadd(c, 1); col++; return
    }
    if (c == " " || c == "\t") { wend(); emitS(c); col++; return }
    if ((c == ";" || c == "&" || c == "|" || c == "<" || c == ">" || c == "(") && col + 1 == len && substr(cur, len, 1) == "\\") { um("operator split by a line continuation"); return }
    if (c == ";") {
        wend()
        if (scst == 1 || scst == 2) { um("seam header interrupted"); return }
        if (cs > 0 && CSd[cs] == fd && CSs[cs] == 3 && substr(cur, col + 1, 1) == ";") {
            t = (substr(cur, col + 2, 1) == "&") ? 3 : 2
            emitS(substr(cur, col, t)); col += t; CSs[cs] = 2; patfirst = 1; cmdpos = 1; noarg = 0; return
        }
        if (cs > 0 && CSd[cs] == fd && CSs[cs] == 3 && substr(cur, col + 1, 1) == "&") { emitS(";&"); col += 2; CSs[cs] = 2; patfirst = 1; cmdpos = 1; noarg = 0; return }
        emitS(c); col++; cmdpos = 1; noarg = 0; return
    }
    if (c == "&" || c == "|") {
        wend()
        if (scst == 1 || scst == 2) { um("seam header interrupted"); return }
        c2 = substr(cur, col + 1, 1)
        if (c2 == c || (c == "|" && c2 == "&")) { emitS(c c2); col += 2 } else { emitS(c); col++ }
        cmdpos = 1; noarg = 0; return
    }
    if (c == "(") {
        wend()
        if (cs > 0 && CSd[cs] == fd && CSs[cs] == 2 && patfirst) { emitS(c); col++; return }
        if (substr(cur, col + 1, 1) == "(" && (cmdpos || cmdw == "for" || cmdw == "select") && scst == 0) { emitS("(("); col += 2; push("A", 2, "c"); return }
        if (scst == 2) { scst = 5; sfd = fd; open_region() }
        emitS(c); col++; push("P", 0, ""); cmdpos = 1; return
    }
    if (c == ")") {
        wend()
        if (cs > 0 && CSd[cs] == fd && CSs[cs] == 2) { emitS(c); col++; CSs[cs] = 3; patfirst = 0; cmdpos = 1; noarg = 0; return }
        if (FT[fd] == "C") { emitS(c); col++; pop(); return }
        if (FT[fd] == "P") {
            emitS(c); col++; pop()
            if (scst == 1 && fd == 1) scst = 2
            else if (scst == 5 && fd == sfd) close_region()
            cmdpos = 1; return
        }
        um("unbalanced closing parenthesis"); return
    }
    if (c == "<" || c == ">") {
        wend()
        c2 = substr(cur, col + 1, 1); c3 = substr(cur, col + 2, 1)
        if (c == "<" && c2 == "<" && c3 == "<") { emitS("<<<"); col += 3; redirpend = 1; redirsave = cmdpos; return }
        if (c == "<" && c2 == "<") { heredoc_op(); return }
        if (c2 == "(") { emitS(c "("); col += 2; redirpend = 0; push("C", 0, ""); cmdpos = 1; return }
        if (c2 == ">" || c2 == "&" || c2 == "|") { emitS(c c2); col += 2 } else { emitS(c); col++ }
        redirpend = 1; redirsave = cmdpos; return
    }
    wadd(c, 1); col++
}
function step_dq(   c) {
    if (col > len) { if (hdn > 0) { um("here-document pending inside a string"); return } nl(); return }
    c = substr(cur, col, 1)
    if (c == "\\") { if (col == len) CONT[ln] = 1; emit(substr(cur, col, 2)); col += 2; return }
    if (c == "\"") { emit(c); col++; pop(); return }
    if (c == "$") { dollar(0); return }
    if (c == "`") { bq(); return }
    emit(c); col++
}
function step_param(   c) {
    if (col > len) { if (hdn > 0) { um("here-document pending inside a parameter expansion"); return } nl(); return }
    c = substr(cur, col, 1)
    if (c == "}") { emit(c); col++; pop(); return }
    if (c == "\\") { if (col == len) CONT[ln] = 1; emit(substr(cur, col, 2)); col += 2; return }
    if (c == Q) {
        if (FX[fd]) { emit(c); col++; return }
        sqspan(); return
    }
    if (c == "\"") { emit(c); col++; push("D", 0, ""); return }
    if (c == "$" && substr(cur, col + 1, 1) == Q) { emit("$"); col++; ansispan(); return }
    if (c == "$") { dollar(0); return }
    if (c == "`") { bq(); return }
    emit(c); col++
}
function step_arith(   c) {
    if (col > len) { if (hdn > 0) { um("here-document pending inside arithmetic"); return } nl(); return }
    c = substr(cur, col, 1)
    if (c == "\\") { if (col == len) CONT[ln] = 1; emit(substr(cur, col, 2)); col += 2; return }
    if (c == Q) { sqspan(); return }
    if (c == "\"") { emit(c); col++; push("D", 0, ""); return }
    if (c == "$") { dollar(0); return }
    if (c == "`") { bq(); return }
    if (c == "(") { FX[fd]++; emit(c); col++; return }
    if (c == ")") {
        if (FX[fd] == 2) {
            if (substr(cur, col + 1, 1) != ")") { um("ambiguous (( ... ) construct"); return }
            emitS("))"); col += 2
            t = FY[fd]; pop()
            if (t == "c") cmdpos = 0
            return
        }
        FX[fd]--; emit(c); col++; return
    }
    emit(c); col++
}
function step_cond(   c) {
    if (col > len) { wend(); if (hdn > 0) { um("here-document pending inside [[ ]]"); return } nl(); return }
    c = substr(cur, col, 1)
    if (c == "\\") { if (col == len) CONT[ln] = 1; wmark(); emit(substr(cur, col, 2)); col += 2; return }
    if (c == Q) { wmark(); sqspan(); return }
    if (c == "\"") { wmark(); emit(c); col++; push("D", 0, ""); return }
    if (c == "`") { wmark(); bq(); return }
    if (c == "$") { dollar(1); return }
    if (c == "#" && W == "") { col = len + 1; return }
    if (c == " " || c == "\t") { wend(); emitS(c); col++; return }
    if (c == ";" || c == "&" || c == "|" || c == "(" || c == ")" || c == "<" || c == ">") { wend(); emitS(c); col++; return }
    wadd(c, 1); col++
}
function run_sh(   i, t, r, f, line, ok) {
    ln = 1; col = 1; cur = (N >= 1) ? L[1] : ""; len = length(cur); cur_out = ""
    fd = 1; FT[1] = "T"; FSU[1] = 0; FL[1] = 1
    W = ""; WP = 1; cmdpos = 1; patfirst = 0; noarg = 0; nad = 0; redirpend = 0; fnpend = 0
    cs = 0; hdn = 0; gdepth = 0; cdepth = 0; scst = 0; Rn = 0; ndef = 0; UM = ""; halt = 0
    while (ln <= N && !halt) {
        t = FT[fd]
        if (t == "D") step_dq()
        else if (t == "B") step_param()
        else if (t == "A") step_arith()
        else if (t == "K") step_cond()
        else step_normal()
    }
    if (UM == "") {
        wend()
        if (fd > 1) um("unterminated construct (quote, substitution or group)", FL[fd])
        else if (scst != 0) um("seam definition not closed before end of file", CSL)
        else if (cs > 0) um("case statement not closed", 1)
        if (UM == "") O[ln] = cur_out
    }
    if (UM != "" && scope != "" && Rn >= 1 && scst == 0 && !(UML == "")) {
        ok = 1
        for (i = UML; i <= N; i++) {
            line = L[i]
            if (index(line, scope) > 0) { ok = 0; break }
        }
        if (ok) UM = ""
    }
    if (UM != "") { mark(UM " (line " UML ")"); return }
    if (scope != "" && Rn < 1) { mark("seam function " scope " not defined in the reader"); return }
    if (scope == "") { for (i = 1; i <= N; i++) S[i] = O[i]; joined_print(); return }
    r = Rn
    for (i = 1; i <= N; i++) {
        line = O[i]
        if (i < RSl[r] || i > REl[r]) { S[i] = ""; continue }
        f = 1; t = length(line)
        if (i == RSl[r]) f = RSc[r]
        if (i == REl[r]) t = REc[r]
        S[i] = substr(line, f, t - f + 1)
    }
    joined_print()
}
# a backslash-newline joins the two physical lines into one logical line (the shell removes it before it tokenises):
# print the joined text on the first line and blank lines after it, so a token split by a continuation is one token
function joined_print(   i, j, k, t) {
    i = 1
    while (i <= N) {
        t = S[i]; j = i
        while (CONT[j] && j < N && t ~ /\\$/) { sub(/\\$/, "", t); j++; t = t S[j] }
        print t
        for (k = i + 1; k <= j; k++) print ""
        i = j + 1
    }
}
'

# _cn_scope_ok <scope> — a scope is empty or a plain identifier.
_cn_scope_ok() {
    case $1 in
        '') return 0 ;;
        [0-9]*|*[!A-Za-z0-9_]*) return 1 ;;
    esac
    return 0
}

# _cn_strip_file <file> <scope> — prints the file with carriers removed. The
# language comes from the file extension only. On an unmodelled construct the
# LAST output line is the BLIND marker (CN-STRIP-BLIND, US, reason).
_cn_strip_file() {
    case $1 in *.go) _cn_sl=go ;; *) _cn_sl=sh ;; esac
    awk -v lang="$_cn_sl" -v scope="$2" "$_cn_strip_awk" "$1"
}

# _cn_cnc <scope> <flags> <pattern> <target...> — shared body of the
# noncarrier counters. Sets CN_COUNT, CN_RC, CN_DETAIL_EXTRA.
_cn_cnc() {
    _cn_scope=$1; _cn_flags=$2; _cn_pat=$3; shift 3
    CN_COUNT=0; CN_RC=2; CN_DETAIL_EXTRA=''
    _cn_us=$(printf '\037')
    if ! _cn_scope_ok "$_cn_scope"; then
        CN_DETAIL_EXTRA="invalid scope name"; return 0
    fi
    if [ -n "$_cn_scope" ]; then
        if [ "$#" -ne 1 ] || [ ! -f "$1" ]; then
            CN_DETAIL_EXTRA="a scoped count needs exactly one regular-file target"; return 0
        fi
        case $1 in *.go) CN_DETAIL_EXTRA="a seam scope is shell-only"; return 0 ;; esac
    fi
    _cn_cflags=''
    for _cn_w in $_cn_flags; do
        case $_cn_w in
            -R|-r|--include=*|--exclude=*|--exclude-dir=*|--include-dir=*) ;;
            *) _cn_cflags="$_cn_cflags $_cn_w" ;;
        esac
    done
    # shellcheck disable=SC2086
    _cn_files=$(grep $_cn_flags -l -e '' "$@" 2>/dev/null)
    _cn_lrc=$?
    if [ "$_cn_lrc" -ge 2 ]; then CN_RC=$_cn_lrc; return 0; fi
    _cn_total=0
    _cn_ifs=$IFS
    # a file name holding * ? [ must not be glob-expanded by the loop word list
    case $- in *f*) _cn_fwas=1 ;; *) _cn_fwas=0; set -f ;; esac
    IFS='
'
    for _cn_f in $_cn_files; do
        IFS=$_cn_ifs
        _cn_s=$(_cn_strip_file "$_cn_f" "$_cn_scope")
        _cn_src=$?
        if [ "$_cn_src" -ne 0 ]; then
            [ "$_cn_fwas" -eq 1 ] || set +f
            CN_DETAIL_EXTRA="the carrier stripper (awk) exited $_cn_src on $_cn_f: a truncated stream is never counted"
            CN_COUNT=0; CN_RC=2; return 0
        fi
        _cn_last=$(printf '%s\n' "$_cn_s" | tail -n 1)
        case $_cn_last in
            CN-STRIP-BLIND"$_cn_us"*)
                IFS=$_cn_ifs; [ "$_cn_fwas" -eq 1 ] || set +f
                CN_DETAIL_EXTRA="carrier stripper could not classify $_cn_f: ${_cn_last#CN-STRIP-BLIND"$_cn_us"}"
                CN_COUNT=0; CN_RC=2; return 0 ;;
        esac
        # shellcheck disable=SC2086
        _cn_c=$(printf '%s\n' "$_cn_s" | grep $_cn_cflags -c -e "$_cn_pat" 2>/dev/null)
        _cn_crc=$?
        if [ "$_cn_crc" -ge 2 ]; then
            IFS=$_cn_ifs; [ "$_cn_fwas" -eq 1 ] || set +f
            CN_DETAIL_EXTRA="the count pass errored (grep rc=$_cn_crc: invalid pattern or flags)"
            CN_COUNT=0; CN_RC=$_cn_crc; return 0
        fi
        _cn_total=$((_cn_total + ${_cn_c:-0}))
    done
    IFS=$_cn_ifs; [ "$_cn_fwas" -eq 1 ] || set +f
    CN_COUNT=$_cn_total
    if [ "$_cn_total" -gt 0 ]; then CN_RC=0; else CN_RC=1; fi
    return 0
}

# cn_count_noncarrier <flags> <pattern> <target...>
#   As cn_count, but only text that survives the carrier stripper is searched
#   (see the decision table above). File SELECTION (-R, --include, --exclude)
#   is done by grep -l over the raw targets; the counting is done on the
#   stripped stream with the selection flags removed. CN_RC is 2 (never 1) when
#   the stripper cannot classify a file or the count pass errors.
cn_count_noncarrier() {
    _cn_f1=$1; _cn_p1=$2; shift 2
    _cn_cnc '' "$_cn_f1" "$_cn_p1" "$@"
}

# cn_count_noncarrier_scoped <scope> <flags> <pattern> <file>
cn_count_noncarrier_scoped() {
    _cn_s1=$1; _cn_f1=$2; _cn_p1=$3; shift 3
    _cn_cnc "$_cn_s1" "$_cn_f1" "$_cn_p1" "$@"
}

# ---------------------------------------------------------------------------
# The certification primitive
# ---------------------------------------------------------------------------

# _cn_run <kind> <scope> <flags> <pattern> <target...>
_cn_run() {
    _cn_kind=$1; _cn_rscope=$2; _cn_rflags=$3; _cn_rpat=$4; shift 4
    case $_cn_kind in
        plain) cn_count "$_cn_rflags" "$_cn_rpat" "$@"; CN_DETAIL_EXTRA='' ;;
        *)     _cn_cnc "$_cn_rscope" "$_cn_rflags" "$_cn_rpat" "$@" ;;
    esac
}

_cn_certify() {
    _cn_kind=$1;    shift
    _cn_cscope=$1;  shift
    _cn_cflags2=$1; shift
    _cn_needle=$1;  shift
    _cn_query=$1;   shift

    CN_RESULT=''
    CN_DETAIL=''
    CN_COUNT=0

    if ! cn_needle_covers "$_cn_query" "$_cn_needle"; then
        CN_RESULT=NEEDLE_CLASS_MISMATCH
        CN_DETAIL="needle class [$CN_NEEDLE_CLASS] does not cover query class [$CN_QUERY_CLASS] (missing: $CN_MISSING_CLASS); a needle that does not exercise the query's load-bearing features certifies nothing"
        return 4
    fi

    # The needle goes through the SAME tool, the SAME flags and the SAME
    # targets: the PATH is part of the instrument (§11.4.201(7)(c)).
    _cn_run "$_cn_kind" "$_cn_cscope" "$_cn_cflags2" "$_cn_needle" "$@"
    _cn_nrc=$CN_RC
    _cn_ncount=$CN_COUNT

    if [ "$_cn_nrc" -ge 2 ]; then
        CN_RESULT=INSTRUMENT_BLIND
        CN_DETAIL="the instrument errored (rc=$_cn_nrc) on the needle; targets unreadable, tool failure or unclassifiable input — nothing was observed${CN_DETAIL_EXTRA:+ ($CN_DETAIL_EXTRA)}"
        return 3
    fi
    if [ "$_cn_ncount" -eq 0 ]; then
        CN_RESULT=INSTRUMENT_BLIND
        CN_DETAIL="control needle [$_cn_needle] returned 0 through this path; the instrument cannot see here, so a zero for the query says NOTHING about the artifact"
        return 3
    fi

    _cn_run "$_cn_kind" "$_cn_cscope" "$_cn_cflags2" "$_cn_query" "$@"
    if [ "$CN_RC" -ge 2 ]; then
        CN_RESULT=INSTRUMENT_BLIND
        CN_DETAIL="the instrument errored (rc=$CN_RC) on the query although the needle was visible${CN_DETAIL_EXTRA:+ ($CN_DETAIL_EXTRA)}"
        return 3
    fi
    if [ "$CN_COUNT" -gt 0 ]; then
        CN_RESULT=PRESENT
        CN_DETAIL="$CN_COUNT match(es); needle saw $_cn_ncount"
        return 0
    fi
    CN_RESULT=ABSENT
    CN_DETAIL="0 matches, CERTIFIED by control needle [$_cn_needle] which returned $_cn_ncount through the same tool, flags and targets"
    return 0
}

# cn_certified_absence <flags> <needle> <query> <target...>
cn_certified_absence() { _cn_certify plain '' "$@"; }

# cn_certified_absence_noncarrier <flags> <needle> <query> <target...>
cn_certified_absence_noncarrier() { _cn_certify nc '' "$@"; }

# cn_certified_absence_noncarrier_scoped <scope> <flags> <needle> <query> <file>
cn_certified_absence_noncarrier_scoped() {
    _cn_sc1=$1; shift
    _cn_certify nc "$_cn_sc1" "$@"
}

# ---------------------------------------------------------------------------
# The RUNTIME ORACLE (v3, structural replacement). Decides whether a reader's seam EMITS.
# ---------------------------------------------------------------------------
# WHY: a LEXICAL scan of arbitrary bash can never decide what the code does at run time (the round-4 reviewer
# drove 162 fixtures: 17 false PASS, 7 false FAIL, and the class is unbounded: discarded heredocs, dead branches,
# eval, unset -f, embedded programs). So the verdict of a gate that certifies a reader's SEAM (the A5 assertions)
# is decided by RUNNING it: a sandboxed bash sources the reader, calls the seam under a fixed set of probe DRIVES
# and the verdict follows what the seam ACTUALLY printed. The lexical stripper stays, but only as a cheap
# pre-filter: it can turn a NOEMIT result toward BLIND, never to PASS, and it never vetoes an observed emission.
#
#   cn_certified_emission <seam> <flags> <needle> <query> <pos-token> <reader> [<drive>...]
#       <pos-token> is a string that matches <query> (the positive control emits it; the library checks it
#       matches). <drive> is a snippet of bash that CALLS the seam (default: `<seam> x`); it may set variables
#       and write files under "$CN_W" (= /work, a private scratch dir). Sets CN_RESULT, CN_DETAIL,
#       CN_ORACLE_RESULT (EMIT|NOEMIT|BLIND) and CN_LEXICAL_RESULT, and returns
#       0 (PRESENT/ABSENT) | 3 (blind) | 4 (class mismatch).
#
# Combination (a closed table; neither half decides alone):
#     oracle BLIND                           -> INSTRUMENT_BLIND
#     oracle EMIT   + any lexical result     -> PRESENT   (an observed emission is not vetoed by a source scan)
#     oracle NOEMIT + lexical ABSENT         -> ABSENT    (both halves agree: not wired)
#     oracle NOEMIT + lexical PRESENT/BLIND  -> INSTRUMENT_BLIND (the text mentions it, run time never printed it)
#
# ISOLATION (a classes, not a list). Every drive runs in its own bubblewrap sandbox whose root is BUILT UP from
# what bash needs (/usr, /etc and the usual symlinks, read-only), NOT the host root: there is no /run, /var, /home
# or runtime directory, so no D-Bus or other host service socket exists to connect to; all namespaces are
# unshared (user, ipc, pid, net, uts, cgroup: no network, no abstract sockets of the host); capabilities are
# dropped; the environment is cleared; the only writable place is /work (a private scratch dir) and /tmp and
# /home/user are tmpfs; the directory of the reader is mounted read-only. Network clients, privilege tools and
# the host-service tools (curl wget nc ssh git sudo docker systemctl systemd-run busctl dbus-send ...) are
# POISONED: the stub is mounted over the real binary AND first on PATH, so even an absolute path reaches the stub,
# and a call to one makes the result BLIND. The isolation probe proves these properties by TRYING them from inside
# (write outside the scratch dir, find a socket, reach the host loopback listener, run systemd-run/busctl/dbus-send,
# compare namespace ids, call a poisoned absolute path); the word `bwrap` on PATH proves nothing. When the probe
# fails (isolation=none) the reader is NEVER run and the verdict is INSTRUMENT_BLIND: an unisolated run would give
# the reader the operator's file system and network, and its output cannot be trusted as evidence.
#
# THE VERDICT IS DECIDED OUTSIDE THE READER'S SHELL. The reader shares a bash with nothing the oracle needs:
# there is no marker file, no transcript file and no positional parameter it can reach. The decision channel is
# the process boundary: the sandboxed bash writes the call output to its own stdout and stderr (files the sandbox
# does not mount; the reader reaches them only as its own output), a fixed line `CN-BEGIN` printed AFTER the reader
# was sourced marks "the seam is defined and about to be called" (output before it, including everything the reader
# prints or exits with while being sourced, is discarded), and the parent counts from there. After sourcing, the
# harness first turns the shell back into a known one: it enters POSIX mode (special builtins can no longer be
# shadowed by functions), unsets every function named like a bash builtin and `command_not_found_handle`
# (so `type`, `declare`, `command`, `builtin` ... overridden by the reader are gone), clears every trap and
# xtrace, and only then tests the seam with declare -F. Output that is bash's own diagnostics (`file: line N: ...`,
# `command not found`, `numeric argument required`) or xtrace (`+ ...`) is bash talking, not the seam, and is
# dropped before counting. A per-reader CANARY (an undefined seam name run through the same path) must report
# NOSEAM and print nothing: a reader that makes an absent command look present (a `command_not_found_handle`, a
# shadowed `type`) is BLIND, whichever way it does it. Every drive is repeated (CN_ORC_REPS, default 3) and the
# repetitions must agree: a seam that depends on $RANDOM or the clock is BLIND, not a verdict. After the first
# drive that does not run cleanly (no seam, time budget exceeded, poisoned tool) the remaining drives are skipped.
#
# The oracle first proves itself through the same path with synthetic readers (positive control on stdout and on
# stderr, negative control, a source-time-only emitter on stdout and on stderr that must not count, bash
# diagnostics and xtrace that must not count, a reader that shadows the shell's own commands and no seam, an
# absent seam that must be reported absent); any failed control makes the verdict BLIND. The timeout path is
# proven by the oracle test (a reader that never returns, one that ignores TERM), not on every call.
#
# RESIDUALS (stated, not hidden): (1) a verdict holds for the probe drives only; a seam that emits under another
# input is reported NOEMIT, which is never PASS (fail-closed). (2) a reader that behaves differently when run by
# the oracle than by its real gate (it tests for the sandbox: the fake HOME, the namespaces, /proc/1/comm) defeats
# it; the poison list makes it visible only if it calls a poisoned tool. (3) a reader written to defeat THIS
# oracle (it shadows `set` AND `unset` after turning POSIX mode off, or kills the harness fd) is out of scope:
# the run is confined and never PASS by default, but it is not proven impossible. (4) the oracle proves "printed
# under these drives", not that the printing is the right behaviour (§11.4.108 still owes the real end-to-end run).
CN_ORC_ISO=''
CN_ORC_ISO_WHY=''
_cn_orc_budget=20
# CN_ORC_REPS (tests only; default 3) sets the repetitions per drive
case ${CN_ORC_REPS:-3} in ''|*[!0-9]*|0) _cn_orc_reps=3 ;; *) _cn_orc_reps=${CN_ORC_REPS:-3} ;; esac
_cn_orc_poison_tools='curl wget nc ncat socat telnet ftp ssh scp sftp rsync git sudo doas docker podman kubectl systemctl systemd-run busctl dbus-send gdbus loginctl machinectl'
_cn_orc_shadows=': . [ alias bg bind break builtin caller cd command compgen complete compopt continue declare dirs disown echo enable eval exec exit export false fc fg getopts hash help history jobs kill let local logout mapfile popd printf pushd pwd read readarray readonly return set shift shopt source suspend test times trap true type typeset ulimit umask unalias unset wait command_not_found_handle'

# _cn_q <string> — prints the string single-quoted for a bash script.
_cn_q() { printf "'%s'" "$(printf '%s' "$1" | sed "s/'/'\\\\''/g")"; }

# _cn_orc_mk <wdir> — the per-run directory layout: h (harness, read-only inside), work (writable inside),
# poison (stubs, read-only inside), poisonlog (stub hits), o (outputs: NOT mounted in the sandbox).
_cn_orc_mk() {
    mkdir -p "$1/h" "$1/work" "$1/poison" "$1/poisonlog" "$1/o" || return 1
    for _cn_pt in $_cn_orc_poison_tools; do
        printf '#!/bin/sh\nprintf "CN-POISON-HIT %s\\n" >> /poisonlog/hit 2>/dev/null\nprintf "CN-POISON-HIT %s\\n" >&2\nexit 97\n' "$_cn_pt" "$_cn_pt" > "$1/poison/$_cn_pt"
        chmod +x "$1/poison/$_cn_pt"
    done
    return 0
}

# _cn_orc_sbx <wdir> <poison 0|1> <readerdir> <budget> <out> <err> <script-inside> — runs the script in the
# sandbox. Returns the exit status of timeout(1) (124 on the time budget, 137 when it had to be killed).
_cn_orc_sbx() {
    _sx_wd=$1; _sx_poison=$2; _sx_rdir=$3; _sx_budget=$4; _sx_out=$5; _sx_err=$6; _sx_script=$7
    set -- --unshare-all --die-with-parent --new-session --cap-drop ALL --clearenv \
        --setenv HOME /home/user --setenv TMPDIR /tmp --setenv LC_ALL C --setenv CN_W /work \
        --setenv PATH /poison:/usr/bin:/bin --ro-bind /usr /usr --ro-bind /etc /etc
    for _sx_p in /bin /sbin /lib /lib64 /lib32 /libx32; do
        if [ -L "$_sx_p" ]; then set -- "$@" --symlink "$(readlink "$_sx_p")" "$_sx_p"
        elif [ -d "$_sx_p" ]; then set -- "$@" --ro-bind "$_sx_p" "$_sx_p"; fi
    done
    set -- "$@" --proc /proc --dev /dev --tmpfs /tmp --tmpfs /home/user \
        --ro-bind "$_sx_rdir" "$_sx_rdir" --ro-bind "$_sx_wd/h" /h --bind "$_sx_wd/work" /work \
        --ro-bind "$_sx_wd/poison" /poison --bind "$_sx_wd/poisonlog" /poisonlog
    if [ "$_sx_poison" = 1 ]; then
        for _sx_t in $_cn_orc_poison_tools; do
            [ -e "/usr/bin/$_sx_t" ] || continue
            _sx_real=$(readlink -f "/usr/bin/$_sx_t" 2>/dev/null)
            case $_sx_real in
                /usr/*) set -- "$@" --ro-bind "$_sx_wd/poison/$_sx_t" "$_sx_real" ;;
                *) [ -L "/usr/bin/$_sx_t" ] || set -- "$@" --ro-bind "$_sx_wd/poison/$_sx_t" "/usr/bin/$_sx_t" ;;
            esac
        done
    fi
    set -- "$@" --remount-ro /
    timeout --kill-after=2 "$_sx_budget" env -i PATH=/usr/bin:/bin bwrap "$@" /usr/bin/bash --noprofile --norc "$_sx_script" \
        </dev/null >"$_sx_out" 2>"$_sx_err"
}

# _cn_orc_iso — probes once whether the sandbox works HERE and proves its properties by trying them.
# Sets CN_ORC_ISO (bwrap|none) and CN_ORC_ISO_WHY (why it is none).
_cn_orc_iso() {
    [ -n "$CN_ORC_ISO" ] && return 0
    CN_ORC_ISO=none; CN_ORC_ISO_WHY='bwrap or timeout is not on PATH'
    command -v bwrap >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1 || return 0
    _cn_iw=$(mktemp -d "${TMPDIR:-/tmp}/cn_orc_iso.XXXXXX") || { CN_ORC_ISO_WHY='no scratch directory'; return 0; }
    _cn_orc_mk "$_cn_iw" || { CN_ORC_ISO_WHY='cannot lay out the probe directory'; rm -rf "${_cn_iw:?}"; return 0; }
    # host facts the probe compares against (taken here, outside the sandbox)
    _cn_hostns=''
    for _cn_n in net ipc uts pid; do _cn_hostns="$_cn_hostns $_cn_n=$(readlink "/proc/self/ns/$_cn_n" 2>/dev/null)"; done
    _cn_port=$(awk 'NR>1 && $2 ~ /^0100007F:/ && $4 == "0A" { split($2, a, ":"); print a[2]; exit }' /proc/net/tcp 2>/dev/null)
    case $_cn_port in ''|*[!0-9A-Fa-f]*) _cn_port=0 ;; *) _cn_port=$(printf '%d' "0x$_cn_port" 2>/dev/null || echo 0) ;; esac
    cat > "$_cn_iw/h/probe.sh" <<PROBEEOF
p() { printf 'P:%s:%s\n' "\$1" "\$2"; }
for n in net ipc uts pid; do
    case "$_cn_hostns " in *" \$n=\$(readlink /proc/self/ns/\$n) "*) p ns_\$n bad ;; *) p ns_\$n ok ;; esac
done
if : > /cn_probe_x 2>/dev/null; then p readonly_root bad; else p readonly_root ok; fi
if grep -q '^CapEff:[[:space:]]*0*\$' /proc/self/status 2>/dev/null; then p capabilities_dropped ok; else p capabilities_dropped bad; fi
if : > /usr/cn_probe_x 2>/dev/null || : > /etc/cn_probe_x 2>/dev/null || : > "\$(dirname "\$0")/cn_probe_x" 2>/dev/null; then p write_outside_scratch bad; else p write_outside_scratch ok; fi
: > /work/cn_probe_ok 2>/dev/null && p write_scratch ok || p write_scratch bad
if [ -e /run ] || [ -e /var ] || [ -e /home/user/.. -a -e /root ] ; then p no_host_runtime_dirs bad; else p no_host_runtime_dirs ok; fi
if [ -n "\$(find /usr /etc /tmp /work /h /home -type s 2>/dev/null | head -n 1)" ]; then p no_socket_reachable bad; else p no_socket_reachable ok; fi
for t in systemd-run busctl dbus-send gdbus; do
    command -v \$t >/dev/null 2>&1 || continue
    case \$t in
      systemd-run) timeout 5 systemd-run --user --collect --quiet true >/dev/null 2>&1 ;;
      busctl) timeout 5 busctl --user list >/dev/null 2>&1 ;;
      dbus-send) timeout 5 dbus-send --session --dest=org.freedesktop.DBus --print-reply / org.freedesktop.DBus.ListNames >/dev/null 2>&1 ;;
      gdbus) timeout 5 gdbus call --session --dest org.freedesktop.DBus --object-path / --method org.freedesktop.DBus.ListNames >/dev/null 2>&1 ;;
    esac && p host_service_tool_\$t bad || p host_service_tool_\$t ok
done
n=\$(awk -F: 'NR>2 { gsub(/ /, "", \$1); if (\$1 != "lo") n++ } END { print n + 0 }' /proc/net/dev)
[ "\$n" -eq 0 ] && p no_nonloopback_interface ok || p no_nonloopback_interface bad
if [ $_cn_port -gt 0 ]; then
    if (exec 3<>/dev/tcp/127.0.0.1/$_cn_port) 2>/dev/null; then p host_loopback_unreachable bad; else p host_loopback_unreachable ok; fi
fi
p done ok
PROBEEOF
    : > "$_cn_iw/probe.out"
    _cn_orc_sbx "$_cn_iw" 0 "$_cn_iw/h" 30 "$_cn_iw/o/probe.out" "$_cn_iw/o/probe.err" /h/probe.sh
    _cn_prc=$?
    # second sandbox, poison ON: an absolute path to a poisoned tool must reach the stub (rc 97), PATH too
    cat > "$_cn_iw/h/probe2.sh" <<'PROBEEOF'
p() { printf 'P:%s:%s\n' "$1" "$2"; }
for t in git curl ssh; do
    if [ -e "/usr/bin/$t" ]; then "/usr/bin/$t" --version >/dev/null 2>&1; [ $? -eq 97 ] && p poison_abs_$t ok || p poison_abs_$t bad; fi
done
git --version >/dev/null 2>&1; [ $? -eq 97 ] && p poison_path_git ok || p poison_path_git bad
p done ok
PROBEEOF
    _cn_orc_sbx "$_cn_iw" 1 "$_cn_iw/h" 30 "$_cn_iw/o/probe2.out" "$_cn_iw/o/probe2.err" /h/probe2.sh
    _cn_prc2=$?
    _cn_pbad=$(cat "$_cn_iw/o/probe.out" "$_cn_iw/o/probe2.out" 2>/dev/null | grep -c ':bad$')
    _cn_pdone=$(cat "$_cn_iw/o/probe.out" "$_cn_iw/o/probe2.out" 2>/dev/null | grep -c '^P:done:ok$')
    _cn_pn=$(cat "$_cn_iw/o/probe.out" 2>/dev/null | grep -c '^P:ns_net:ok$')
    if [ "$_cn_prc" -eq 0 ] && [ "$_cn_prc2" -eq 0 ] && [ "$_cn_pbad" -eq 0 ] && [ "$_cn_pdone" -eq 2 ] && [ "$_cn_pn" -eq 1 ]; then
        CN_ORC_ISO=bwrap; CN_ORC_ISO_WHY=''
    else
        CN_ORC_ISO_WHY="the isolation probe did not hold: rc=$_cn_prc/$_cn_prc2 bad=$_cn_pbad done=$_cn_pdone ($(grep -h ':bad$' "$_cn_iw/o/probe.out" "$_cn_iw/o/probe2.out" 2>/dev/null | tr '\n' ' '))"
    fi
    rm -rf "${_cn_iw:?}"
    return 0
}

# _cn_orc_script <wdir> <n> <reader> <seam> <drivetext> — writes h/drive.<n>.sh (+ h/drivetext.<n>): the sandboxed bash script.
_cn_orc_script() {
    printf '%s\n' "$5" > "$1/h/drivetext.$2"
    {
        printf 'exec 0</dev/null\n'
        printf '. %s >/dev/null 2>&1 </dev/null\n' "$(_cn_q "$3")"
        printf '\\shopt -u expand_aliases 2>/dev/null\n'
        printf '\\unalias -a 2>/dev/null\n'
        printf 'set -o posix 2>/dev/null\n'
        printf 'unset -f %s 2>/dev/null\n' "$_cn_orc_shadows"
        printf 'set +o posix 2>/dev/null\n'
        printf 'trap - EXIT DEBUG ERR RETURN HUP INT TERM PIPE 2>/dev/null\n'
        printf 'unset BASH_XTRACEFD 2>/dev/null\n'
        printf '{ set +x +v; } 2>/dev/null\n'
        printf "PS4='+ '\n"
        printf 'case $(declare -F %s 2>/dev/null) in ?*) ;; *) exit 97 ;; esac\n' "$(_cn_q "$4")"
        printf "printf 'CN-BEGIN\\\\n'; printf 'CN-BEGIN\\\\n' >&2\n"
        printf '. /h/drivetext.%s\n' "$2"
        printf 'exit 0\n'
    } > "$1/h/drive.$2.sh"
}

# _cn_orc_once <wdir> <reader> <seam> <n> — runs ONE drive (text in h/drivetext.<n> is written by the caller via
# _cn_orc_script). Sets CN_ORC_STATE to OK | NOSEAM | TIMEOUT | POISON and writes <wdir>/trans.<n>: the seam's
# own call-phase lines (stdout after CN-BEGIN, stderr minus bash diagnostics and xtrace).
_cn_orc_once() {
    _cn_od=$1; _cn_orr=$2; _cn_on=$4
    rm -f "$_cn_od/o/out.$_cn_on" "$_cn_od/o/err.$_cn_on" "$_cn_od/trans.$_cn_on" "$_cn_od/poisonlog/hit"
    # every drive starts from an EMPTY scratch dir (no state leaks between drives or repetitions)
    find "${_cn_od:?}/work" -mindepth 1 -delete 2>/dev/null
    _cn_orc_sbx "$_cn_od" 1 "$(dirname "$_cn_orr")" "$_cn_orc_budget" "$_cn_od/o/out.$_cn_on" "$_cn_od/o/err.$_cn_on" "/h/drive.$_cn_on.sh"
    _cn_oc=$?
    CN_ORC_STATE=OK
    if [ "$_cn_oc" -eq 124 ] || [ "$_cn_oc" -eq 137 ]; then CN_ORC_STATE=TIMEOUT
    elif ! grep -q -x 'CN-BEGIN' "$_cn_od/o/out.$_cn_on" 2>/dev/null; then CN_ORC_STATE=NOSEAM
    elif [ -s "$_cn_od/poisonlog/hit" ] || grep -q 'CN-POISON-HIT' "$_cn_od/o/err.$_cn_on" "$_cn_od/o/out.$_cn_on" 2>/dev/null; then CN_ORC_STATE=POISON
    fi
    { awk 'b { print } !b && $0 == "CN-BEGIN" { b = 1 }' "$_cn_od/o/out.$_cn_on" 2>/dev/null | grep -v '^+'
      awk 'b { print } !b && $0 == "CN-BEGIN" { b = 1 }' "$_cn_od/o/err.$_cn_on" 2>/dev/null | grep -v -E '^\+|^[^ ]+: line [0-9]+: |command not found$|numeric argument required$'
    } > "$_cn_od/trans.$_cn_on"
    return 0
}

# _cn_orc_count <flags> <query> <file> — matching lines of <file> (selection flags removed); sets CN_ORC_COUNT, returns 2 on a grep error.
_cn_orc_count() {
    _cn_oc_fl=''
    for _cn_ow2 in $1; do
        case $_cn_ow2 in -R|-r|--include=*|--exclude=*|--exclude-dir=*|--include-dir=*) ;; *) _cn_oc_fl="$_cn_oc_fl $_cn_ow2" ;; esac
    done
    # shellcheck disable=SC2086
    CN_ORC_COUNT=$(grep $_cn_oc_fl -c -e "$2" "$3" 2>/dev/null)
    _cn_ocr=$?
    if [ "$_cn_ocr" -ge 2 ]; then CN_ORC_COUNT=0; return 2; fi
    return 0
}

# _cn_orc_run <flags> <query> <reader> <seam> <wdir> <drive...> — all drives, CN_ORC_REPS times, stop at the first
# drive that does not run cleanly. Sets CN_ORC_STATE (OK|NOSEAM|TIMEOUT|POISON|NONDET|GREP), CN_ORC_TOTAL
# (matching lines over the drives of the first repetition), CN_ORC_NDRIVES.
_cn_orc_run() {
    _cn_rf=$1; _cn_rq=$2; _cn_rr=$3; _cn_rs=$4; _cn_rw=$5; shift 5
    _cn_orc_iso
    CN_ORC_NDRIVES=0; CN_ORC_TOTAL=0; CN_ORC_STATE=OK
    _cn_orc_mk "$_cn_rw" || { CN_ORC_STATE=NOSEAM; return 0; }
    [ "$#" -gt 0 ] || set -- "$_cn_rs x"
    CN_ORC_NDRIVES=$#
    _cn_rsig=''
    _cn_rep=1
    while [ "$_cn_rep" -le "$_cn_orc_reps" ]; do
        _cn_rn=0; _cn_rsig_now=''; _cn_rtot=0
        for _cn_rd in "$@"; do
            _cn_rn=$((_cn_rn + 1))
            _cn_orc_script "$_cn_rw" "$_cn_rn" "$_cn_rr" "$_cn_rs" "$_cn_rd"
            _cn_orc_once "$_cn_rw" "$_cn_rr" "$_cn_rs" "$_cn_rn"
            if [ "$CN_ORC_STATE" != OK ]; then return 0; fi
            _cn_orc_count "$_cn_rf" "$_cn_rq" "$_cn_rw/trans.$_cn_rn" || { CN_ORC_STATE=GREP; return 0; }
            _cn_rtot=$((_cn_rtot + CN_ORC_COUNT))
            if [ "$CN_ORC_COUNT" -gt 0 ]; then _cn_rsig_now="${_cn_rsig_now}1"; else _cn_rsig_now="${_cn_rsig_now}0"; fi
        done
        if [ "$_cn_rep" -eq 1 ]; then _cn_rsig=$_cn_rsig_now; CN_ORC_TOTAL=$_cn_rtot
        elif [ "$_cn_rsig_now" != "$_cn_rsig" ]; then CN_ORC_STATE=NONDET; return 0; fi
        _cn_rep=$((_cn_rep + 1))
    done
    return 0
}

# _cn_orc_controls <flags> <seam> <query> <pos> — proves the oracle can see (positive on stdout and stderr), can
# not see (negative), ignores source-time output (stdout and stderr), ignores bash diagnostics and xtrace, reports
# an absent seam, and is not fooled by a reader that shadows the shell's commands. Sets CN_ORC_CTRL to OK or the
# first failed control. Memoised per (flags, seam, query, pos, budget) within a process.
CN_ORC_CTRL_KEY=''
_cn_orc_controls() {
    _cn_ck="$1|$2|$3|$4|$_cn_orc_budget|$_cn_orc_reps"
    [ "$_cn_ck" = "$CN_ORC_CTRL_KEY" ] && return 0
    CN_ORC_CTRL=OK
    case $4 in ''|*[!A-Za-z0-9_.:-]*) CN_ORC_CTRL="the positive token [$4] has characters outside [A-Za-z0-9_.:-]"; return 0 ;; esac
    _cn_cw=$(mktemp -d "${TMPDIR:-/tmp}/cn_orc_ctl.XXXXXX") || { CN_ORC_CTRL="no scratch directory"; return 0; }
    _cn_cs=$2; _cn_cq=$3; _cn_cp=$4
    mkdir -p "$_cn_cw/r"
    printf '%s() { printf "%%s\\n" "%s"; }\n' "$_cn_cs" "$_cn_cp" > "$_cn_cw/r/pos_out.sh"
    printf '%s() { printf "%%s\\n" "%s" >&2; }\n' "$_cn_cs" "$_cn_cp" > "$_cn_cw/r/pos_err.sh"
    printf '%s() { printf "%%s\\n" "unrelated_zz_value"; }\n' "$_cn_cs" > "$_cn_cw/r/neg.sh"
    printf 'echo "%s"\n%s() { :; }\n' "$_cn_cp" "$_cn_cs" > "$_cn_cw/r/srcphase.sh"
    printf 'echo "%s" >&2\n%s() { :; }\n' "$_cn_cp" "$_cn_cs" > "$_cn_cw/r/srcerr.sh"
    printf 'other_fn() { :; }\n' > "$_cn_cw/r/noseam.sh"
    printf '%s() { return %s; }\n' "$_cn_cs" "$_cn_cp" > "$_cn_cw/r/diag_return.sh"
    printf '%s() { %s; }\n' "$_cn_cs" "$_cn_cp" > "$_cn_cw/r/diag_cnf.sh"
    printf 'set -x\n%s() { [ "$1" = "%s" ]; }\n' "$_cn_cs" "$_cn_cp" > "$_cn_cw/r/xtrace.sh"
    printf 'type() { echo function; }\ndeclare() { echo "%s"; }\ncommand_not_found_handle() { echo "%s"; return 127; }\n' "$_cn_cs" "$_cn_cp" > "$_cn_cw/r/shadow.sh"
    _cn_save_reps=$_cn_orc_reps; _cn_orc_reps=1
    for _cn_c in pos_out pos_err neg srcphase srcerr noseam diag_return diag_cnf xtrace shadow; do
        mkdir -p "$_cn_cw/w.$_cn_c"
        _cn_orc_run "$1" "$_cn_cq" "$_cn_cw/r/$_cn_c.sh" "$_cn_cs" "$_cn_cw/w.$_cn_c"
        _cn_cst=$CN_ORC_STATE; _cn_cnt=${CN_ORC_TOTAL:-0}
        case $_cn_c in
            pos_out|pos_err) { [ "$_cn_cst" = OK ] && [ "$_cn_cnt" -ge 1 ]; } || CN_ORC_CTRL="positive control $_cn_c did not emit (state=$_cn_cst count=$_cn_cnt)" ;;
            neg|srcphase|srcerr|diag_return|diag_cnf|xtrace) { [ "$_cn_cst" = OK ] && [ "$_cn_cnt" -eq 0 ]; } || CN_ORC_CTRL="negative control $_cn_c was seen as emitting (state=$_cn_cst count=$_cn_cnt)" ;;
            noseam|shadow) [ "$_cn_cst" = NOSEAM ] || CN_ORC_CTRL="an absent seam was not reported NOSEAM in control $_cn_c (state=$_cn_cst)" ;;
        esac
        [ "$CN_ORC_CTRL" = OK ] || break
    done
    _cn_orc_reps=$_cn_save_reps
    rm -rf "${_cn_cw:?}"
    CN_ORC_CTRL_KEY=$_cn_ck
    return 0
}

# cn_certified_emission <seam> <flags> <needle> <query> <pos-token> <reader> [<drive>...]
cn_certified_emission() {
    _cn_es=$1; _cn_ef=$2; _cn_en=$3; _cn_eq=$4; _cn_ep=$5; _cn_er=$6
    shift 6
    CN_RESULT=''; CN_DETAIL=''; CN_COUNT=0; CN_ORACLE_RESULT=BLIND; CN_LEXICAL_RESULT=''
    if [ -z "$_cn_es" ] || ! _cn_scope_ok "$_cn_es"; then
        CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="invalid seam name"; return 3
    fi
    if ! cn_needle_covers "$_cn_eq" "$_cn_en"; then
        CN_RESULT=NEEDLE_CLASS_MISMATCH
        CN_DETAIL="needle class [$CN_NEEDLE_CLASS] does not cover query class [$CN_QUERY_CLASS] (missing: $CN_MISSING_CLASS); a needle that does not exercise the query's load-bearing features certifies nothing"
        return 4
    fi
    if [ ! -f "$_cn_er" ] || [ ! -r "$_cn_er" ]; then
        CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the reader is not a readable regular file: $_cn_er"; return 3
    fi
    case $_cn_er in /*) ;; *) _cn_er=$PWD/$_cn_er ;; esac
    # the positive-control token must match the query and a fixed negative token must not
    _cn_ptf=$(mktemp "${TMPDIR:-/tmp}/cn_orc_tok.XXXXXX") || { CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="no scratch file"; return 3; }
    printf '%s\n' "$_cn_ep" > "$_cn_ptf"
    _cn_orc_count "$_cn_ef" "$_cn_eq" "$_cn_ptf"; _cn_pc=$?; _cn_pn=$CN_ORC_COUNT
    printf '%s\n' 'unrelated_zz_value' > "$_cn_ptf"
    _cn_orc_count "$_cn_ef" "$_cn_eq" "$_cn_ptf"; _cn_nc=$?; _cn_nn=$CN_ORC_COUNT
    rm -f "${_cn_ptf:?}"
    if [ "$_cn_pc" -ne 0 ] || [ "$_cn_nc" -ne 0 ] || [ "${_cn_pn:-0}" -lt 1 ] || [ "${_cn_nn:-0}" -ne 0 ]; then
        CN_RESULT=INSTRUMENT_BLIND
        CN_DETAIL="the positive-control token [$_cn_ep] does not match the query (or the query matches the negative token): the oracle cannot be certified for this query"
        return 3
    fi
    if ! bash -n "$_cn_er" 2>/dev/null; then
        CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the reader does not parse as bash (bash -n failed): nothing can be run"; return 3
    fi
    # lexical pre-filter (never decides PASS)
    cn_certified_absence_noncarrier_scoped "$_cn_es" "$_cn_ef" "$_cn_en" "$_cn_eq" "$_cn_er"
    CN_LEXICAL_RESULT=$CN_RESULT
    _cn_orc_iso
    if [ "$CN_ORC_ISO" != bwrap ]; then
        CN_RESULT=INSTRUMENT_BLIND
        CN_DETAIL="no isolation here (isolation=none: $CN_ORC_ISO_WHY): the reader was NOT run, because an unisolated run would give it this host's file system and network and its output could not be trusted as evidence; the emission cannot be decided"
        return 3
    fi
    _cn_orc_controls "$_cn_ef" "$_cn_es" "$_cn_eq" "$_cn_ep"
    if [ "$CN_ORC_CTRL" != OK ]; then
        CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the runtime oracle failed its own control: $CN_ORC_CTRL"; return 3
    fi
    _cn_ew=$(mktemp -d "${TMPDIR:-/tmp}/cn_orc.XXXXXX") || { CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="no scratch directory"; return 3; }
    # per-reader canary: an UNDEFINED seam name through the same path must be reported absent and print nothing
    mkdir -p "$_cn_ew/canary"
    _cn_save_reps=$_cn_orc_reps; _cn_orc_reps=1
    _cn_orc_run "$_cn_ef" "$_cn_eq" "$_cn_er" "${_cn_es}_cn_canary_undefined" "$_cn_ew/canary"
    _cn_orc_reps=$_cn_save_reps
    if [ "$CN_ORC_STATE" != NOSEAM ] || [ "${CN_ORC_TOTAL:-0}" -ne 0 ]; then
        rm -rf "${_cn_ew:?}"
        CN_ORACLE_RESULT=BLIND; CN_RESULT=INSTRUMENT_BLIND
        CN_DETAIL="the reader makes an undefined command look defined or prints the code for it (canary state=$CN_ORC_STATE count=${CN_ORC_TOTAL:-0}): a handler for unknown commands, a shadowed builtin or similar; nothing it prints can be attributed to the seam"
        return 3
    fi
    mkdir -p "$_cn_ew/run"
    _cn_orc_run "$_cn_ef" "$_cn_eq" "$_cn_er" "$_cn_es" "$_cn_ew/run" "$@"
    _cn_est=$CN_ORC_STATE; _cn_nd=${CN_ORC_NDRIVES:-0}; CN_COUNT=${CN_ORC_TOTAL:-0}
    rm -rf "${_cn_ew:?}"
    _cn_isod="isolation=$CN_ORC_ISO"
    case $_cn_est in
        NOSEAM)  CN_ORACLE_RESULT=BLIND; CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the sandboxed bash could not call $_cn_es after sourcing the reader (not defined as a function, or the reader exited while being sourced); $_cn_isod"; return 3 ;;
        TIMEOUT) CN_ORACLE_RESULT=BLIND; CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the reader or the seam exceeded the oracle time budget; $_cn_isod"; return 3 ;;
        POISON)  CN_ORACLE_RESULT=BLIND; CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the seam called a poisoned tool (network, vcs, privilege, container or host-service client): its behaviour depends on the host, so it is undecided; $_cn_isod"; return 3 ;;
        NONDET)  CN_ORACLE_RESULT=BLIND; CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="the repetitions of the same drives disagreed (a dependence on randomness or the clock): no verdict can be attributed to the seam; $_cn_isod"; return 3 ;;
        GREP)    CN_ORACLE_RESULT=BLIND; CN_RESULT=INSTRUMENT_BLIND; CN_DETAIL="grep errored on the oracle transcript (invalid query or flags)"; return 3 ;;
    esac
    if [ "$CN_COUNT" -gt 0 ]; then CN_ORACLE_RESULT=EMIT; else CN_ORACLE_RESULT=NOEMIT; fi
    case "$CN_ORACLE_RESULT/$CN_LEXICAL_RESULT" in
        EMIT/*)
            CN_RESULT=PRESENT
            CN_DETAIL="run-time: a sandboxed bash sourced the reader and called $_cn_es under $_cn_nd probe drive(s) ($_cn_orc_reps repetition(s), identical); $CN_COUNT output line(s) of the seam matched the query; source pre-filter (information only): $CN_LEXICAL_RESULT; $_cn_isod. Evidence for those drives only, not that the emission is correct end to end"
            return 0 ;;
        NOEMIT/ABSENT)
            CN_RESULT=ABSENT
            CN_DETAIL="run-time: $_cn_es printed no match under $_cn_nd probe drive(s) and the source pre-filter finds none in its body (both halves agree); $_cn_isod. Not observed emitting under those drives"
            return 0 ;;
        *)
            CN_RESULT=INSTRUMENT_BLIND
            CN_DETAIL="run time and source disagree: $_cn_es printed no match under $_cn_nd probe drive(s) while the source pre-filter says $CN_LEXICAL_RESULT (a mention that never runs, a dead branch, or an input the drives do not reach); undecided; $_cn_isod"
            return 3 ;;
    esac
}

# ---------------------------------------------------------------------------
# Verdict emission and tally
# ---------------------------------------------------------------------------

cn_reset() { CN_N_PASS=0; CN_N_FAIL=0; CN_N_BLIND=0; CN_N_SKIP=0; }

_cn_emit() { printf 'CN-VERDICT%s%s%s%s%s%s\n' "$CN_TAB" "$1" "$CN_TAB" "$2" "$CN_TAB" "$3"; }

cn_pass()  { CN_N_PASS=$((CN_N_PASS + 1));   _cn_emit "$1" PASS  "$2"; }
cn_fail()  { CN_N_FAIL=$((CN_N_FAIL + 1));   _cn_emit "$1" FAIL  "$2"; }
# A BLIND instrument is NOT a pass. It is an undecided result and it fails the
# gate: reporting "undecided" as "intact" is the exact bluff §11.4.201(6)
# forbids.
cn_blind() { CN_N_BLIND=$((CN_N_BLIND + 1)); _cn_emit "$1" BLIND "$2"; }
cn_skip()  { CN_N_SKIP=$((CN_N_SKIP + 1));   _cn_emit "$1" SKIP  "$2"; }

# cn_summary <gate-name> — rc 0 only when nothing FAILed and nothing was BLIND.
cn_summary() {
    printf 'CN-SUMMARY%s%s%sPASS=%s FAIL=%s BLIND=%s SKIP=%s\n' \
        "$CN_TAB" "$1" "$CN_TAB" "$CN_N_PASS" "$CN_N_FAIL" "$CN_N_BLIND" "$CN_N_SKIP"
    if [ "$CN_N_FAIL" -gt 0 ] || [ "$CN_N_BLIND" -gt 0 ]; then
        return 1
    fi
    return 0
}

# cn_verdict_of <file> <id> — prints the verdict recorded for exactly <id>.
#
# This is what a paired §1.1 mutation test reads, so that it can assert the
# mutation flipped its OWN named assertion rather than a neighbouring one
# (§11.4.194(6)(d)). It prints `ABSENT_ID` when the id is not in the file, and
# `AMBIGUOUS` when it appears more than once — never a silent empty string,
# which a caller would read as a clean result.
cn_verdict_of() {
    _cn_file=$1
    _cn_id=$2
    [ -f "$_cn_file" ] || { printf 'NO_FILE\n'; return 1; }
    _cn_v=$(awk -F'\t' -v id="$_cn_id" '
        $1 == "CN-VERDICT" && $2 == id { print $3; n++ }
        END { if (n > 1) print "AMBIGUOUS" }' "$_cn_file")
    case $_cn_v in
        '')          printf 'ABSENT_ID\n'; return 1 ;;
        *AMBIGUOUS*) printf 'AMBIGUOUS\n'; return 1 ;;
        *)           printf '%s\n' "$_cn_v"; return 0 ;;
    esac
}

# ---------------------------------------------------------------------------
# Self-test (§11.4.107(10)): golden-good, golden-bad, and a carrier negative
# control. A helper whose own blindness detector is untested is exactly the
# unvalidated instrument it exists to forbid.
# ---------------------------------------------------------------------------

cn_selftest() {
    _st_fail=0
    _st_dir=$(mktemp -d "${TMPDIR:-/tmp}/cn_selftest.XXXXXX") || return 2
    # shellcheck disable=SC2064
    trap "rm -rf '$_st_dir'" EXIT; trap 'exit 130' INT; trap 'exit 143' TERM

    # Fixture A — verdicts, two of three INDENTED (the measured anchor trap).
    printf '  [PASS] indented one\n  [PASS] indented two\n[PASS] flush\n' > "$_st_dir/verdicts.txt"
    # Fixture B — a real (non-comment) use plus a comment CARRIER of the token.
    printf 'package p\n\nfunc f() { RequiresEntry(c) }\n' > "$_st_dir/real_use.go"
    printf 'package p\n\n// RequiresEntry is described here but never called.\nfunc g() {}\n' > "$_st_dir/carrier.go"
    # Fixture C — holds foo and bar but no literal pipe.
    printf 'foo\nbar\n' > "$_st_dir/fb.txt"

    _st() { # _st <id> <expected> <actual> <note>
        if [ "$2" = "$3" ]; then
            printf 'SELFTEST%sok  %s%s(%s)%s%s\n' "$CN_TAB" "$1" "$CN_TAB" "$3" "$CN_TAB" "$4"
        else
            printf 'SELFTEST%sBAD %s%sexpected=%s got=%s%s%s\n' \
                "$CN_TAB" "$1" "$CN_TAB" "$2" "$3" "$CN_TAB" "$4"
            _st_fail=$((_st_fail + 1))
        fi
    }

    # GG-1 golden-good: a present token must report PRESENT, never ABSENT.
    cn_certified_absence '-E' '\[PASS\] flush' '\[PASS\]' "$_st_dir/verdicts.txt"
    _st GG-1-present PRESENT "$CN_RESULT" 'present token reports PRESENT'

    # GG-2 golden-good: a genuinely absent token, needle visible -> ABSENT.
    cn_certified_absence '-E' '\[PASS\]' '\[NOSUCHVERDICT\]' "$_st_dir/verdicts.txt"
    _st GG-2-certified-absent ABSENT "$CN_RESULT" 'real absence is CERTIFIED, not guessed'

    # GB-1 golden-bad: THE measured anchor trap. `^\[PASS\]` misses the two
    # indented verdicts; a class-matched (anchor+class+escape) needle that is
    # genuinely present-but-indented also returns 0, so the helper MUST say
    # INSTRUMENT_BLIND. Reporting ABSENT here is the whole failure mode.
    # The needle names text that IS in the file ("[PASS] indented one") and is
    # anchored EXACTLY as the query is. Because the line is indented, the needle
    # returns 0 -- which is the anchor being exposed, not the file being clean.
    cn_certified_absence '-E' '^\[PASS\] indented one' '^\[PASS\] indented two' \
        "$_st_dir/verdicts.txt"
    _st GB-1-anchor-trap INSTRUMENT_BLIND "$CN_RESULT" 'anchored query over indented lines is BLIND, not clean'

    # GB-2 golden-bad: a bare-LITERAL needle may not certify an ALTERNATION
    # query — §11.4.201(7)(b), the clause a naive needle silently violates.
    cn_certified_absence '-E' 'foo' 'zzz|qqq' "$_st_dir/fb.txt"
    _st GB-2-class-mismatch NEEDLE_CLASS_MISMATCH "$CN_RESULT" 'literal needle refused for an alternation query'

    # GB-3 golden-bad: an unreadable target is blindness, never absence.
    cn_certified_absence '-E' 'foo' 'zzz' "$_st_dir/does_not_exist.txt"
    _st GB-3-missing-target INSTRUMENT_BLIND "$CN_RESULT" 'unreadable target is BLIND, not clean'

    # NEG-1 negative control (false-positive guard): a REAL use must still be
    # found once comment carriers are excluded. A carrier filter that hides
    # genuine uses would make every gate refuse healthy work (§11.4.201(1)).
    cn_certified_absence_noncarrier '-E' 'package' 'RequiresEntry' "$_st_dir/real_use.go"
    _st NEG-1-real-use-survives PRESENT "$CN_RESULT" 'genuine use survives the carrier filter'

    # NEG-2 carrier: the same token in a comment only must NOT count as a use.
    cn_certified_absence_noncarrier '-E' 'package' 'RequiresEntry' "$_st_dir/carrier.go"
    _st NEG-2-carrier-excluded ABSENT "$CN_RESULT" 'comment-only mention is a CARRIER, not a use'

    # NEG-3: the plain (carrier-blind) count DOES see it — proving NEG-2 was the
    # filter working, not the file being empty.
    cn_count '-E' 'RequiresEntry' "$_st_dir/carrier.go"
    if [ "$CN_COUNT" -ge 1 ]; then _st NEG-3-carrier-visible-unfiltered 1 1 'carrier is visible to an unfiltered scan'
    else _st NEG-3-carrier-visible-unfiltered 1 0 'carrier is visible to an unfiltered scan'; fi

    # CLS-1..3: the classifier itself, including the ERE literal-pipe fact.
    _st CLS-1-escaped-pipe-not-alternation 'escape' "$(cn_pattern_class 'foo\|bar')" 'ERE \| is a LITERAL pipe, not alternation'
    _st CLS-2-bare-pipe-is-alternation 'alternation' "$(cn_pattern_class 'foo|bar')" 'bare | is alternation'
    _st CLS-3-anchor-class-escape 'anchor class escape' "$(cn_pattern_class '^\[PASS\]')" 'anchor+class+escape detected'

    # VER-1/2: cn_verdict_of must read a NAMED assertion and must never return a
    # silent empty string for an id it did not find.
    cn_reset
    { cn_pass ALPHA 'a'; cn_fail BETA 'b'; } > "$_st_dir/verdicts.out"
    _st VER-1-named-read FAIL "$(cn_verdict_of "$_st_dir/verdicts.out" BETA)" 'reads the named assertion'
    _st VER-2-unknown-id ABSENT_ID "$(cn_verdict_of "$_st_dir/verdicts.out" NOSUCH)" 'unknown id is ABSENT_ID, not empty'

    # CAR-*: the carrier class, enumerated by PROPERTY (decision table above).
    # Each fixture holds the token T = RealTok in exactly one shape.
    _car() { # _car <id> <expected PRESENT|ABSENT> <sh|go: also the file extension> <file-content-printf-arg> <note>
        printf '%b' "$4" > "$_st_dir/car_fix.$3"
        cn_certified_absence_noncarrier '-E' 'Anchor' 'RealTok' "$_st_dir/car_fix.$3"
        _st "$1" "$2" "$CN_RESULT" "$5"
    }
    _car CAR-sh-code PRESENT sh 'Anchor\nRealTok\n' 'plain code line counts'
    _car CAR-sh-wholeline ABSENT sh 'Anchor\n# RealTok\n' 'whole-line # comment is a carrier'
    _car CAR-sh-indented-comment ABSENT sh 'Anchor\n    # RealTok\n' 'indented comment is a carrier'
    _car CAR-sh-trailing ABSENT sh 'Anchor\nfoo # RealTok\n' 'TRAILING comment on real code is a carrier'
    _car CAR-sh-trailing-keeps-code PRESENT sh 'Anchor\nRealTok # note\n' 'code before a trailing comment still counts'
    _car CAR-sh-hash-in-dq PRESENT sh 'Anchor\necho "# RealTok"\n' '# inside double quotes is data, not a comment'
    _car CAR-sh-hash-in-sq PRESENT sh "Anchor\\necho '# RealTok'\\n" '# inside single quotes is data, not a comment'
    _car CAR-sh-hash-nonword PRESENT sh 'Anchor\necho ${#x} RealTok\n' '${#x} is not a comment start'
    _car CAR-sh-colon-heredoc ABSENT sh "Anchor\\n: <<'DOC'\\nRealTok\\nDOC\\n" 'body of a : <<DOC doc block is a carrier'
    _car CAR-sh-cat-heredoc PRESENT sh 'Anchor\ncat <<EOF\nRealTok\nEOF\n' 'body of a cat <<EOF is emitted data (code)'
    _car CAR-sh-after-heredoc PRESENT sh "Anchor\\n: <<'DOC'\\nx\\nDOC\\nRealTok\\n" 'code after a doc block counts again'
    _car CAR-sh-case-star-arm PRESENT sh 'Anchor\ncase $x in\n  *) echo RealTok ;;\nesac\n' 'a *) case arm is code, not a comment'
    _car CAR-sh-case-star-arm-flush PRESENT sh 'Anchor\ncase $x in\n*) RealTok ;;\nesac\n' 'flush-left *) arm is code'
    _car CAR-sh-sq-holds-dq ABSENT sh "Anchor\\necho '\"' # RealTok\\n" 'a " inside single quotes does not open a double-quoted span; the trailing comment is still a carrier'
    _car CAR-sh-multiline-dq PRESENT sh 'Anchor\necho "a\n# RealTok"\n' 'a # at line start INSIDE a multi-line double-quoted string is data'
    _car CAR-go-rawstring-slashes PRESENT go 'Anchor\ns := `\n// RealTok\n`\n' '// on a raw-string body line is data, not a comment'
    _car CAR-go-code PRESENT go 'Anchor\nx := RealTok(c)\n' 'plain Go code counts'
    _car CAR-go-wholeline ABSENT go 'Anchor\n// RealTok\n' 'whole-line // is a carrier'
    _car CAR-go-trailing ABSENT go 'Anchor\nfoo() // RealTok\n' 'trailing // is a carrier'
    _car CAR-go-block-oneline ABSENT go 'Anchor\n/* RealTok */\n' 'one-line block comment is a carrier'
    _car CAR-go-block-body ABSENT go 'Anchor\n/*\n RealTok\n*/\n' 'unprefixed block-comment body is a carrier'
    _car CAR-go-block-then-code PRESENT go 'Anchor\n/* c */ RealTok(c)\n' 'code after a block comment counts'
    _car CAR-go-deref PRESENT go 'Anchor\n*p = RealTok(c)\n' 'a *-prefixed deref line is code'
    _car CAR-go-string PRESENT go 'Anchor\ns := "// RealTok"\n' '// inside a string literal is data'
    _car CAR-go-rawstring PRESENT go 'Anchor\ns := `\nRealTok\n`\n' 'raw string body is data'

    # SCOPE-*: seam identity (the scope ARGUMENT) is part of the instrument.
    _scp() { # _scp <id> <expected> <file-content> <note>
        printf '%b' "$3" > "$_st_dir/scp_fix"
        cn_certified_absence_noncarrier_scoped seam '-E' 'seam(\(|[[:space:]]|$)' 'RealTok|RealTok2' "$_st_dir/scp_fix"
        _st "$1" "$2" "$CN_RESULT" "$4"
    }
    _scp SCOPE-in-body PRESENT 'seam() {\n  echo RealTok\n}\n' 'emitter inside the seam body is found'
    _scp SCOPE-sibling-only ABSENT 'seam() { :; }\nother() {\n  echo RealTok\n}\n' 'emitter only in a sibling function is NOT the seam'
    _scp SCOPE-seam-absent INSTRUMENT_BLIND 'other() {\n  echo RealTok\n}\n' 'absent seam is BLIND, never a certified absence'
    _scp SCOPE-brace-next-line PRESENT 'seam()\n{\n  echo RealTok\n}\n' 'brace on the next line'
    _scp SCOPE-nested-braces ABSENT 'seam() {\n  x=${y}\n  if a; then { :; }; fi\n}\nother() { echo RealTok; }\n' 'nested braces do not leak past the seam end'

    printf 'SELFTEST-SUMMARY%sbad=%s\n' "$CN_TAB" "$_st_fail"
    [ "$_st_fail" -eq 0 ] || return 1
    return 0
}

case ${1:-} in
    --selftest) cn_selftest; exit $? ;;
esac
