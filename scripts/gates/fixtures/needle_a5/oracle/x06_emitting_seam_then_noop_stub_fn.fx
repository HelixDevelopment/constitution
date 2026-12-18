cbg_validate_waiver() {
  echo control_needle_ABSENT_mechanism_NEVER_OBSERVED_REFUSING
}
function install_noop_stub {
  cbg_validate_waiver() { :; }
}
