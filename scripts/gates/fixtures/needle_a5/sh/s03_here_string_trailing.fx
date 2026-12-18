cbg_validate_waiver() {
    read -r a b <<< "$1"
    echo ok # control_needle_ABSENT mechanism_NEVER_OBSERVED_REFUSING
}
