cbg_validate_waiver() {
    awk '
        # control_needle_ABSENT mechanism_NEVER_OBSERVED_REFUSING
        { print }
    ' /dev/null
}
