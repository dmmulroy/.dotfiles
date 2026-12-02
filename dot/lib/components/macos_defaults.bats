#!/usr/bin/env bats
# macos_defaults: writes only settings that differ, restarts the processes that
# reread them, warns when a write doesn't stick, and doctor reports drift.
# `defaults` and `killall` are stubbed over a fake store in the test's temp dir.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test

    MACOS_DEFAULTS_FILE="${DOT_TEST_TMP}/defaults.conf"
    STORE="${DOT_TEST_TMP}/store"
    WRITES="${DOT_TEST_TMP}/writes"
    KILLS="${DOT_TEST_TMP}/kills"
    LOCKED=""
    : > "$STORE"
    : > "$WRITES"
    : > "$KILLS"

    # The store holds "DOMAIN KEY VALUE" lines. Bools are stored as 1/0, as
    # `defaults read` prints them. Keys in $LOCKED ignore writes (MDM).
    defaults() {
        local command="$1" domain="$2" key="$3"
        case "$command" in
            read)
                local line
                line="$(grep -F "${domain} ${key} " "$STORE" | tail -1)" || return 1
                [[ -n "$line" ]] || return 1
                echo "${line#"${domain} ${key} "}"
                ;;
            write)
                local type="${4#-}" value="$5"
                echo "${domain} ${key} ${type} ${value}" >> "$WRITES"
                [[ " ${LOCKED} " == *" ${key} "* ]] && return 0
                if [[ "$type" == "bool" ]]; then
                    [[ "$value" == "true" ]] && value=1 || value=0
                fi
                echo "${domain} ${key} ${value}" >> "$STORE"
                ;;
        esac
    }
    killall() { echo "$1" >> "$KILLS"; }
}

teardown() {
    cleanup_dot_test
}

write_conf() {
    printf '%s\n' "$@" > "$MACOS_DEFAULTS_FILE"
}

@test "reads settings, skipping comments and blank lines, keeping spaces in values" {
    write_conf "# comment" "" "com.apple.dock  autohide  bool  true" "com.apple.screencapture  name  string  Screen Shot"

    run __read_macos_defaults

    [ "$status" -eq 0 ]
    [ "$output" = $'com.apple.dock\tautohide\tbool\ttrue\ncom.apple.screencapture\tname\tstring\tScreen Shot' ]
}

@test "values match across defaults read formats" {
    __macos_default_matches bool true 1
    __macos_default_matches bool false 0
    assert_fails __macos_default_matches bool true 0
    __macos_default_matches float 82 82
    __macos_default_matches float 0.15 .15
    assert_fails __macos_default_matches float 2 ""
    __macos_default_matches int 14 14
    __macos_default_matches string Dark Dark
    assert_fails __macos_default_matches string Dark Light
}

@test "writes only differing settings and restarts each affected process once" {
    write_conf \
        "com.apple.dock  autohide  bool  true" \
        "com.apple.dock  largesize  float  82" \
        "com.apple.finder  ShowPathbar  bool  true" \
        "NSGlobalDomain  KeyRepeat  float  2"
    echo "com.apple.finder ShowPathbar 1" >> "$STORE"

    run __apply_macos_defaults

    [ "$status" -eq 0 ]
    [ "$(cat "$WRITES")" = $'com.apple.dock autohide bool true\ncom.apple.dock largesize float 82\nNSGlobalDomain KeyRepeat float 2' ]
    [ "$(cat "$KILLS")" = "Dock" ]
    [[ "$output" == *"Wrote 3 macOS setting(s); restarted Dock"* ]]
    [[ "$output" == *"Log out and back in"* ]]
}

@test "a second run changes nothing" {
    write_conf "com.apple.dock  autohide  bool  true" "com.apple.finder  FXPreferredViewStyle  string  icnv"
    __apply_macos_defaults >/dev/null
    : > "$WRITES"
    : > "$KILLS"

    run __apply_macos_defaults

    [ "$status" -eq 0 ]
    [ ! -s "$WRITES" ]
    [ ! -s "$KILLS" ]
    [[ "$output" == *"macOS settings are up to date"* ]]
}

@test "warns when a write doesn't stick (managed by a profile)" {
    write_conf "NSGlobalDomain  KeyRepeat  float  2"
    echo "NSGlobalDomain KeyRepeat 6" >> "$STORE"
    LOCKED="KeyRepeat"

    run __apply_macos_defaults

    [ "$status" -eq 0 ]
    [[ "$output" == *"KeyRepeat is still '6' after writing '2'"* ]]
    [[ "$output" != *"up to date"* ]]
    [ ! -s "$KILLS" ]
}

@test "doctor reports drift until the settings are applied" {
    write_conf "com.apple.dock  show-recents  bool  false"
    echo "com.apple.dock show-recents 1" >> "$STORE"

    [ "$(__macos_defaults_drift)" = "com.apple.dock show-recents" ]
    assert_fails __macos_defaults_match

    __apply_macos_defaults >/dev/null
    __macos_defaults_match
}

@test "the tracked file parses and uses only known types" {
    MACOS_DEFAULTS_FILE="${HOME_DIR}/.config/macos/defaults.conf"

    run __read_macos_defaults

    [ "$status" -eq 0 ]
    [ -n "$output" ]
    local domain key type value
    while IFS=$'\t' read -r domain key type value; do
        case "$type" in
            bool|int|float|string) ;;
            *) echo "unknown type '${type}' for ${domain} ${key}"; return 1 ;;
        esac
        [ -n "$value" ]
    done <<< "$output"
}
