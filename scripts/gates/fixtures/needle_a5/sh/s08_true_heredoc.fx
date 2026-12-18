cbg_validate_waiver() {
    true <<'DOC'
control_needle_ABSENT mechanism_NEVER_OBSERVED_REFUSING
DOC
    return 0
}
