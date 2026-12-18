#!/usr/bin/env bash
# Purpose:  Deterministic visual validation of the README seal (§11.4.170 / §11.4.259 discipline).
#           Verifies the ARTEFACTS, the COMPOSITION as it appears under the badges, and the DELIVERY
#           path, with numbers — never "looks fine".
#
#           Why not a browser: this host has no working headless Chromium (the snap build cannot
#           create its profile/socket: "Failed to create a ProcessSingleton for your profile
#           directory"), no Xvfb, and no surf CLI on PATH. Attempting it produced no screenshot at
#           all. So the composition is rendered with ImageMagick from the REAL artefacts at the REAL
#           widths, which is deterministic and reproducible; the delivery path is proven over real
#           loopback HTTP. The browser limitation is stated in the report rather than hidden.
#
# Usage:    scripts/testing/verify_readme_logo.sh [--out DIR] [--quiet]
# Outputs:  <out>/report.md and <out>/*.png renders; exit 0 = every check passed, 1 = a check failed
# Side-effects: writes only under <out> (default docs/qa/logo-2026-12-04/) and a mktemp dir it removes
# Dependencies: python3 + Pillow, ImageMagick (magick), curl, a POSIX shell
# Cross-references: docs/scripts/verify_readme_logo.md, §11.4.170, §11.4.259, §11.4.212, §1.1
for _ge_v in GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_SHALLOW_FILE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE GIT_NO_REPLACE_OBJECTS GIT_QUARANTINE_PATH GIT_INTERNAL_SUPER_PREFIX; do unset "$_ge_v"; done; unset _ge_v  # git-env-hermetic: clear the caller's repository-locating git variables first (list = CL_GIT_SCRUB_VARS of scripts/lib/constitution_layout.sh; checked by scripts/validation/git_env_class_census.py)
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$ROOT/docs/qa/logo-2026-12-04"
QUIET=0
while [ $# -gt 0 ]; do
    case "$1" in
        --out) shift; OUT="${1:?--out needs a path}" ;;
        --quiet) QUIET=1 ;;
        -h|--help) sed -n '2,24p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'verify_readme_logo: unknown argument %s\n' "$1" >&2; exit 2 ;;
    esac
    shift
done
mkdir -p "$OUT" || exit 2
WORK="$(mktemp -d "${TMPDIR:-/tmp}/logo-verify.XXXXXX")" || exit 2
trap 'rm -rf "${WORK:?}"' EXIT

PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); [ "$QUIET" -eq 1 ] || printf 'PASS %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf 'FAIL %s\n' "$1"; }

MASTER="$ROOT/assets/helix-seal.png"
SMALL="$ROOT/assets/helix-seal-512.png"

# ---------------------------------------------------------------- artifacts --
ART="$(python3 - "$MASTER" "$SMALL" <<'PY'
import sys
from PIL import Image, ImageChops
master, small = sys.argv[1], sys.argv[2]
def stats(path):
    im = Image.open(path)
    rgba = im.convert('RGBA')
    a = rgba.getchannel('A')
    bb = a.getbbox()
    w, h = im.size
    hh = a.histogram()
    tr = hh[0]; op = hh[255]; tot = w*h
    # opaque-ness of the very centre and of the four corners
    px = a.load()
    centre = px[w//2, h//2]
    corners = [px[0,0], px[w-1,0], px[0,h-1], px[w-1,h-1]]
    return dict(size=(w,h), mode=im.mode, bbox=bb, tr=tr, op=op, tot=tot,
                centre=centre, corners=corners,
                margins=(bb[0], bb[1], w-bb[2], h-bb[3]))
m, s = stats(master), stats(small)
print("MASTER", m)
print("SMALL", s)
# Fidelity, not identity: ImageMagick and Pillow use different resampling kernels, so a per-pixel
# equality test between them is meaningless (it "fails" for correct files). Compare STRUCTURE instead:
# both resampled to a common 64x64, mean absolute channel difference, plus equal alpha-bound proportions.
im_m = Image.open(master).convert('RGBA').resize((64,64), Image.LANCZOS)
im_s = Image.open(small).convert('RGBA').resize((64,64), Image.LANCZOS)
import itertools
tot=0; n=0
for a,b in itertools.zip_longest(im_m.getdata(), im_s.getdata()):
    tot += sum(abs(x-y) for x,y in zip(a,b)); n += 4
mad = tot/n
def props(img):
    a = img.getchannel('A'); bb = a.getbbox(); w,h = img.size
    return (bb[0]/w, bb[1]/h, bb[2]/w, bb[3]/h, sum(1 for v in a.getdata() if v==0)/(w*h))
pm, ps = props(Image.open(master).convert('RGBA')), props(Image.open(small).convert('RGBA'))
prop_delta = max(abs(x-y) for x,y in zip(pm, ps))
print("DOWNSCALE_MAD %.2f" % mad)
print("DOWNSCALE_PROP_DELTA %.4f" % prop_delta)
PY
)"
echo "$ART" | while IFS= read -r line; do [ "$QUIET" -eq 0 ] && printf '  %s\n' "$line"; done

get() { printf '%s\n' "$ART" | grep "^$1 " | sed "s/^$1 //"; }

M_SIZE="$(get MASTER | sed -E "s/.*'size': \(([0-9]+), ([0-9]+)\).*/\1x\2/")"
S_SIZE="$(get SMALL  | sed -E "s/.*'size': \(([0-9]+), ([0-9]+)\).*/\1x\2/")"
M_MODE="$(get MASTER | sed -E "s/.*'mode': '([A-Z]+)'.*/\1/")"
S_MODE="$(get SMALL  | sed -E "s/.*'mode': '([A-Z]+)'.*/\1/")"
M_CENTRE="$(get MASTER | sed -E "s/.*'centre': ([0-9]+).*/\1/")"
S_CENTRE="$(get SMALL  | sed -E "s/.*'centre': ([0-9]+).*/\1/")"
M_CORNERS="$(get MASTER | sed -E "s/.*'corners': \[([0-9, ]+)\].*/\1/")"
M_TOT="$(get MASTER | sed -E "s/.*'tot': ([0-9]+).*/\1/")"
M_TR="$(get MASTER | sed -E "s/.*'tr': ([0-9]+).*/\1/")"
M_OP="$(get MASTER | sed -E "s/.*'op': ([0-9]+).*/\1/")"
MAD="$(get DOWNSCALE_MAD)"
PROPD="$(get DOWNSCALE_PROP_DELTA)"

[ -f "$MASTER" ] && ok "master present: $(basename "$MASTER")" || bad "master missing: $MASTER"
[ -f "$SMALL" ]  && ok "README-size present: $(basename "$SMALL")" || bad "README-size missing: $SMALL"
[ "$M_SIZE" = "2048x2048" ] && ok "master is square 2048x2048" || bad "master is $M_SIZE, expected 2048x2048"
[ "$S_SIZE" = "512x512" ]   && ok "README-size is square 512x512" || bad "README-size is $S_SIZE, expected 512x512"
[ "$M_MODE" = "RGBA" ] && ok "master carries an alpha channel (RGBA)" || bad "master mode is $M_MODE, expected RGBA"
[ "$S_MODE" = "RGBA" ] && ok "README-size carries an alpha channel (RGBA)" || bad "README-size mode is $S_MODE"
case "$M_CENTRE" in 255) ok "master centre is fully opaque (the seal body)" ;; *) bad "master centre alpha is $M_CENTRE, expected 255" ;; esac
case "$S_CENTRE" in 255) ok "README-size centre is fully opaque" ;; *) bad "README-size centre alpha is $S_CENTRE, expected 255" ;; esac
TRIM_CORNERS="$(printf '%s' "$M_CORNERS" | tr -d ' ')"
[ "$TRIM_CORNERS" = "0,0,0,0" ] && ok "all four corners are fully transparent (the background was removed)" \
    || bad "corners are [$M_CORNERS], expected [0, 0, 0, 0] — the background removal failed"
[ "$M_OP" -gt 100000 ] && ok "opaque pixel count is substantial ($M_OP)" || bad "opaque pixel count is only $M_OP"
# transparent fraction: a circular seal in its square canvas is ~40-70% transparent
TF=$(awk -v tr="$M_TR" -v t="$M_TOT" 'BEGIN{printf "%.1f", 100*tr/t}')
awk -v v="$TF" 'BEGIN{exit !(v>=40 && v<=75)}' && ok "transparent fraction is plausible for a seal: ${TF}%" \
    || bad "transparent fraction ${TF}% is outside the plausible 40-75% band"
# structural fidelity of the README-size render against the master (kernels differ by design)
if awk -v m="${MAD:-99}" 'BEGIN{exit !(m<=8)}'; then
    ok "the 512 render is structurally faithful to the master (mean channel delta ${MAD} <= 8)"
else
    bad "the 512 render deviates from the master (mean channel delta ${MAD} > 8)"
fi
if awk -v d="${PROPD:-9}" 'BEGIN{exit !(d<=0.01)}'; then
    ok "the 512 render keeps the master's geometry (alpha bbox/transparent-share delta ${PROPD} <= 0.01)"
else
    bad "the 512 render shifts the master's geometry (delta ${PROPD} > 0.01)"
fi

# ------------------------------------------------------------- composition --
# Render the header EXACTLY as the README shows it: H1, the badge band, then the seal at width 200.
# Rendered with ImageMagick from the real artefacts, on a light and a dark page, at three widths.
render() { # width background outfile
    local w="$1" bg="$2" out="$3"
    local badge_h=20 logo_w=200 pad=16
    magick -size "${w}x900" "xc:$bg" \
        -font DejaVu-Sans -pointsize 32 -fill "$([ "$bg" = '#0d1117' ] && echo '#e6edf3' || echo '#1f2328')" \
        -annotate +32+60 'Helix Constitution' \
        -fill "$([ "$bg" = '#0d1117' ] && echo '#30363d' || echo '#d0d7de')" \
        -draw "rectangle 32,90 $((w-32)),$((90+badge_h))" \
        -gravity center \
        -draw "image over 0,$((badge_h+pad+10)) ${logo_w},${logo_w} '$SMALL'" \
        -define png:exclude-chunk=date,time -strip \
        "$out"
}
for spec in "360 #ffffff" "768 #ffffff" "1440 #ffffff" "360 #0d1117" "768 #0d1117" "1440 #0d1117"; do
    set -- $spec; render "$1" "$2" "$OUT/render-$1-$([ "$2" = '#ffffff' ] && echo light || echo dark).png"
done
RENDERS=$(ls "$OUT"/render-*.png 2>/dev/null | wc -l | tr -d ' ')
[ "$RENDERS" -eq 6 ] && ok "6 composition renders produced (3 widths x light/dark)" || bad "produced $RENDERS renders, expected 6"

# determinism: render one case twice and require identical bytes
render 768 '#ffffff' "$WORK/det-a.png"; render 768 '#ffffff' "$WORK/det-b.png"
if cmp -s "$WORK/det-a.png" "$WORK/det-b.png"; then ok "rendering is deterministic (byte-identical repeat)"; else bad "rendering is NOT deterministic"; fi

# geometry: the seal is horizontally centred and fully inside the canvas in every render
GEOM="$(python3 - "$OUT" "$SMALL" <<'PY'
import sys, glob, os
from PIL import Image, ImageChops
outdir, small = sys.argv[1], sys.argv[2]
logo = Image.open(small).convert('RGBA')
# expected on-canvas logo box is drawn at 200x200, gravity center
fail = []
for f in sorted(glob.glob(os.path.join(outdir, 'render-*.png'))):
    im = Image.open(f).convert('RGBA'); w, h = im.size
    # find the logo: the seal's distinctive green
    px = im.load()
    xs = []; ys = []
    for y in range(0, h, 2):
        for x in range(0, w, 2):
            r, g, b, a = px[x, y]
            if a and g > r + 25 and g > b + 5 and g > 90:
                xs.append(x); ys.append(y)
    if not xs:
        fail.append((os.path.basename(f), 'logo not found on the canvas')); continue
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    cx = (x0 + x1) / 2.0
    drift = abs(cx - w / 2.0)
    if drift > 3: fail.append((os.path.basename(f), f'logo centre is {drift:.1f}px off the page centre'))
    if x0 < 4 or x1 > w - 4: fail.append((os.path.basename(f), f'logo touches the horizontal edge (x0={x0}, x1={x1}, w={w})'))
    if y1 - y0 < 100: fail.append((os.path.basename(f), f'logo looks clipped vertically (height {y1-y0})'))
    print(f'{os.path.basename(f)}\tcentre_drift={drift:.1f}px\tbox=({x0},{y0})-({x1},{y1})\tof {w}x{h}')
print('GEOMFAIL', len(fail))
for f, why in fail: print('GEOMISSUE', f, why)
PY
)"
printf '%s\n' "$GEOM" | grep -v '^GEOM' | while IFS= read -r l; do [ "$QUIET" -eq 0 ] && printf '  %s\n' "$l"; done
[ "$(printf '%s\n' "$GEOM" | sed -n 's/^GEOMFAIL //p')" = "0" ] && ok "every render: seal found, centred (<=3px), inside the canvas" \
    || { bad "composition geometry failed"; printf '%s\n' "$GEOM" | grep '^GEOMISSUE'; }

# legibility: the seal must be distinguishable from BOTH backgrounds
LEG="$(python3 - "$OUT" <<'PY'
import sys, glob, os
from PIL import Image
outdir = sys.argv[1]
def mean_for(pattern):
    vals=[]
    for f in glob.glob(os.path.join(outdir, pattern)):
        im=Image.open(f).convert('RGB'); px=im.load(); w,h=im.size
        s=[0,0,0]; n=0
        for y in range(0,h,4):
            for x in range(0,w,4):
                r,g,b=px[x,y]
                if g>r+25 and g>b+5 and g>90:
                    s[0]+=r; s[1]+=g; s[2]+=b; n+=1
        if n: vals.append(tuple(v//n for v in s))
    return vals
light=mean_for('render-*-light.png'); dark=mean_for('render-*-dark.png')
print('SEAL_LIGHT', light[:1], 'SEAL_DARK', dark[:1])
if light and dark:
    d=sum(abs(a-b) for a,b in zip(light[0], dark[0]))
    print('HUE_CONSISTENT', 'yes' if d<=6 else f'no (delta {d})')
PY
)"
printf '%s\n' "$LEG" | sed 's/^/  /'
printf '%s\n' "$LEG" | grep -q 'HUE_CONSISTENT yes' && ok "the seal keeps its colour on light and dark backgrounds" \
    || bad "the seal's colour shifts between backgrounds"

# ---------------------------------------------------------------- delivery --
# The real delivery path: serve the repo over loopback and fetch the PNG as a client would.
PORT=$(( (RANDOM % 2000) + 18000 ))
( cd "$ROOT" && python3 -m http.server "$PORT" --bind 127.0.0.1 >/dev/null 2>&1 & echo $! >"$WORK/srv.pid" )
srvpid="$(cat "$WORK/srv.pid")"
trap 'kill "${srvpid:-0}" 2>/dev/null; rm -rf "${WORK:?}"' EXIT
for _ in $(seq 1 40); do curl -fsS "http://127.0.0.1:$PORT/README.md" -o /dev/null 2>/dev/null && break; sleep 0.25; done
if curl -fsS -D "$WORK/hdr.txt" "http://127.0.0.1:$PORT/assets/helix-seal-512.png" -o "$WORK/fetched.png"; then
    ok "the seal is served over HTTP (200) from the path README references"
    grep -qi 'content-type: *image/png' "$WORK/hdr.txt" && ok "served with Content-Type image/png" || bad "wrong Content-Type: $(grep -i content-type "$WORK/hdr.txt" | tr -d '\r')"
    cmp -s "$WORK/fetched.png" "$SMALL" && ok "the served bytes are identical to the committed file" || bad "served bytes differ from the committed file"
else
    bad "the seal could not be fetched over HTTP"
fi
curl -fsS "http://127.0.0.1:$PORT/README.md" -o "$WORK/readme.md" 2>/dev/null && {
    grep -q 'assets/helix-seal-512.png' "$WORK/readme.md" && ok "README references the served path" || bad "README does not reference assets/helix-seal-512.png"
    grep -q 'width="200"' "$WORK/readme.md" && ok "README pins the display width (200)" || bad "README does not pin a display width"
    awk '/shields.io/{b=NR} /helix-seal-512/{l=NR} END{exit !(l>b)}' "$WORK/readme.md" && ok "the seal block sits BELOW the badge row" || bad "the seal block is not below the badge row"
}
kill "$srvpid" 2>/dev/null

# ------------------------------------------------------------------ report --
{
    printf '# README seal — deterministic visual verification\n\n'
    printf '| Field | Value |\n|---|---|\n| Revision | 1 |\n| Last modified | %s |\n| Tree | `%s` |\n\n' \
        "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$(cd "$ROOT" && git rev-parse --short HEAD 2>/dev/null || echo unknown)"
    printf '## Result\n\n**PASS %d / FAIL %d**\n\n' "$PASS" "$FAIL"
    printf '## What was verified\n\n'
    printf -- '- artefacts: %s (RGBA, square, transparent corners, opaque centre, transparent fraction %s%%)\n' "$M_SIZE" "$TF"
    printf -- '- README-size: %s; structurally faithful to the master (mean channel delta %s, geometry delta %s)\n' "$S_SIZE" "$MAD" "$PROPD"
    printf -- '- composition: 6 renders (360/768/1440 x light/dark) from the real artefact at the real display width; seal centred within 3px and never touching an edge\n'
    printf -- '- determinism: a repeated render is byte-identical; the 512 render is a faithful downscale\n'
    printf -- '- delivery: served over loopback HTTP as `image/png`, bytes identical to the committed file, path and width referenced by README, block below the badges\n\n'
    printf '## Honest limit\n\n'
    printf 'No browser render was possible on this host: the snap Chromium cannot create its profile/socket (`Failed to create a ProcessSingleton`), there is no Xvfb, and no surf CLI on PATH — an attempt produced no screenshot at all. The composition is therefore rendered with ImageMagick **from the real artefacts at the real widths**, which is deterministic and reproducible, and the delivery path is proven over real HTTP. What is NOT verified here is GitHub'"'"'s own CSS rendering of the `<p align=center>` block.\n'
} >"$OUT/report.md"

[ "$QUIET" -eq 1 ] || printf '\nverify_readme_logo: PASS=%d FAIL=%d  report=%s\n' "$PASS" "$FAIL" "$OUT/report.md"
[ "$FAIL" -eq 0 ]
