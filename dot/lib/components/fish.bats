#!/usr/bin/env bats
# Default shell detection reads the account database, not a stale $SHELL.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test
    mkdir -p "${DOT_TEST_TMP}/bin"
    FISH="${DOT_TEST_TMP}/bin/fish"
    printf '#!/bin/sh\n' > "$FISH"
    chmod +x "$FISH"
    PATH="${DOT_TEST_TMP}/bin:${PATH}"
    LOGIN_SHELL="$FISH"
    dscl() { echo "UserShell: ${LOGIN_SHELL}"; }
    getent() { echo "me:x:1:1::/home/me:${LOGIN_SHELL}"; }
}

teardown() {
    cleanup_dot_test
}

@test "fish is the default shell even while SHELL is still the old one" {
    local os
    for os in darwin linux; do
        DOT_OS="$os" SHELL=/bin/zsh __fish_is_default_shell
    done
}

@test "fish is not the default when the account uses another shell" {
    LOGIN_SHELL=/bin/sh
    SHELL="$FISH" assert_fails __fish_is_default_shell
}
