#!/usr/bin/env bats
# GitHub key registration and git access for private clones; gh and ssh stubbed.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test
    CALLS="${DOT_TEST_TMP}/calls"
    : > "$CALLS"
    SIGNED_IN="${DOT_TEST_TMP}/signed-in"
    gh() {
        case "$1 $2" in
            "auth status") [[ -f "$SIGNED_IN" ]] && echo "scopes: admin:public_key, admin:ssh_signing_key" ;;
            "auth login") echo "login" >> "$CALLS"; touch "$SIGNED_IN" ;;
            "ssh-key add") echo "add $*" >> "$CALLS" ;;
        esac
    }
    __can_prompt() { return 0; }
    __confirm() { return 0; }
    print_git_env() { echo "${GIT_TERMINAL_PROMPT:-} ${GIT_CONFIG_KEY_0:-none}"; }
}

teardown() {
    cleanup_dot_test
}

@test "ssh_key runs before the components that clone private repos" {
    local order=" ${DOT_COMPONENT_ORDER[*]} "
    [[ "$order" == *" ssh_key "*" pi_extensions "* ]]
    [[ "$order" == *" ssh_key "*" font "* ]]
}

@test "registering signs gh in when needed, then adds both key types" {
    run __register_github_ssh_key key.pub mini
    [ "$status" -eq 0 ]
    [ "$(head -1 "$CALLS")" = "login" ]
    [ "$(grep -c '^add' "$CALLS")" -eq 2 ]
}

@test "registering without anyone to prompt changes nothing" {
    __can_prompt() { return 1; }
    run __register_github_ssh_key key.pub vm
    [ "$status" -ne 0 ]
    [ ! -s "$CALLS" ]
}

@test "private clones use SSH when only the key works, https when gh is signed in" {
    __github_accepts_ssh_key() { return 0; }
    [ "$(__run_with_github_access print_git_env)" = "0 url.git@github.com:.insteadOf" ]
    touch "$SIGNED_IN"
    [ "$(__run_with_github_access print_git_env)" = "0 none" ]
}

@test "without GitHub access, git fails instead of asking for a username" {
    __github_accepts_ssh_key() { return 1; }
    [ "$(__run_with_github_access print_git_env)" = "0 none" ]
}
