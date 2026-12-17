#!/usr/bin/env bash
# Follow-up: does the trailing-newline discriminator survive at realistic payload size?
# Payloads deliberately OMIT tag_name so GitVerse answers 422 validation and NO release is created.
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -u
D="${D:?}"
. "$HOME/api_keys.sh" >/dev/null 2>&1 || true
TOK="${GITVERSE_TOKEN:-}"
[ -n "$TOK" ] || { echo NO_TOKEN >"$D/summary2.txt"; exit 9; }
mask() { sed -e "s#${TOK}#<REDACTED>#g"; }
ACC='application/vnd.gitverse.object+json;version=1'
B='https://api.gitverse.ru'
U="$B/repos/helixdevelopment/HelixConstitution/releases"
: >"$D/summary2.txt"

py() { python3 -c 'import json,sys; sys.stdout.write(json.dumps({"name":"x","body":"y"*200,"prerelease":False})+("" if sys.argv[1]=="nonl" else "\n"))' "$1"; }

run() { local label="$1" file="$2" code
  code=$(curl -sS --max-time 30 -X POST -D "$D/h2.$label" -o "$D/b2.$label" -w '%{http_code}' \
    -H "Authorization: Bearer $TOK" -H "Accept: $ACC" -H 'Content-Type: application/json' \
    --data-binary "@$file" "$U" 2>"$D/err2.$label")
  printf '=== %s (%s bytes, %s)\n' "$label" "$(wc -c <"$file")" \
    "$( [ "$(tail -c1 "$file" | od -An -c | tr -d ' ')" = '\n' ] && echo has-trailing-newline || echo no-trailing-newline)" >>"$D/summary2.txt"
  printf '    -> HTTP %s\n    body: %s\n\n' "$code" "$(head -c 220 "$D/b2.$label" | tr -d '\n')" >>"$D/summary2.txt"
}

py nonl >"$D/pyl_nonl.json"
py nl   >"$D/pyl_nl.json"
printf '{"name":"x","body":"%s","prerelease":false}' "$(printf 'y%.0s' $(seq 200))" >"$D/pyl_nonl2.json"
printf '{"name":"x","body":"%s","prerelease":false}\n' "$(printf 'y%.0s' $(seq 200))" >"$D/pyl_nl2.json"

run big_no_newline      "$D/pyl_nonl2.json"
run big_with_newline    "$D/pyl_nl2.json"
run big_no_newline_repr "$D/pyl_nonl.json"
run big_with_newline_rp "$D/pyl_nl.json"

mask <"$D/summary2.txt" >"$D/s2.m" && mv "$D/s2.m" "$D/summary2.txt"
echo "DONE"
