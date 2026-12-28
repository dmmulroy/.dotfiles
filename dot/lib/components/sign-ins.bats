#!/usr/bin/env bats
# What each component reports as still needing a person, with its CLI stubbed.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test
    __command_exists() { return 0; }
    # Stubs are functions, which exec cannot run.
    __run_with_time_limit() { shift; "$@"; }
    TAILSCALE_APP="$DOT_TEST_TMP"
    ONEPASSWORD_APP="$DOT_TEST_TMP"
}

teardown() {
    cleanup_dot_test
}

@test "Tailscale: sign in, then approval, then nothing" {
    local state=""
    __tailscale_backend_state() { echo "$state"; }
    [[ "$(component_tailscale_pending)" == *"sign in" ]]
    state=NeedsMachineAuth
    [[ "$(component_tailscale_pending)" == *"approve this Mac"* ]]
    state=Running
    [ -z "$(component_tailscale_pending)" ]
    state=Stopped
    [ -z "$(component_tailscale_pending)" ]
}

@test "1Password: pending until op lists an account" {
    op() { :; }
    [[ "$(component_onepassword_pending)" == "sign in"* ]]
    op() { echo "my.1password.com  me@example.com"; }
    [ -z "$(component_onepassword_pending)" ]
}

@test "Cua Driver: names the permissions that are off" {
    cua-driver() { printf '%s\n' "Accessibility (use your mouse):  ❌ off" "Screen Recording (see your screen): ❌ off" "Next: run it"; }
    [ "$(component_cua_driver_pending)" = "allow Accessibility and Screen Recording for CuaDriver" ]
    cua-driver() { printf '%s\n' "Accessibility (use your mouse):  ✅ on" "Screen Recording (see your screen): ✅ on"; }
    [ -z "$(component_cua_driver_pending)" ]
}

@test "GitHub key: a refusal is pending, being offline is not" {
    mkdir -p "$(dirname "$GITHUB_PRIVATE_KEY_PATH")"
    touch "$GITHUB_PRIVATE_KEY_PATH"
    __github_ssh_greeting() { echo "git@github.com: Permission denied (publickey)."; }
    [ -n "$(component_ssh_key_pending)" ]
    __github_ssh_greeting() { echo "ssh: Could not resolve hostname github.com"; }
    [ -z "$(component_ssh_key_pending)" ]
}
