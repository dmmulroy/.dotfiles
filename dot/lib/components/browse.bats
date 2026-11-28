#!/usr/bin/env bats
# browse component with a stub `browse` and installer, so nothing downloads.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test
    INSTALLER_CALLS="${DOT_TEST_TMP}/installer-calls"
    : > "$INSTALLER_CALLS"
    __run_remote_installer() { echo "$*" >> "$INSTALLER_CALLS"; }
}

teardown() {
    cleanup_dot_test
}

stub_browse() {
    BROWSE_PAIR_OUTPUT="$1"
    browse() { [[ "$*" == "pair --list" ]] && printf '%s\n' "$BROWSE_PAIR_OUTPUT"; }
    __command_exists() { [[ "$1" == browse ]] || command -v "$1" >/dev/null 2>&1; }
}

@test "install runs the installer for the binary only" {
    __command_exists() { return 1; }
    run component_browse_install
    [ "$status" -eq 0 ]
    [ "$(cat "$INSTALLER_CALLS")" = "${BROWSE_INSTALL_URL} bash --no-setup" ]
}

@test "install and update leave an installed browse alone (it updates itself)" {
    stub_browse "No paired browsers. Run \`browse pair\` for a code."
    run component_browse_install
    [ "$status" -eq 0 ]
    run component_browse_update
    [ "$status" -eq 0 ]
    [ ! -s "$INSTALLER_CALLS" ]
}

@test "paired browser check reads browse pair --list" {
    stub_browse "No paired browsers. Run \`browse pair\` for a code."
    assert_fails __browse_has_paired_browser
    stub_browse "helium-work  paired 2026-11-28"
    __browse_has_paired_browser
}

@test "check warns on macOS when no browser is paired" {
    stub_browse "No paired browsers. Run \`browse pair\` for a code."
    DOT_OS=darwin
    run component_browse_check
    [ "$status" -eq 0 ]
    [[ "$output" == *"browse has a paired browser"* ]]
    [[ "$output" == *"browse install --agent none"* ]]
}
