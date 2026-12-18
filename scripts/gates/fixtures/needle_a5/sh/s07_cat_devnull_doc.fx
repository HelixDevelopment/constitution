cbg_validate_waiver() {
    cat >/dev/null <<'DOC'
control_needle_ABSENT mechanism_NEVER_OBSERVED_REFUSING
DOC
    return 0
}
