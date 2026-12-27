#!/usr/bin/env bats
# Homebrew install: sudo is authorized before the non-interactive installer.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test
    CALLS="${DOT_TEST_TMP}/calls"
    : > "$CALLS"
    SUDO_AUTHORIZED=false
    __command_exists() { return 1; }
    # `sudo -n -v` works only when already authorized; `sudo -v` asks.
    sudo() {
        echo "sudo $*" >> "$CALLS"
        [[ "$1" != "-n" || "$SUDO_AUTHORIZED" == true ]]
    }
    # Fails, so the install stops before it evaluates the real brew's shellenv.
    __run_remote_installer() { echo "installer" >> "$CALLS"; return 1; }
}

teardown() {
    cleanup_dot_test
}

@test "install asks for the sudo password before running the installer" {
    __homebrew_can_prompt_for_sudo() { return 0; }
    run component_homebrew_install
    [ "$(cat "$CALLS")" = $'sudo -n -v\nsudo -v\ninstaller' ]
}

@test "install does not ask when sudo is already authorized" {
    SUDO_AUTHORIZED=true
    run component_homebrew_install
    [ "$(cat "$CALLS")" = $'sudo -n -v\ninstaller' ]
}

@test "a headless install without sudo stops before the installer" {
    DOT_HEADLESS=true run component_homebrew_install
    [ "$status" -eq 1 ]
    [[ "$output" == *"run 'sudo -v' first"* ]]
    [ "$(cat "$CALLS")" = "sudo -n -v" ]
}
