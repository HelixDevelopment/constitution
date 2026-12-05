#!/usr/bin/env bash
# scripts/lib/critical_blocker_gate.sh — the §11.4.271 waiver mechanism:
# the ONE strict allow-with-tracked-debt path, sourceable AND runnable.
#
# ── Purpose ──────────────────────────────────────────────────────────────────
# §11.4.271 says a waiver is the ONLY way a normally-blocking condition may be
# passed over while the defect stays unfixed, so the waiver itself must be
# strict, tracked and expiring. Three conditions, ALL required, each refused on
# its own (the anchor's clauses B, C, D):
#
#   (B) AUTHORISER — must RESOLVE to an identity in the declared authoriser
#       roster. Free text ("looks fine"), a blank field, or an unknown name is
#       refused. The authoriser must also NOT be the producer of the change
#       being waived (§11.4.240 producer≠verifier: a producer cannot waive
#       their own gate).
#   (C) EXPIRY — must be present, parseable, and NOT elapsed. An absent expiry
#       is NOT "valid forever"; it is refused. This is the downgrade-by-omission
#       pattern §11.4.146(D3) refuses for a missing fingerprint, applied to the
#       expiry field: an omitted field that would otherwise read as the most
#       permissive value is refused rather than interpreted.
#   (D) TRACKED ITEM — must name the debt by a stable id (§11.4.54 `<KEY>-NNN`).
#       A waiver naming none is refused, because a waiver is the one ALLOW that
#       leaves the defect unfixed, so it is the one path on which the owed work
#       must stay traceable.
#
# Both directions are failures here, not just one (§11.4.201(1)):
#
#   * a waiver that should be REFUSED but passes is a PASS-bluff — a bypass
#     wearing a waiver's clothes;
#   * a waiver that should be ACCEPTED but is refused is a FAIL-bluff — a gate
#     that refuses every waiver has replaced a bypass with a deadlock and is
#     equally broken.
#
# So every arm is proven in BOTH directions by the paired mutation test
# (scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh), and a
# genuinely valid waiver is proven ACCEPTED.
#
# ── Usage ────────────────────────────────────────────────────────────────────
# Standalone (a validator / a seam):
#   critical_blocker_gate.sh [--config <file>] [--at <iso8601>]
#                            [--waiver <id>] [--require-register]
#                            [--require-tracked-store] [--json]
#   critical_blocker_gate.sh --print-example-config
#   critical_blocker_gate.sh --selftest
#
#   --config <file>            consumer binding (else $CRITICAL_BLOCKER_CONFIG).
#   --at <iso8601>             evaluate expiry against this instant instead of
#                              the wall clock. Test/determinism seam; it is
#                              recorded in the output so a reader can see which
#                              instant decided the verdict.
#   --waiver <id>              validate ONLY this waiver (default: every waiver
#                              in the register).
#   --require-register         a missing register is a FAIL, not a SKIP. A
#                              release seam passes this: "I never bound a
#                              register" must not read as "nothing to check".
#   --require-tracked-store    the tracked-item store must be bound AND resolve
#                              the id. Without it, a bound store is consulted
#                              when present and an unbound store reports
#                              `tracked-item-resolution=unverified`.
#   --json                     emit one JSON object per wafer judged.
#
# Sourced (a gate or a status writer reuses the SAME classifier):
#   . scripts/lib/critical_blocker_gate.sh
#   cbg_init <config-file>            # parses the binding; 0 ok / 2 config error
#   cbg_list_waivers                  # echoes waiver ids, one per line
#   cbg_validate_waiver <id>          # stdout "VALID" | "REFUSED <code>"
#                                     #   stderr the evidence lines
#                                     #   return 0 valid / 1 refused / 2 blind
#
# ── Inputs ───────────────────────────────────────────────────────────────────
# A consumer-owned key=value binding file (§11.4.28 / §11.4.35 — DATA, never
# engine code). Every key optional; a missing key means that artefact is
# UNBOUND and is reported as such, never guessed:
#
#   waiver_register      = <path>   # TSV, header: waiver_id gate authoriser
#                                   #   expiry tracked_item producer reason
#   authoriser_roster    = <path>   # TSV, header: authoriser_id name role
#   tracked_items        = <path>   # TSV, header: item_id type status  (optional)
#   tracked_item_pattern = <ERE>    # stable-id shape;
#                                   #   default ^[A-Z][A-Z0-9]*-[0-9]{3,}$
#
# Relative paths resolve against the binding file's own directory. Every file's
# header row is validated against the exact expected field list — a file in a
# different shape is a CONFIG ERROR (exit 2), never silently misparsed into
# "no rows", because "I read the wrong format and saw nothing" and "the file is
# empty" must not be the same observation (§11.4.201(6) FALSE-NULL).
#
# ── Outputs ──────────────────────────────────────────────────────────────────
# stdout: one `WAIVER: <id> <VALID|REFUSED> <code>` line per waiver judged, the
# resolved-evidence lines, a control-needle line for every ABSENT conclusion
# (§11.4.273), and a single machine-readable `VERDICT: <PASS|FAIL|SKIP|ERROR>`
# line LAST. Evidence also flows on stderr for callers that capture stdout.
#
# ── Side-effects ─────────────────────────────────────────────────────────────
# None. Read-only: no network, no writes to any governed file, no commit, no
# device. `--selftest` writes only inside one mktemp directory it removes.
#
# ── Dependencies ─────────────────────────────────────────────────────────────
# bash >= 4 (arrays, `[[`), awk, sed, date, mktemp. `bash -n` clean. No jq, no
# python, no network.
#
# ── Exit codes ───────────────────────────────────────────────────────────────
#   0 — PASS: every waiver in scope is VALID (or the register is bound, its
#       header is right, and it holds zero waivers — an empty register is a
#       real measurement, reported with its control needle).
#   1 — FAIL: at least one waiver is REFUSED, or `--require-register` was
#       passed and no register is bound.
#   2 — CONFIG ERROR / BLIND: the binding file, register, roster or store is
#       unreadable, its header does not match the expected field list, a
#       control needle could not see a value known to be present, or an
#       argument is invalid. Never a softer verdict: an instrument that cannot
#       see says so (§11.4.201(6)).
#   4 — SKIP: honest, nothing to enforce — no binding file, or the binding
#       names no waiver_register and `--require-register` was not passed.
#
# ── Cross-references ─────────────────────────────────────────────────────────
#   §11.4.271 (the mandate: clauses B/C/D), §11.4.240 (producer≠verifier — the
#   authoriser exclusion), §11.4.146(D3) (an absent field is refused, never
#   read as the permissive default), §11.4.201(1)/(5)/(6) (false-positive
#   refusal is a FAIL-bluff; print resolved evidence; a census that cannot run
#   is BLIND, never a clean zero), §11.4.273 (control needle — a null is not
#   evidence until a needle proves the instrument can see), §11.4.54 (`<KEY>-
#   NNN` stable ids), §11.4.21 (a lapsed waiver returns its block), §11.4.197
#   (the tracked item's completion obligation), §11.4.261 (an unresolved waiver
#   is a standing-audit finding), §11.4.28/§11.4.35 (engine vs consumer DATA),
#   §11.4.34 (the waiver register is project-local, never in the hub canon),
#   §1.1 (paired mutation:
#   scripts/gates/cm_waiver_rostered_expiry_tracked_mutation_test.sh runs
#   `--selftest` and asserts each arm in both directions).
#
# Classification: universal (§11.4.17) — no project literal; the consumer binds
# every path as DATA.

set -uo pipefail

CBG_TOKEN="CM-WAIVER-ROSTERED-EXPIRY-TRACKED"

# ─────────────────────────────────────────────────────────────────────────────
# Small readers. Every one of these is the SAME extractor used for both the
# real lookup and the control needle, so the needle exercises the real path and
# not a sibling of it (§11.4.273 clause (7)(b): the needle must share the
# certified query's load-bearing features).
# ─────────────────────────────────────────────────────────────────────────────

# Evidence goes to STDERR so a caller can capture the one-word verdict on
# stdout without its evidence mixed in (§11.4.201(5): a refusal still prints
# what it resolved, it just does not pollute the machine-readable channel).
_cbg_ev() { printf '%s\n' "$*" >&2; }

# cbg_rows <file> — data rows only: comments and blank lines dropped.
cbg_rows() {
    awk '!/^[[:space:]]*#/ && NF > 0 { print }' "$1"
}

# cbg_header <file> — the first data row (the header), or empty.
cbg_header() { cbg_rows "$1" | sed -n '1p'; }

# cbg_body <file> — data rows after the header.
cbg_body() { cbg_rows "$1" | sed -n '2,$p'; }

# cbg_col <file> <id> <col> — column <col> (1-based) of the row whose FIRST
# column is exactly <id>. Empty when no row matches. The extractor the needle
# certifies.
cbg_col() {
    cbg_body "$1" | awk -F'\t' -v id="$2" -v c="$3" '$1 == id { print $c; exit }'
}

# cbg_row_count <file> — number of DATA rows (header excluded).
cbg_row_count() { cbg_body "$1" | awk 'NF > 0 { n++ } END { print n + 0 }'; }

# cbg_needle <file> <what> — §11.4.273 control needle. Returns 0 when the
# extractor can see a value KNOWN to be present (the first data row's first
# column), 2 when it cannot. A file holding only a header has nothing to
# certify and says so explicitly rather than pretending the needle passed.
cbg_needle() {
    local file="$1" what="$2" want got
    want="$(cbg_body "$file" | sed -n '1p' | cut -f1)"
    if [ -z "$want" ]; then
        _cbg_ev "NEEDLE ${what}: header-only file, no data row to certify — emptiness is the measurement, not a blind instrument"
        return 0
    fi
    got="$(cbg_col "$file" "$want" 1)"
    if [ "$got" = "$want" ]; then
        _cbg_ev "NEEDLE ${what}: control needle '${want}' found through the same extractor — a null from this path is evidence"
        return 0
    fi
    _cbg_ev "NEEDLE ${what}: control needle '${want}' NOT found through the extractor — INSTRUMENT BLIND, no conclusion drawn"
    return 2
}

# ─────────────────────────────────────────────────────────────────────────────
# Binding.
# ─────────────────────────────────────────────────────────────────────────────

# CBG_CONFIG is part of the SOURCED API surface (a caller reads the binding
# it parsed); it is not dead, it is public.
# shellcheck disable=SC2034
CBG_CONFIG=""
CBG_REGISTER=""
CBG_ROSTER=""
CBG_ITEMS=""
CBG_ITEM_PATTERN='^[A-Z][A-Z0-9]*-[0-9]{3,}$'
CBG_AT=""

# cbg_kv <file> <key> — value of `key = value`, trimmed; empty when absent.
cbg_kv() {
    local line
    line="$(grep -E "^[[:space:]]*$2[[:space:]]*=" "$1" 2>/dev/null | sed -n '1p')" || true
    [ -n "$line" ] || return 0
    printf '%s' "${line#*=}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

# cbg_resolve <base-dir> <value> — relative values resolve against the binding.
cbg_resolve() {
    [ -n "$2" ] || return 0
    case "$2" in
        /*) printf '%s' "$2" ;;
        *)  printf '%s/%s' "$1" "$2" ;;
    esac
}

# cbg_check_header <file> <expected-field...> — exact structural match of the
# first `n` header fields. A mismatch is a CONFIG ERROR: reading a file in an
# unknown shape and finding no rows in the expected columns is the FALSE-NULL
# this refuses.
cbg_check_header() {
    local file="$1"; shift
    local -a expected=("$@")
    local n=${#expected[@]} i header field
    header="$(cbg_header "$file")"
    if [ -z "$header" ]; then
        _cbg_ev "HEADER ${file}: no header row at all (empty file, or every line a comment)"
        return 2
    fi
    for ((i = 1; i <= n; i++)); do
        field="$(printf '%s' "$header" | cut -f"$i")"
        if [ "$field" != "${expected[$((i - 1))]}" ]; then
            _cbg_ev "HEADER ${file}: field ${i} is '${field}', expected '${expected[$((i - 1))]}' (header: '${header}')"
            return 2
        fi
    done
    _cbg_ev "HEADER ${file}: ok (${n} mandated fields match exactly)"
    return 0
}

# cbg_init <config-file> — parse the binding. 0 ok, 2 config error.
cbg_init() {
    local cfg="$1" dir pat
    # CBG_CONFIG is part of the SOURCED API surface: a gate reads the binding it
    # parsed. It is not dead, it is public.
    # shellcheck disable=SC2034
    CBG_CONFIG="$cfg"
    CBG_REGISTER=""; CBG_ROSTER=""; CBG_ITEMS=""
    if [ ! -f "$cfg" ] || [ ! -r "$cfg" ]; then
        _cbg_ev "BINDING: cannot read '${cfg}'"
        return 2
    fi
    dir="$(cd "$(dirname "$cfg")" && pwd)"
    CBG_REGISTER="$(cbg_resolve "$dir" "$(cbg_kv "$cfg" waiver_register)")"
    CBG_ROSTER="$(cbg_resolve "$dir" "$(cbg_kv "$cfg" authoriser_roster)")"
    CBG_ITEMS="$(cbg_resolve "$dir" "$(cbg_kv "$cfg" tracked_items)")"
    pat="$(cbg_kv "$cfg" tracked_item_pattern)"
    [ -n "$pat" ] && CBG_ITEM_PATTERN="$pat"
    _cbg_ev "BINDING: ${cfg}"
    _cbg_ev "BINDING: waiver_register=${CBG_REGISTER:-<unbound>}"
    _cbg_ev "BINDING: authoriser_roster=${CBG_ROSTER:-<unbound>}"
    _cbg_ev "BINDING: tracked_items=${CBG_ITEMS:-<unbound>}"
    _cbg_ev "BINDING: tracked_item_pattern=${CBG_ITEM_PATTERN}"
    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# Time. Lexical ISO-8601 UTC comparison — stated honestly: a well-ordered
# lexical guard on a normalised UTC string plus a month/day range check, NOT a
# calendar validator (2026-02-31 passes the range check; reaching it needs a
# hand-edited register, which is a review finding and not a parser's job).
# ─────────────────────────────────────────────────────────────────────────────

cbg_now() {
    if [ -n "$CBG_AT" ]; then printf '%s' "$CBG_AT"; else date -u +%Y-%m-%dT%H:%M:%SZ; fi
}

# cbg_norm_expiry <raw> — echo the normalised UTC instant, or empty when
# unparseable. Date-only expires at the END of that day: "unexpired" means the
# waiver is still usable on its stated last day, which is what a human writing
# "2026-06-30" intends.
cbg_norm_expiry() {
    local raw="$1"
    if printf '%s' "$raw" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
        printf '%sT23:59:59Z' "$raw"
        return 0
    fi
    if printf '%s' "$raw" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$'; then
        printf '%s' "$raw"
        return 0
    fi
    return 1
}

# cbg_in_range <iso> — month 01-12 and day 01-31 plausibility. Refuses
# "2026-13-45", which would otherwise sort ABOVE every real instant and behave
# as a silent far-future expiry — a downgrade by typo.
cbg_in_range() {
    local m d
    m="$(printf '%s' "$1" | cut -c6-7)"
    d="$(printf '%s' "$1" | cut -c9-10)"
    case "$m" in 0[1-9]|1[0-2]) ;; *) return 1 ;; esac
    case "$d" in 0[1-9]|1[0-9]|2[0-9]|3[01]) ;; *) return 1 ;; esac
    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# The classifier. ONE function, so every caller judges a waiver identically.
# ─────────────────────────────────────────────────────────────────────────────

cbg_list_waivers() {
    { [ -n "$CBG_REGISTER" ] && [ -r "$CBG_REGISTER" ]; } || return 0
    cbg_body "$CBG_REGISTER" | cut -f1 | awk 'NF > 0'
}

# cbg_validate_waiver <waiver-id>
#   stdout: "VALID"  or "REFUSED <code>"
#   stderr: the evidence lines
#   return: 0 valid, 1 refused, 2 instrument blind / config error
cbg_validate_waiver() {
    local wid="$1" row gate auth expiry item producer dup auth_hits
    local exp_norm now_norm

    # ONE refusal emitter, so every refusal arm carries the SAME machine line
    # (`WAIVER: <id> REFUSED <code>` on stderr) plus the one-word verdict on
    # stdout. `wid` is reachable by bash's dynamic scoping.
    _cbg_refuse() {
        _cbg_ev "WAIVER: ${wid} REFUSED $1"
        printf 'REFUSED %s\n' "$1"
    }

    if [ -z "$CBG_REGISTER" ]; then
        _cbg_ev "REGISTER: unbound"
        _cbg_refuse register-absent
        return 1
    fi
    if [ ! -r "$CBG_REGISTER" ]; then
        _cbg_ev "REGISTER: '${CBG_REGISTER}' unreadable — BLIND, never 'no waivers'"
        _cbg_refuse register-unreadable
        return 2
    fi

    cbg_check_header "$CBG_REGISTER" waiver_id gate authoriser expiry tracked_item producer reason || {
        _cbg_refuse register-header-malformed; return 2; }

    cbg_needle "$CBG_REGISTER" register || { _cbg_refuse register-unreadable; return 2; }
    _cbg_ev "REGISTER: $(cbg_row_count "$CBG_REGISTER") waiver row(s) after the header"

    row="$(cbg_body "$CBG_REGISTER" | awk -F'\t' -v id="$wid" '$1 == id { print; exit }')"
    if [ -z "$row" ]; then
        _cbg_ev "REGISTER: no row with waiver_id '${wid}' — the control needle above proved the extractor can see this file, so the absence is real"
        _cbg_refuse waiver-not-found
        return 1
    fi
    dup="$(cbg_body "$CBG_REGISTER" | awk -F'\t' -v id="$wid" '$1 == id { n++ } END { print n + 0 }')"
    if [ "$dup" -ne 1 ]; then
        _cbg_ev "REGISTER: waiver_id '${wid}' appears ${dup} times — an ambiguous record is not judged, it is refused"
        _cbg_refuse waiver-id-duplicate
        return 1
    fi

    gate="$(printf '%s' "$row" | cut -f2)"
    auth="$(printf '%s' "$row" | cut -f3)"
    expiry="$(printf '%s' "$row" | cut -f4)"
    item="$(printf '%s' "$row" | cut -f5)"
    producer="$(printf '%s' "$row" | cut -f6)"
    _cbg_ev "WAIVER ${wid}: gate=${gate:-<empty>} authoriser=${auth:-<empty>} expiry=${expiry:-<empty>} tracked_item=${item:-<empty>} producer=${producer:-<empty>}"

    # (B) authoriser — resolvable to a roster identity, and not the producer.
    if [ -z "$auth" ]; then
        _cbg_ev "AUTHORISER: absent — a blank authoriser is refused exactly as free text is"
        _cbg_refuse authoriser-absent
        return 1
    fi
    if [ -z "$CBG_ROSTER" ]; then
        _cbg_ev "ROSTER: unbound — an authoriser that cannot be checked against a roster is not RESOLVED, and 'uncheckable' is not 'rostered' (§11.4.146(D3) pattern)"
        _cbg_refuse roster-unbound
        return 1
    fi
    if [ ! -r "$CBG_ROSTER" ]; then
        _cbg_ev "ROSTER: '${CBG_ROSTER}' unreadable — BLIND"
        _cbg_refuse authoriser-not-rostered
        return 2
    fi
    cbg_check_header "$CBG_ROSTER" authoriser_id name role || {
        _cbg_refuse authoriser-not-rostered; return 2; }
    cbg_needle "$CBG_ROSTER" roster || { _cbg_refuse authoriser-not-rostered; return 2; }
    auth_hits="$(cbg_body "$CBG_ROSTER" | awk -F'\t' -v id="$auth" '$1 == id { n++ } END { print n + 0 }')"
    _cbg_ev "ROSTER: ${auth_hits} row(s) match authoriser '${auth}'"
    if [ "$auth_hits" -eq 0 ]; then
        _cbg_ev "ROSTER: authoriser '${auth}' resolves to no declared identity — free text is refused exactly as an absent field is"
        _cbg_refuse authoriser-not-rostered
        return 1
    fi
    if [ -n "$producer" ] && [ "$(printf '%s' "$auth" | tr '[:upper:]' '[:lower:]')" = "$(printf '%s' "$producer" | tr '[:upper:]' '[:lower:]')" ]; then
        _cbg_ev "AUTHORISER: '${auth}' is also the recorded producer of the waived change — a producer cannot waive its own gate (§11.4.240)"
        _cbg_refuse authoriser-is-producer
        return 1
    fi

    # (C) expiry — present, parseable, unelapsed.
    if [ -z "$expiry" ]; then
        _cbg_ev "EXPIRY: absent — an omitted expiry is NOT 'valid forever', it is refused (§11.4.146(D3) downgrade-by-omission)"
        _cbg_refuse expiry-absent
        return 1
    fi
    exp_norm="$(cbg_norm_expiry "$expiry")" || exp_norm=""
    if [ -z "$exp_norm" ]; then
        _cbg_ev "EXPIRY: '${expiry}' is not ISO-8601 (YYYY-MM-DD or YYYY-MM-DDTHH:MM:SSZ) — an unparseable expiry is refused, never read as far-future"
        _cbg_refuse expiry-unparseable
        return 1
    fi
    if ! cbg_in_range "$exp_norm"; then
        _cbg_ev "EXPIRY: '${expiry}' normalises to '${exp_norm}', whose month/day is out of range — refused, since it would sort as a silent far-future expiry"
        _cbg_refuse expiry-unparseable
        return 1
    fi
    now_norm="$(cbg_now)"
    if [ -z "$(cbg_norm_expiry "$now_norm")" ]; then
        _cbg_ev "AT: '${now_norm}' is not a comparable ISO-8601 instant"
        _cbg_refuse expiry-unparseable
        return 2
    fi
    _cbg_ev "EXPIRY: '${expiry}' normalised to '${exp_norm}', evaluated at '${now_norm}'"
    if [ ! "$exp_norm" \> "$now_norm" ]; then
        _cbg_ev "EXPIRY: '${exp_norm}' has elapsed at '${now_norm}' — the gate reverts to blocking automatically, with no grace period"
        _cbg_refuse expiry-elapsed
        return 1
    fi

    # (D) tracked item — names the debt by a stable id.
    if [ -z "$item" ]; then
        _cbg_ev "TRACKED-ITEM: absent — a waiver naming no debt is refused (§11.4.271(D): a waiver is the one ALLOW that leaves the defect unfixed)"
        _cbg_refuse tracked-item-absent
        return 1
    fi
    if ! printf '%s' "$item" | grep -qE "$CBG_ITEM_PATTERN"; then
        _cbg_ev "TRACKED-ITEM: '${item}' does not match the stable-id shape '${CBG_ITEM_PATTERN}' (§11.4.54)"
        _cbg_refuse tracked-item-malformed
        return 1
    fi
    if [ -n "$CBG_ITEMS" ]; then
        if [ ! -r "$CBG_ITEMS" ]; then
            _cbg_ev "TRACKED-ITEM: store '${CBG_ITEMS}' is bound but unreadable — reported BLIND, never 'unresolvable'"
            _cbg_refuse tracked-item-unresolvable
            return 2
        fi
        cbg_check_header "$CBG_ITEMS" item_id type status || {
            _cbg_refuse tracked-item-unresolvable; return 2; }
        cbg_needle "$CBG_ITEMS" tracked_items || {
            _cbg_refuse tracked-item-unresolvable; return 2; }
        if [ -z "$(cbg_col "$CBG_ITEMS" "$item" 1)" ]; then
            _cbg_ev "TRACKED-ITEM: '${item}' is a well-formed id but resolves to no row in the bound store — a tracked item that does not exist is not tracked debt"
            _cbg_refuse tracked-item-unresolvable
            return 1
        fi
        _cbg_ev "TRACKED-ITEM: '${item}' resolves to row (type=$(cbg_col "$CBG_ITEMS" "$item" 2) status=$(cbg_col "$CBG_ITEMS" "$item" 3))"
    else
        _cbg_ev "TRACKED-ITEM: '${item}' is well formed; tracked-item-resolution=unverified (no store bound)"
    fi

    _cbg_ev "WAIVER: ${wid} VALID"
    printf 'VALID\n'
    return 0
}

# ─────────────────────────────────────────────────────────────────────────────
# CLI
# ─────────────────────────────────────────────────────────────────────────────

_cbg_verdict() { printf 'VERDICT: %s\n' "$1"; }

_cbg_example_config() {
    cat <<'EOF'
# CM-WAIVER-ROSTERED-EXPIRY-TRACKED binding (consumer DATA, §11.4.35 — §11.4.271).
# Every key is optional; an absent key means that artefact is UNBOUND and is
# reported as unbound, never guessed. Relative paths resolve against THIS file.
#
# waiver_register    — TSV, header exactly:
#                        waiver_id  gate  authoriser  expiry  tracked_item  producer  reason
#                      one row per granted waiver. `expiry` is YYYY-MM-DD or
#                      YYYY-MM-DDTHH:MM:SSZ and MUST be present and unelapsed.
#                      `producer` is the identity that produced the waived
#                      change; the authoriser may not be it (§11.4.240).
# authoriser_roster  — TSV, header exactly:
#                        authoriser_id  name  role
#                      the closed set of identities permitted to authorise; an
#                      authoriser that is not here is refused.
# tracked_items      — TSV, header exactly:
#                        item_id  type  status                           (optional)
#                      the workable-items store; when bound, the waiver's
#                      tracked_item MUST resolve to a row here.
# tracked_item_pattern — ERE for the stable-id shape (§11.4.54). Default:
#                        ^[A-Z][A-Z0-9]*-[0-9]{3,}$
#
waiver_register      = waivers.tsv
authoriser_roster    = authoriser_roster.tsv
tracked_items        = tracked_items.tsv
# tracked_item_pattern = ^[A-Z][A-Z0-9]*-[0-9]{3,}$
EOF
}

# _cbg_selftest — the §1.1 paired mutation corpus, in one mktemp sandbox. Every
# refusal arm is exercised, each is proven LOAD-BEARING (the verdict flips when
# the condition is removed), and a genuinely valid waiver is proven ACCEPTED so
# the classifier is not a refuse-everything deadlock (§11.4.201(1)).
_cbg_selftest() {
    local tmp fails=0 total=0 probe
    tmp="$(mktemp -d)" || { echo "SELFTEST: mktemp failed" >&2; return 2; }
    # shellcheck disable=SC2064
    trap "rm -rf '$tmp'" RETURN

    local roster="$tmp/roster.tsv" items="$tmp/items.tsv" reg="$tmp/waivers.tsv" cfg="$tmp/binding.conf"
    {
        printf 'authoriser_id\tname\trole\n'
        printf 'release-manager\tR. Manager\trelease-authoriser\n'
        printf 'tech-lead\tT. Lead\trelease-authoriser\n'
    } > "$roster"
    { printf 'item_id\ttype\tstatus\n'; printf 'CON-381\tTask\tQueued\n'; } > "$items"

    # _reg <authoriser> <expiry> <tracked_item> <producer>
    _reg() {
        {
            printf 'waiver_id\tgate\tauthoriser\texpiry\ttracked_item\tproducer\treason\n'
            printf 'WV-001\tCM-QA-DEPLOY-READINESS-GATE\t%s\t%s\t%s\t%s\tdeploy blocked on a device under repair\n' \
                "${1-}" "${2-}" "${3-}" "${4-}"
        } > "$reg"
    }
    _cfg() { # $1 = with | without  (tracked_items key)
        {
            printf 'waiver_register = waivers.tsv\n'
            printf 'authoriser_roster = roster.tsv\n'
            [ "${1:-with}" = "with" ] && printf 'tracked_items = items.tsv\n'
        } > "$cfg"
    }

    # _arm <name> <expected-exit> <expected-reason|''> [extra CLI args...]
    _arm() {
        local name="$1" want_rc="$2" want_code="$3" out rc seen line
        shift 3
        total=$((total + 1))
        out="$(bash "${BASH_SOURCE[0]}" --config "$cfg" --at 2026-06-01T00:00:00Z "$@" 2>&1)"
        rc=$?
        # The reason code is read from the machine `WAIVER:` line only, never
        # inferred from prose — a run that fails for the WRONG reason must not
        # pass on a substring.
        line="$(printf '%s\n' "$out" | grep -E '^WAIVER: ' | sed -n '1p')"
        case "$line" in
            *REFUSED*) seen="$(printf '%s' "$line" | awk '{print $4}')" ;;
            *VALID*)   seen="VALID" ;;
            *)         seen="" ;;
        esac
        if [ "$rc" -ne "$want_rc" ]; then
            printf 'SELFTEST-FAIL: arm %s expected exit %s, got %s\n' "$name" "$want_rc" "$rc"
            printf '%s\n' "$out" | sed 's/^/    | /'
            fails=$((fails + 1)); return 1
        fi
        if [ -n "$want_code" ] && [ "$seen" != "$want_code" ]; then
            printf 'SELFTEST-FAIL: arm %s expected reason %s, got %s\n' "$name" "$want_code" "${seen:-<none>}"
            printf '%s\n' "$out" | sed 's/^/    | /'
            fails=$((fails + 1)); return 1
        fi
        printf 'SELFTEST-PASS: arm %s (exit %s, reason %s)\n' "$name" "$rc" "${seen:-VALID}"
        return 0
    }

    echo "SELFTEST: §11.4.271 waiver classifier — every arm in both directions"
    _cfg with

    # ── The ACCEPT arm (§11.4.201(1): a valid waiver MUST pass) ─────────────
    _reg release-manager 2026-12-31 CON-381 agent-producer
    _arm valid-waiver-accepted 0 "" || true

    # ── (B) authoriser ──────────────────────────────────────────────────────
    _reg "" 2026-12-31 CON-381 agent-producer
    _arm authoriser-absent 1 authoriser-absent || true

    _reg "trust me" 2026-12-31 CON-381 agent-producer
    _arm authoriser-not-rostered 1 authoriser-not-rostered || true

    _reg release-manager 2026-12-31 CON-381 release-manager
    _arm authoriser-is-producer 1 authoriser-is-producer || true

    # ── (C) expiry ──────────────────────────────────────────────────────────
    _reg release-manager "" CON-381 agent-producer
    _arm expiry-absent 1 expiry-absent || true

    _reg release-manager never CON-381 agent-producer
    _arm expiry-unparseable 1 expiry-unparseable || true

    _reg release-manager 2026-13-45 CON-381 agent-producer
    _arm expiry-out-of-range 1 expiry-unparseable || true

    _reg release-manager 2026-05-31 CON-381 agent-producer
    _arm expiry-elapsed 1 expiry-elapsed || true

    # ── (D) tracked item ────────────────────────────────────────────────────
    _reg release-manager 2026-12-31 "" agent-producer
    _arm tracked-item-absent 1 tracked-item-absent || true

    _reg release-manager 2026-12-31 later agent-producer
    _arm tracked-item-malformed 1 tracked-item-malformed || true

    _reg release-manager 2026-12-31 CON-999 agent-producer
    _arm tracked-item-unresolvable 1 tracked-item-unresolvable || true

    # ── roster unbound / register unbound ───────────────────────────────────
    _reg release-manager 2026-12-31 CON-381 agent-producer
    { printf 'waiver_register = waivers.tsv\n'; printf 'tracked_items = items.tsv\n'; } > "$cfg"
    _arm roster-unbound 1 roster-unbound || true

    { printf 'authoriser_roster = roster.tsv\n'; } > "$cfg"
    _arm register-unbound-skip 4 "" || true
    _arm register-unbound-required 1 register-absent --require-register || true

    # ── structural refusal: a wrong-shaped file is CONFIG ERROR, not "empty" ─
    _cfg with
    {
        printf 'waiver_id\tgate\tauthoriser\twhen\ttracked_item\tproducer\treason\n'
        printf 'WV-001\tx\trelease-manager\t2026-12-31\tCON-381\tagent\tr\n'
    } > "$reg"
    _arm register-header-malformed 2 "" || true

    # ── tracked-item resolution is optional but HONESTLY LABELLED ───────────
    _reg release-manager 2026-12-31 CON-381 agent-producer
    _cfg without
    _arm tracked-store-unbound-accepted 0 "" || true
    total=$((total + 1))
    # Capture first, grep second: `bash ... | grep -q` under `set -o pipefail`
    # reports SIGPIPE (141) when grep leaves early, which would read a FOUND
    # needle as a miss — the §11.4.201(12) shell-instrument footgun.
    probe="$(bash "${BASH_SOURCE[0]}" --config "$cfg" --at 2026-06-01T00:00:00Z 2>&1)"
    case "$probe" in
        *tracked-item-resolution=unverified*)
            printf 'SELFTEST-PASS: arm tracked-store-unbound-is-labelled (resolution honestly unverified)\n' ;;
        *)
            printf 'SELFTEST-FAIL: arm tracked-store-unbound-is-labelled — an unbound store was not labelled unverified\n'
            fails=$((fails + 1)) ;;
    esac

    # ── --require-tracked-store refuses the unbound store ───────────────────
    total=$((total + 1))
    if bash "${BASH_SOURCE[0]}" --config "$cfg" --at 2026-06-01T00:00:00Z --require-tracked-store >/dev/null 2>&1; then
        printf 'SELFTEST-FAIL: arm require-tracked-store-refuses-unbound — exit 0 with no store bound\n'
        fails=$((fails + 1))
    else
        printf 'SELFTEST-PASS: arm require-tracked-store-refuses-unbound (non-zero without a store)\n'
    fi

    # ── BLIND arm: an unreadable register is BLIND, never "empty" ───────────
    _cfg with
    _reg release-manager 2026-12-31 CON-381 agent-producer
    chmod 000 "$reg" 2>/dev/null || true
    if [ -r "$reg" ]; then
        total=$((total + 1))
        printf 'SELFTEST-PASS: arm register-unreadable-blind (skipped: this user bypasses mode 000)\n'
    else
        _arm register-unreadable-blind 2 "" || true
    fi
    chmod 644 "$reg" 2>/dev/null || true

    echo "SELFTEST: ${total} arm(s), ${fails} failure(s)"
    [ "$fails" -eq 0 ] || { echo "VERDICT: FAIL"; return 1; }
    echo "VERDICT: PASS"
    return 0
}

_cbg_main() {
    local config="${CRITICAL_BLOCKER_CONFIG:-}" one="" json=0
    local require_register=0 require_store=0
    while [ $# -gt 0 ]; do
        case "$1" in
            --config) [ $# -ge 2 ] || { echo "$CBG_TOKEN: --config needs a value" >&2; exit 2; }
                      config="$2"; shift 2 ;;
            --at)     [ $# -ge 2 ] || { echo "$CBG_TOKEN: --at needs a value" >&2; exit 2; }
                      CBG_AT="$2"; shift 2 ;;
            --waiver) [ $# -ge 2 ] || { echo "$CBG_TOKEN: --waiver needs a value" >&2; exit 2; }
                      one="$2"; shift 2 ;;
            --require-register) require_register=1; shift ;;
            --require-tracked-store) require_store=1; shift ;;
            --json) json=1; shift ;;
            --print-example-config) _cbg_example_config; exit 0 ;;
            --selftest) _cbg_selftest; exit $? ;;
            -h|--help) sed -n '1,120p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
            *) echo "$CBG_TOKEN: unknown argument '$1'" >&2; _cbg_verdict ERROR; exit 2 ;;
        esac
    done

    if [ -n "$CBG_AT" ] && [ -z "$(cbg_norm_expiry "$CBG_AT")" ]; then
        echo "$CBG_TOKEN: --at '$CBG_AT' is not YYYY-MM-DD or YYYY-MM-DDTHH:MM:SSZ" >&2
        _cbg_verdict ERROR; exit 2
    fi

    if [ -z "$config" ] || [ ! -f "$config" ]; then
        if [ "$require_register" -eq 1 ]; then
            echo "FAIL $CBG_TOKEN — a waiver register is REQUIRED (--require-register) and none is bound"
            echo "   (supply --config <file> or \$CRITICAL_BLOCKER_CONFIG; see --print-example-config)"
            _cbg_verdict FAIL
            exit 1
        fi
        echo "SKIP $CBG_TOKEN — feature_disabled_by_config: no waiver-register binding"
        echo "   (supply --config <file> or \$CRITICAL_BLOCKER_CONFIG; see --print-example-config)"
        _cbg_ev "NEEDLE binding: positive control — '${BASH_SOURCE[0]}' is readable through the same file test used for the binding, so the unbound verdict is a real observation"
        _cbg_verdict SKIP
        exit 4
    fi

    cbg_init "$config" || { _cbg_verdict ERROR; exit 2; }

    if [ "$require_store" -eq 1 ] && [ -z "$CBG_ITEMS" ]; then
        echo "$CBG_TOKEN: --require-tracked-store passed but no tracked_items store is bound" >&2
        _cbg_verdict ERROR
        exit 2
    fi
    if [ "$require_register" -eq 1 ] && [ -z "$CBG_REGISTER" ]; then
        echo "FAIL $CBG_TOKEN — the binding names no waiver_register and --require-register was passed"
        _cbg_ev "WAIVER: <unbound> REFUSED register-absent"
        _cbg_verdict FAIL
        exit 1
    fi
    if [ -z "$CBG_REGISTER" ]; then
        echo "SKIP $CBG_TOKEN — feature_disabled_by_config: the binding names no waiver_register"
        _cbg_verdict SKIP
        exit 4
    fi

    local ids judged=0 any_refused=0 blind=0 wid verdict
    if [ -n "$one" ]; then ids="$one"; else ids="$(cbg_list_waivers)"; fi

    if [ -z "$ids" ]; then
        cbg_check_header "$CBG_REGISTER" waiver_id gate authoriser expiry tracked_item producer reason \
            || { _cbg_verdict ERROR; exit 2; }
        echo "REGISTER: holds zero waiver rows — nothing is waived on this host"
        _cbg_ev "NEEDLE register: the header was read through the same extractor, so the empty body is the measurement, not a blind instrument"
        _cbg_verdict PASS
        exit 0
    fi

    while IFS= read -r wid; do
        [ -n "$wid" ] || continue
        judged=$((judged + 1))
        # The RETURN CODE carries the class (0 valid / 1 refused / 2 blind); the
        # string only carries the reason code. Classifying on the exit status
        # rather than on the message text is what keeps a BLIND from being read
        # as a ordinary refusal (§11.4.273 — match structure, not substring).
        verdict="$(cbg_validate_waiver "$wid")"
        case $? in
            0) ;;
            1) any_refused=1 ;;
            *) blind=1 ;;
        esac
        if [ "$json" -eq 1 ]; then
            printf '{"gate":"%s","waiver":"%s","result":"%s"}\n' "$CBG_TOKEN" "$wid" "${verdict%% *}"
        fi
    done <<< "$ids"

    if [ "$blind" -eq 1 ]; then
        echo "ERROR $CBG_TOKEN — an instrument could not resolve a bound artefact (see the BLIND/HEADER lines above)"
        _cbg_verdict ERROR
        exit 2
    fi
    if [ "$any_refused" -eq 1 ]; then
        echo "FAIL $CBG_TOKEN — ${judged} waiver(s) judged, at least one REFUSED (§11.4.271(B)/(C)/(D))"
        _cbg_verdict FAIL
        exit 1
    fi
    echo "PASS $CBG_TOKEN — ${judged} waiver(s) judged, each rostered to a non-producer authoriser with an unelapsed expiry and a named tracked item (§11.4.271)"
    _cbg_verdict PASS
    exit 0
}

# Only run the CLI when executed, never when sourced — a sourcing gate reuses
# the classifier without inheriting this script's argument loop.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    _cbg_main "$@"
fi
