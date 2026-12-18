cbg_validate_waiver() {
    read -r a b <<< "$1"
    return 0
}
other() {
    echo "control_needle_ABSENT mechanism_NEVER_OBSERVED_REFUSING"
}
