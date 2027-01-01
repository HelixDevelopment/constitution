#!/usr/bin/env bash
# scripts/custody/guards/lib/scanner_s_live.sh
#
# Purpose : the ONE shared harness of the LIVE custody guards that drive
#           `scripts/gitleaks/gitleaks_run_scan.sh` (the working-repository secret
#           scan "S") as a real bash process, with the real pinned gitleaks, against
#           real throwaway git repositories (CON-453, CON-585, CON-586, CON-589).
#           Before this file each guard would have carried its own copy of the
#           station, fixture and invocation code (§11.4.251 forbids copies that
#           differ only in the item's cases).
#
#           The guards judge the DEPLOYED scan by its EXIT STATUS, which is the
#           one observable the pre-fix and the fixed artifact share: 0 = a clean
#           verdict, 1 = a finding, 2 = refused or errored, 3 = inconclusive. A
#           secret that is in the scanned history and a scan that still says 0 is
#           the false PASS every one of these items is about.
#
# Usage   : . "${HERE}/lib/scanner_s_live.sh"   (after REPO and ARTIFACT are set)
#           then: ss_init <name>; fixtures; ss_scan <repo> [ENV=V ...] [-- args];
#           ss_expect <label> <want-rc|set> ; ss_finish
#
# Inputs  : $REPO (the repository root that holds scripts/lib/safe_rm.sh), $ARTIFACT
#           (the deployed gitleaks_run_scan.sh under test), an executable real
#           gitleaks ($GITLEAKS or PATH), git, python3, timeout, mktemp.
# Outputs : PASS/FAIL lines, CASES and VERDICT lines via ss_finish.
# Exit    : ss_init returns non-zero (after printing a VERDICT line) when the
#           instrument cannot run; the guard then exits 2. ss_finish exits 0 / 1.
# Side-effects: one mktemp station under $TMPDIR, removed on exit through
#           `safe_rm_rf` (§11.4.287).
# Deps    : bash, git, python3, timeout, mktemp, sha256sum.
# Cross-refs: scripts/custody/guards/con453_*, con585_*, con586_*, con589_*;
#           tests/security/test_history_read_time_hiding.sh and
#           tests/security/test_scanner_cluster.sh (the gate-logic suites these
#           guards observe live); §11.4.273 / §11.4.201(7)(b) (control needles),
#           §11.4.50 (determinism), §11.4.289 (live, no doubles).
# Classification: universal (§11.4.17) — no repository path is baked in.

ss_pass=0 ss_fail=0
ss_ok()  { ss_pass=$((ss_pass + 1)); printf 'PASS %s\n' "$1"; }
ss_bad() { ss_fail=$((ss_fail + 1)); printf 'FAIL %s | %s\n' "$1" "${2:-}"; }

ss_init() {  # ss_init <name>
    local name="$1" bin
    for bin in git python3 timeout mktemp sha256sum; do
        command -v "$bin" >/dev/null 2>&1 || { echo "VERDICT: FAIL ${bin} is missing, so the scan's prerequisites cannot exist on this host"; return 2; }
    done
    SS_GL="${GITLEAKS:-$(command -v gitleaks 2>/dev/null || true)}"
    if [ -z "$SS_GL" ] || [ ! -x "$SS_GL" ]; then
        echo "VERDICT: FAIL no gitleaks on PATH or \$GITLEAKS: the scan cannot run, so a verdict about it would be a bluff (§11.4.3 refuse, never fake)"
        return 2
    fi
    # shellcheck source=/dev/null
    . "${REPO}/scripts/lib/safe_rm.sh" || { echo "VERDICT: FAIL cannot load the sanctioned delete helper"; return 2; }
    SS_STATION="$(mktemp -d "${TMPDIR:-/tmp}/${name}-live.XXXXXX")" || { echo "VERDICT: FAIL could not create the station"; return 2; }
    trap 'safe_rm_rf "${SS_STATION:?}" >/dev/null 2>&1 || true' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    export HOME="${SS_STATION}/home"
    mkdir -p "$HOME" "${SS_STATION}/bin" "${SS_STATION}/tmpdir" || { echo "VERDICT: FAIL could not build the station"; return 2; }
    ln -s "$SS_GL" "${SS_STATION}/bin/gitleaks"
    : >"${SS_STATION}/empty.cfg"
    export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL="${SS_STATION}/empty.cfg" XDG_CONFIG_HOME="${SS_STATION}/xdg_none"
    export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@invalid
    export GIT_AUTHOR_DATE=2001-01-01T00:00:00Z GIT_COMMITTER_DATE=2001-01-01T00:00:00Z
    unset GITLEAKS_CONFIG GITLEAKS_CONFIG_TOML
    printf 'ARTIFACT_SHA256: %s\n' "$(sha256sum "$ARTIFACT" 2>/dev/null | cut -d' ' -f1)"
    return 0
}

# ss_tok: a fabricated, obviously-random GitHub-token-shaped value. Built from two
# fragments so no secret-shaped literal sits in this file; never printed.
ss_tok() { python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("gh"+"p_"+"".join(secrets.choice(a) for _ in range(36)))'; }

ss_base() { git init -q -b main "$1" && echo base >"$1/a.txt" && git -C "$1" add . && git -C "$1" commit -qm base; }
# ss_histsec <repo> [attr-line]: a secret s.env added then removed (history only); SS_SEC is its value.
ss_histsec() {
    local r="$1" a="${2:-}"
    ss_base "$r" || return 1
    if [ -n "$a" ]; then printf '%s\n' "$a" >"$r/.gitattributes"; git -C "$r" add . && git -C "$r" commit -qm attrs || return 1; fi
    SS_SEC="$(ss_tok)"
    printf 'TOKEN=%s\n' "$SS_SEC" >"$r/s.env"; git -C "$r" add . && git -C "$r" commit -qm secret || return 1
    git -C "$r" rm -q s.env && git -C "$r" commit -qm drop
}

# ss_scan <repo> [ENV=V ...] [-- extra args]: run the DEPLOYED S; sets SS_RC and the
# captured stdout/stderr files.
ss_scan() {
    local r="$1"; shift
    local -a ev=() ex=()
    while [ $# -gt 0 ]; do
        if [ "$1" = -- ]; then shift; ex=("$@"); break; fi
        ev+=("$1"); shift
    done
    SS_RC=0
    ( cd "$SS_STATION" && env TMPDIR="${SS_STATION}/tmpdir" "${ev[@]}" PATH="${SS_STATION}/bin:${PATH}" \
        SCAN_ENGINE_GITLEAKS="$SS_GL" \
        timeout -k 5 300 bash "$ARTIFACT" "$r" ${ex[@]+-- "${ex[@]}"} ) \
        >"${SS_STATION}/last.out" 2>"${SS_STATION}/last.err" || SS_RC=$?
}
ss_err() { head -c 200 "${SS_STATION}/last.err" 2>/dev/null | tr '\n' ' '; }

# ss_want <label> <rc>...: PASS when the last scan's rc is one of the listed values.
ss_want() {
    local label="$1" w; shift
    for w in "$@"; do
        [ "$SS_RC" = "$w" ] && { ss_ok "${label} (rc ${SS_RC})"; return 0; }
    done
    ss_bad "${label}: the deployed scan ended rc ${SS_RC}, wanted $*" "$(ss_err)"
    return 1
}

ss_finish() {
    printf 'CASES: pass=%s fail=%s\n' "$ss_pass" "$ss_fail"
    if [ "$ss_fail" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
    echo "VERDICT: FAIL"; exit 1
}
