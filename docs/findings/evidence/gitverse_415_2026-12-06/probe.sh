#!/usr/bin/env bash
# GitVerse 415 discriminating matrix. Read-only: GET repo + POST releases with '{}'
# (GitVerse always answers 422 TagName Required to '{}', so no release is ever created).
# No 2>/dev/null anywhere (rule D52); each curl's stderr goes to its own file.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
D="${D:?D must be set}"
. "$HOME/api_keys.sh" >/dev/null 2>&1 || true
TOK="${GITVERSE_TOKEN:-}"
[ -n "$TOK" ] || { echo "NO_TOKEN" >"$D/summary.txt"; exit 9; }
mask() { sed -e "s#${TOK}#<REDACTED>#g"; }
ACC='application/vnd.gitverse.object+json;version=1'
VND='application/vnd.gitverse.object+json'
B='https://api.gitverse.ru'
P='/repos/helixdevelopment/HelixConstitution'
: >"$D/summary.txt"

# run LABEL METHOD URL [curl-args...]
run() {
  local label="$1" method="$2" url="$3"; shift 3
  local code
  code=$(curl -sS --max-time 30 -X "$method" \
           -D "$D/h.$label" -o "$D/b.$label" -w '%{http_code}' \
           "$@" "$url" 2>"$D/err.$label")
  printf '=== %s\n' "$label" >>"$D/summary.txt"
  printf '    %s %s\n' "$method" "$url" >>"$D/summary.txt"
  printf '    -> HTTP %s  curl_rc=%s\n' "$code" "$?" >>"$D/summary.txt"
  printf '    resp-content-type: %s\n' \
    "$(grep -i '^content-type:' "$D/h.$label" | tr -d '\r' | cut -d' ' -f2- | head -1)" >>"$D/summary.txt"
  printf '    resp-allow/accept: %s\n' \
    "$(grep -i -E '^(accept|allow):' "$D/h.$label" | tr -d '\r' | tr '\n' ' ')" >>"$D/summary.txt"
  printf '    body: %s\n' "$(head -c 300 "$D/b.$label" | tr -d '\n')" >>"$D/summary.txt"
  if [ -s "$D/err.$label" ]; then
    printf '    stderr: %s\n' "$(head -c 200 "$D/err.$label" | tr -d '\n')" >>"$D/summary.txt"
  fi
  printf '\n' >>"$D/summary.txt"
}

AUTH=(-H "Authorization: Bearer $TOK")
CT=(-H 'Content-Type: application/json')

# ---- A: GET repo, Accept variants (proves the Accept negotiation) ----
run A1_get_versioned_accept GET "$B$P" "${AUTH[@]}" -H "Accept: $ACC"
run A2_get_no_accept        GET "$B$P" "${AUTH[@]}"
run A3_get_generic_accept   GET "$B$P" "${AUTH[@]}" -H 'Accept: application/json'
run A4_get_versionless      GET "$B$P" "${AUTH[@]}" -H "Accept: $VND"

# ---- B: POST releases with '{}' (always 422; body/CT/Accept are the discriminators) ----
printf '{}' >"$D/body_nonl.json"
printf '{}\n' >"$D/body_nl.json"

run B1_post_versioned_ct_nonl POST "$B$P/releases" "${AUTH[@]}" -H "Accept: $ACC" "${CT[@]}" --data-binary "@$D/body_nonl.json"
run B2_post_versioned_ct_nl   POST "$B$P/releases" "${AUTH[@]}" -H "Accept: $ACC" "${CT[@]}" --data-binary "@$D/body_nl.json"
run B3_post_versioned_no_ct   POST "$B$P/releases" "${AUTH[@]}" -H "Accept: $ACC" --data-binary "@$D/body_nonl.json"
run B4_post_versioned_textct  POST "$B$P/releases" "${AUTH[@]}" -H "Accept: $ACC" -H 'Content-Type: text/plain' --data-binary "@$D/body_nonl.json"
run B5_post_no_accept_ct      POST "$B$P/releases" "${AUTH[@]}" "${CT[@]}" --data-binary "@$D/body_nonl.json"
run B6_post_versionless_ct    POST "$B$P/releases" "${AUTH[@]}" -H "Accept: $VND" "${CT[@]}" --data-binary "@$D/body_nonl.json"
run B7_post_generic_accept_ct POST "$B$P/releases" "${AUTH[@]}" -H 'Accept: application/json' "${CT[@]}" --data-binary "@$D/body_nonl.json"
run B8_post_multipart_ct      POST "$B$P/releases" "${AUTH[@]}" -H "Accept: $ACC" -H 'Content-Type: multipart/form-data' --data-binary "@$D/body_nonl.json"

# ---- C: pinned reference the real pipeline uses (gitverse.sh FG_HDRS + http.sh) ----
run C1_get_github_accept GET "$B$P" "${AUTH[@]}" -H 'Accept: application/vnd.github+json'

mask <"$D/summary.txt" >"$D/summary.masked.txt"
mv "$D/summary.masked.txt" "$D/summary.txt"
echo "DONE $(grep -c '^===' "$D/summary.txt") attempts"
