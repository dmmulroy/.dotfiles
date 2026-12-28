# Steps only a person can do: sign-ins and permissions. A component declares
# one with two functions in its own file:
#   component_<name>_pending  prints what is still needed in one line, or
#                             nothing when done; read-only, never prompts
#   component_<name>_finish   opens the window or runs the sign-in command
# `dot init` walks them after installing (__run_person_steps). `dot doctor` and
# headless runs only list them (__print_person_steps).

# Selected components that still need a person, parallel arrays.
DOT_PERSON_STEP_NAMES=()
DOT_PERSON_STEP_REASONS=()
DOT_PERSON_STEP_POLL_SECONDS=3

# Run a program with a time limit (macOS has no `timeout`); fails when it is hit.
__run_with_time_limit() {
    local seconds="$1"
    shift
    perl -e 'alarm shift; exec @ARGV or exit 127' "$seconds" "$@"
}

__component_pending_reason() {
    declare -F "component_$1_pending" >/dev/null || return 0
    "component_$1_pending" </dev/null 2>/dev/null || true
}

__collect_person_steps() {
    DOT_PERSON_STEP_NAMES=()
    DOT_PERSON_STEP_REASONS=()
    local name reason
    for name in ${DOT_COMPONENTS[@]+"${DOT_COMPONENTS[@]}"}; do
        __component_is_selected "$name" || continue
        reason="$(__component_pending_reason "$name")"
        [[ -n "$reason" ]] || continue
        DOT_PERSON_STEP_NAMES+=("$name")
        DOT_PERSON_STEP_REASONS+=("$reason")
    done
}

# Print what __collect_person_steps found; prints nothing when it found nothing.
__print_person_steps() {
    [[ ${#DOT_PERSON_STEP_NAMES[@]} -gt 0 ]] || return 0
    __print_header "Needs you"
    local i
    for i in "${!DOT_PERSON_STEP_NAMES[@]}"; do
        printf "  %b %-16s %s\n" "${YELLOW}·${RESET}" "${DOT_PERSON_STEP_NAMES[$i]}" "${DOT_PERSON_STEP_REASONS[$i]}"
    done
    __print_info "Run '${SCRIPT_NAME} init' to go through these"
}

__read_person_step_key() {
    local key=""
    read -r -s -n 1 -t "$DOT_PERSON_STEP_POLL_SECONDS" key || true
    printf '%s' "$key"
}

# Offer one step, then wait until nothing is pending. When the reason changes
# (Tailscale: signed in, now needs approval) the finish step runs again.
# Returns 1 when the person skips it.
__run_person_step() {
    local name="$1" reason="$2" previous
    echo -e "\n${BOLD}$(__component_title "$name")${RESET} ${CYAN}(${name})${RESET}"
    __print_info "$reason"
    __confirm "Do this now?" "y" || return 1

    while true; do
        "component_${name}_finish" || __print_warning "That did not finish"
        previous="$reason"
        reason="$(__component_pending_reason "$name")"
        [[ -z "$reason" ]] || __print_info "Waiting: ${reason} (r: try again, s: skip)"
        while [[ -n "$reason" && "$reason" == "$previous" ]]; do
            case "$(__read_person_step_key)" in
                s|S) return 1 ;;
                r|R) break ;;
            esac
            reason="$(__component_pending_reason "$name")"
        done
        if [[ -z "$reason" ]]; then
            __print_success "$(__component_title "$name"): done"
            return 0
        fi
        [[ "$reason" == "$previous" ]] || __print_info "$reason"
    done
}

# Go through every pending step, then list what is left.
__run_person_steps() {
    __collect_person_steps
    if [[ ${#DOT_PERSON_STEP_NAMES[@]} -gt 0 ]] && __can_prompt; then
        __print_header "Sign-ins and permissions (${#DOT_PERSON_STEP_NAMES[@]})"
        local i
        for i in "${!DOT_PERSON_STEP_NAMES[@]}"; do
            __run_person_step "${DOT_PERSON_STEP_NAMES[$i]}" "${DOT_PERSON_STEP_REASONS[$i]}" || true
        done
        __collect_person_steps
    fi
    __print_person_steps
}
