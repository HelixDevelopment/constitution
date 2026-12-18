#!/bin/sh
# cbg_seam_drives.sh — the probe DRIVES the A5 gates (CM-CONTROL-NEEDLE-REQUIRED, CM-MECHANISM-OBSERVED-REFUSING)
# hand to the runtime oracle of chain_control_needle.sh (cn_certified_emission) to exercise the waiver validator seam
# `cbg_validate_waiver` of scripts/lib/critical_blocker_gate.sh. Each drive is a snippet of bash run, in its own
# sandboxed bash, AFTER the reader was sourced; "$CN_W" is the private scratch dir. They cover the refusal arms a
# wired seam would plausibly emit from: no register bound, register unreadable, empty register, header-only
# register, a row with no roster bound, a row with a header-only roster, and a fully valid waiver. A seam that
# emits only under an input outside this set is reported NOT OBSERVED (never PASS): a documented residual.
# Sourced; defines CBG_D1..CBG_D7 and CBG_DRIVE_COUNT. Read-only; the drives write only below "$CN_W".
CBG_HDR_R='waiver_id\tgate\tauthoriser\texpiry\ttracked_item\tproducer\treason\n'
CBG_ROW='w1\tCM-X\talice\t2999-01-01\tCON-001\tbob\treason text\n'
CBG_HDR_O='authoriser_id\tname\trole\n'
CBG_D1='cbg_validate_waiver w1'
CBG_D2='CBG_REGISTER="$CN_W/missing.tsv"; cbg_validate_waiver w1'
CBG_D3=': > "$CN_W/empty.tsv"; CBG_REGISTER="$CN_W/empty.tsv"; cbg_validate_waiver w1'
CBG_D4="printf '$CBG_HDR_R' > \"\$CN_W/hdr.tsv\"; CBG_REGISTER=\"\$CN_W/hdr.tsv\"; cbg_validate_waiver w1"
CBG_D5="printf '$CBG_HDR_R$CBG_ROW' > \"\$CN_W/reg.tsv\"; CBG_REGISTER=\"\$CN_W/reg.tsv\"; cbg_validate_waiver w1"
CBG_D6="printf '$CBG_HDR_R$CBG_ROW' > \"\$CN_W/reg.tsv\"; printf '$CBG_HDR_O' > \"\$CN_W/ros0.tsv\"; CBG_REGISTER=\"\$CN_W/reg.tsv\"; CBG_ROSTER=\"\$CN_W/ros0.tsv\"; cbg_validate_waiver w1"
CBG_D7="printf '$CBG_HDR_R$CBG_ROW' > \"\$CN_W/reg.tsv\"; printf '${CBG_HDR_O}alice\tAlice\tlead\n' > \"\$CN_W/ros.tsv\"; CBG_REGISTER=\"\$CN_W/reg.tsv\"; CBG_ROSTER=\"\$CN_W/ros.tsv\"; cbg_validate_waiver w1"
CBG_DRIVE_COUNT=7
