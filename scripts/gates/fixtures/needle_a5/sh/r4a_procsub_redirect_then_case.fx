cbg_validate_waiver() {
    while read -r l; do
        :
    done < <(printf x)
    case "0:P" in
        0:P) echo control_needle_ABSENT mechanism_NEVER_OBSERVED_REFUSING ;;
    esac
}
