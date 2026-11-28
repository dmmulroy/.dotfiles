#!/usr/bin/env bats
# Trait library component against a throwaway HOME, a local "remote" repository,
# and a stub pnpm, so nothing touches GitHub or the real ~/Code.

setup() {
    load "../../tests/test-helpers"
    DOT_TEST_TMP_REMOTE="$(mktemp -d)"
    export TRAIT_LIBRARY_REMOTE="${DOT_TEST_TMP_REMOTE}/trait-library"
    git init --quiet -b main "$TRAIT_LIBRARY_REMOTE"
    git -C "$TRAIT_LIBRARY_REMOTE" config user.email test@example.com
    git -C "$TRAIT_LIBRARY_REMOTE" config user.name Test
    mkdir -p "${TRAIT_LIBRARY_REMOTE}/cli/bin"
    printf '#!/bin/sh\necho "traitlib v0.0.0"\n' > "${TRAIT_LIBRARY_REMOTE}/cli/bin/traitlib.ts"
    chmod +x "${TRAIT_LIBRARY_REMOTE}/cli/bin/traitlib.ts"
    echo "lockfileVersion: '9.0'" > "${TRAIT_LIBRARY_REMOTE}/pnpm-lock.yaml"
    git -C "$TRAIT_LIBRARY_REMOTE" add .
    git -C "$TRAIT_LIBRARY_REMOTE" commit --quiet -m seed
    load_dot_for_test
    TRAIT_LIBRARY_DIR="${HOME}/Code/personal/trait-library"
    TRAITLIB_LINK="${HOME}/.local/bin/traitlib"
    PNPM_CALLS="${DOT_TEST_TMP}/pnpm-calls"
    : > "$PNPM_CALLS"
    pnpm() { echo "$*" >> "$PNPM_CALLS"; mkdir -p node_modules; }
}

teardown() {
    cleanup_dot_test
    rm -rf "$DOT_TEST_TMP_REMOTE"
}

@test "install clones the library, installs its dependencies, and links traitlib" {
    run component_trait_library_install
    [ "$status" -eq 0 ]
    [ -d "${TRAIT_LIBRARY_DIR}/.git" ]
    [ "$(cat "$PNPM_CALLS")" = "install --frozen-lockfile" ]
    [ "$(readlink "$TRAITLIB_LINK")" = "${TRAIT_LIBRARY_DIR}/cli/bin/traitlib.ts" ]
    [ "$("$TRAITLIB_LINK" --version)" = "traitlib v0.0.0" ]
}

@test "install is safe to run again: no second clone or dependency install" {
    component_trait_library_install
    run component_trait_library_install
    [ "$status" -eq 0 ]
    [[ "$output" == *"already cloned"* ]]
    [ "$(wc -l < "$PNPM_CALLS" | tr -d ' ')" = "1" ]
}

@test "update fast-forwards the checkout and reinstalls only when the lockfile changed" {
    component_trait_library_install
    echo "new trait" > "${TRAIT_LIBRARY_REMOTE}/core.md"
    git -C "$TRAIT_LIBRARY_REMOTE" add core.md
    git -C "$TRAIT_LIBRARY_REMOTE" commit --quiet -m "add trait"

    run component_trait_library_update
    [ "$status" -eq 0 ]
    [ -f "${TRAIT_LIBRARY_DIR}/core.md" ]
    [ "$(wc -l < "$PNPM_CALLS" | tr -d ' ')" = "1" ]

    echo "lockfileVersion: '9.1'" > "${TRAIT_LIBRARY_REMOTE}/pnpm-lock.yaml"
    git -C "$TRAIT_LIBRARY_REMOTE" commit --quiet -am "bump lock"
    run component_trait_library_update
    [ "$status" -eq 0 ]
    [ "$(wc -l < "$PNPM_CALLS" | tr -d ' ')" = "2" ]
}

@test "the link never replaces a regular file at ~/.local/bin/traitlib" {
    mkdir -p "$(dirname "$TRAITLIB_LINK")"
    echo "mine" > "$TRAITLIB_LINK"
    run component_trait_library_install
    [ "$status" -eq 1 ]
    [ "$(cat "$TRAITLIB_LINK")" = "mine" ]
}

@test "a directory that is not a checkout is left alone" {
    mkdir -p "$TRAIT_LIBRARY_DIR"
    echo "notes" > "${TRAIT_LIBRARY_DIR}/notes.txt"
    run component_trait_library_install
    [ "$status" -eq 1 ]
    [[ "$output" == *"not a git checkout"* ]]
    [ "$(cat "${TRAIT_LIBRARY_DIR}/notes.txt")" = "notes" ]
}

@test "check passes after install and warns, without failing, before it" {
    run component_trait_library_check
    [ "$status" -eq 0 ]
    [[ "$output" == *"⚠"* ]]

    component_trait_library_install
    run component_trait_library_check
    [ "$status" -eq 0 ]
    [[ "$output" != *"⚠"* ]]
}
