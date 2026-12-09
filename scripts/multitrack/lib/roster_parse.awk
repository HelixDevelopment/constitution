# roster_parse.awk - the ONE parser of the multitrack alias roster (config `aliases:` block and MT_ALIAS_ROSTER).
# Called only through scripts/multitrack/lib/roster.sh.  Output: one "name<TAB>kind" line per alias, kind lower-case.
# Exit: 0 parsed, 3 rejected (stderr names the line), 4 config has no top-level aliases key.  NAMES ONLY (§11.4.10).
# mode=config (default): stdin/file = the per-host YAML.  mode=env: the env value is read from stdin (one record).
#   config grammar: header `aliases:` (any spacing before `:`), alone (block follows) or with a one-line flow list `[a:k, b:k]`
#   item   : `- name:kind` | `- name: kind` | `- "name:kind"` | `- 'name:kind'` | `- {name: N, kind: K}` | `- name: N, kind: K`
#            | `- name: N` / `- kind: K` followed by the other key on a deeper-indented line (either order)
#   kind   : native|provider (case-insensitive, quotes allowed); name: [A-Za-z0-9._-]+; duplicate names are rejected
#   rejected: any other line inside the block, an aliases key in another spelling at column 0 (quoted, `? aliases`, after a
#            UTF-8 BOM), a second top-level aliases key, an aliases key nested under another key, tabs in the indentation.
#   env grammar: tokens separated by commas and/or white space, each exactly `name:kind`; a bare name, an unknown kind,
#            a duplicate name or a blank value is rejected.
function fail(ln, msg) { if (!bad) printf "roster: %s rejected (line %d): %s\n", (mode=="env" ? "MT_ALIAS_ROSTER" : "config aliases block"), ln, msg > "/dev/stderr"; bad=1; exit 3 }
function trim(x) { sub(/^[ \t]+/,"",x); sub(/[ \t]+$/,"",x); return x }
function unq(x) { x=trim(x); if (x ~ /^".*"$/ || x ~ /^\047.*\047$/) x=substr(x,2,length(x)-2); return trim(x) }
function add(ln, n, k) {
    n=unq(n); k=tolower(unq(k))
    if (n !~ /^[A-Za-z0-9._-]+$/) fail(ln, "alias name not valid: " n)
    if ((k!="native" && k!="provider")) fail(ln, "kind must be native or provider, got: " k)
    if (n in seen) fail(ln, "duplicate alias name: " n)
    seen[n]=1; outv[++cnt]=n "\t" k
}
function scalar(ln, x,   p) { x=unq(x); p=index(x,":"); if (p<2) fail(ln, "entry is not name:kind: " x); add(ln, substr(x,1,p-1), substr(x,p+1)) }
function setkv(ln, key, val) {
    key=trim(key); val=unq(val)
    if (val=="") fail(ln, "empty value for " key)
    if (key=="name") { if (mn!="") fail(ln, "name given twice"); mn=val }
    else if (key=="kind") { if (mk!="") fail(ln, "kind given twice"); mk=val }
    else fail(ln, "unknown key in an aliases entry: " key)
}
function pairs(ln, x,   m, j, p, prt) {
    m=split(x, prt, ","); for (j=1; j<=m; j++) { p=index(prt[j],":"); if (p<2) fail(ln, "pair without a key: " prt[j]); setkv(ln, substr(prt[j],1,p-1), substr(prt[j],p+1)) }
}
function flush() {
    if (!inmap) return
    ln=mline; inmap=0
    if (mn=="") fail(ln, "mapping entry without name")
    if (mk=="") fail(ln, "mapping entry without kind")
    add(ln, mn, mk); mn=""; mk=""
}
function item(ln, x) {
    x=trim(x)
    if (x=="") fail(ln, "empty sequence item")
    if (x ~ /^\{/) { if (x !~ /\}$/) fail(ln, "flow mapping must open and close on one line"); inmap=1; mline=ln; mn=""; mk=""; pairs(ln, substr(x,2,length(x)-2)); flush(); return }
    if (x ~ /^(name|kind)[ \t]*:/) { inmap=1; mline=ln; mn=""; mk=""; pairs(ln, x); return }
    scalar(ln, x)
}
mode=="env" {
    envrec = envrec (NR>1 ? " " : "") $0
    next
}
{
    line=$0; sub(/\r$/,"",line)
    if (NR==1 && substr(line,1,3)=="\357\273\277") { line=substr(line,4); if (line ~ /^aliases[ \t]*:/) fail(NR, "an aliases key after a UTF-8 byte-order mark") }
    if (line ~ /^[ \t]*#/ || line ~ /^[ \t]*$/) next
    sub(/[ \t]+#.*$/,"",line)
    if (line ~ /^[^ \t]/) {                                   # column 0
        if (state==1 && line ~ /^-([ \t]|$)/) { flush(); itemind=0; x=line; sub(/^-/,"",x); item(NR, x); next }
        if (state==1) { flush(); state=2 }   # ANY column-0 line (a key such as excluded-list:, ---, ...) ends the block
        if (line ~ /^("aliases"|\047aliases\047)[ \t]*:/ || line ~ /^\?[ \t]*("|\047)?aliases/) fail(NR, "an aliases key in an unsupported spelling (quoted or explicit-key form)")
        if (line ~ /^aliases[ \t]*:/) {
            if (seenhdr) fail(NR, "a second top-level aliases: key")
            seenhdr=1; hdrline=NR; rest=line; sub(/^aliases[ \t]*:/,"",rest); rest=trim(rest)
            if (rest=="") { state=1; next }
            if (rest ~ /^\[.*\]$/) {
                inner=substr(rest,2,length(rest)-2); if (trim(inner)=="") fail(NR, "empty aliases list")
                m=split(inner, parts, ","); for (j=1; j<=m; j++) { if (trim(parts[j])=="") fail(NR, "empty flow-list entry"); scalar(NR, parts[j]) }
                state=2; next
            }
            if (rest ~ /^\[/) fail(NR, "flow list must open and close on the header line")
            fail(NR, "aliases: must be followed by a block sequence or a one-line flow list")
        }
        next
    }
    if (state!=1) { if (line ~ /^[ \t]+aliases[ \t]*:/) fail(NR, "aliases: is only valid as a top-level key"); next }
    if (line ~ /^[ ]*\t/) fail(NR, "tab in indentation (YAML forbids tabs)")
    ind=match(line, /[^ ]/)-1; body=substr(line, ind+1)
    if (body ~ /^-([ \t]|$)/) { flush(); itemind=ind; x=body; sub(/^-/,"",x); item(NR, x); next }
    if (inmap && ind>itemind && body ~ /^[A-Za-z0-9_-]+[ \t]*:/) { p=index(body,":"); setkv(NR, substr(body,1,p-1), substr(body,p+1)); next }
    fail(NR, "not a sequence item or a name/kind continuation: " trim(body))
}
END {
    if (bad) exit 3
    if (mode=="env") {
        x=envrec; gsub(/,/," ",x); gsub(/[\t\r\n]/," ",x)
        if (trim(x)=="") fail(1, "the value is blank")
        m=split(trim(x), toks, / +/)
        for (j=1; j<=m; j++) { if (index(toks[j],":")<2) fail(1, "entry without :kind: " toks[j]); scalar(1, toks[j]) }
        if (bad) exit 3
        for (i=1; i<=cnt; i++) print outv[i]
        exit 0
    }
    if (state==1) flush()
    if (bad) exit 3
    if (seenhdr && cnt==0) { printf "roster: config aliases block rejected (line %d): aliases block has no entries\n", hdrline > "/dev/stderr"; exit 3 }
    if (!seenhdr) exit 4
    for (i=1; i<=cnt; i++) print outv[i]
}
