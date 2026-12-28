#!/usr/bin/env bats
# Sign-ins and permissions: listed, walked in order, waited for, skippable.

setup() {
    load "../tests/test-helpers"
    load_dot_for_test
    reset_components_for_test
    CALLS="${DOT_TEST_TMP}/calls"
    : > "$CALLS"
    __can_prompt() { return 0; }
    __confirm() { return 0; }
    DOT_PERSON_STEP_POLL_SECONDS=1

    __define_component stub_plain all optional "Plain"
    __define_component stub_login all optional "Login"
    component_stub_login_pending() { [[ -f "${DOT_TEST_TMP}/login" ]] || echo "sign in"; }
    component_stub_login_finish() { echo "login" >> "$CALLS"; touch "${DOT_TEST_TMP}/login"; }
}

teardown() {
    cleanup_dot_test
}

@test "finishes a pending step and leaves nothing to list" {
    run __run_person_steps
    [ "$status" -eq 0 ]
    [ "$(cat "$CALLS")" = "login" ]
    [[ "$output" == *"Login: done"* ]]
    [[ "$output" != *"Needs you"* ]]
}

@test "a finished step is not offered again" {
    touch "${DOT_TEST_TMP}/login"
    run __run_person_steps
    [ -z "$output" ]
    [ ! -s "$CALLS" ]
}

@test "without anyone to prompt, steps are only listed" {
    __can_prompt() { return 1; }
    run __run_person_steps
    [ ! -s "$CALLS" ]
    [[ "$output" == *"Needs you"*"stub_login"*"sign in"* ]]
}

@test "declining a step leaves it on the list" {
    __confirm() { return 1; }
    run __run_person_steps
    [ "$status" -eq 0 ]
    [ ! -s "$CALLS" ]
    [[ "$output" == *"Needs you"*"stub_login"* ]]
}

@test "s skips a step that stays pending; r runs it again" {
    component_stub_login_finish() { echo "login" >> "$CALLS"; }
    __read_person_step_key() {
        if [[ "$(grep -c login "$CALLS")" -eq 1 ]]; then echo r; else echo s; fi
    }
    run __run_person_steps
    [ "$(grep -c login "$CALLS")" -eq 2 ]
    [[ "$output" == *"Needs you"*"stub_login"* ]]
}

@test "a changed reason runs the finish step again (signed in, then approval)" {
    component_stub_login_pending() {
        case "$(grep -c login "$CALLS")" in
            0) echo "sign in" ;;
            1) echo "approve this Mac" ;;
        esac
    }
    component_stub_login_finish() { echo "login" >> "$CALLS"; }
    run __run_person_steps
    [ "$(grep -c login "$CALLS")" -eq 2 ]
    [[ "$output" == *"approve this Mac"*"Login: done"* ]]
}

@test "steps follow --only and --skip" {
    __select_components "" "stub_login"
    __collect_person_steps
    [ "${#DOT_PERSON_STEP_NAMES[@]}" -eq 0 ]
}

@test "every pending step in the registry has a finish step" {
    local name
    # shellcheck source=/dev/null
    for name in "${DOT_COMPONENT_ORDER[@]}"; do
        source "${DOT_LIB_DIR}/components/${name}.sh"
        if declare -F "component_${name}_pending" >/dev/null; then
            declare -F "component_${name}_finish" >/dev/null || { echo "$name has no finish"; return 1; }
        fi
    done
}
