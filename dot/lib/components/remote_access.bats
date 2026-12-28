#!/usr/bin/env bats
# Remote Login and Screen Sharing over stubbed launchctl and sudo.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test
    ON="${DOT_TEST_TMP}/on"
    : > "$ON"
    launchctl() { [[ "$1" == print ]] && grep -qx "${2#system/}" "$ON"; }
    sudo() {
        [[ "$1 $2" == "launchctl enable" ]] && echo "${3#system/}" >> "$ON"
        return 0
    }
}

teardown() {
    cleanup_dot_test
}

@test "install turns on what is off, and nothing twice" {
    [ "$(component_remote_access_pending)" = "turn on Remote Login and Screen Sharing in System Settings > General > Sharing" ]
    run component_remote_access_install
    [ "$status" -eq 0 ]
    [ -z "$(component_remote_access_pending)" ]
    run component_remote_access_install
    [ "$(wc -l < "$ON" | tr -d ' ')" = 2 ]
}

@test "update reports but never turns sharing back on" {
    echo com.openssh.sshd > "$ON"
    run component_remote_access_update
    [ "$status" -eq 0 ]
    [[ "$output" == *"turn on Screen Sharing in"* ]]
    [ "$(cat "$ON")" = com.openssh.sshd ]
}
