set -uo pipefail
R=$'/a/proj\n/a/other\n/a/link'
n=0; for i in $(seq 1 3000); do printf '%s\n' "$R" | grep -Fxq -- /a/proj; s=("${PIPESTATUS[@]}"); [ "${s[0]}" -eq 0 ] && [ "${s[1]}" -eq 0 ] || { n=$((n+1)); echo "st=${s[*]}"; }; done; echo "fails=$n/3000"
set +o pipefail
m=0; for i in $(seq 1 3000); do printf '%s\n' "$R" | grep -Fxq -- /a/proj || m=$((m+1)); done; echo "no-pipefail fails=$m/3000"
