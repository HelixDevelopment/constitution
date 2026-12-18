cbg_validate_waiver() {
    f=x.sh
    # a comment line, then a case with an alternation arm
    case "$f" in
        *.sh|*.py)
            echo control_needle_ABSENT mechanism_NEVER_OBSERVED_REFUSING ;;
    esac
}
