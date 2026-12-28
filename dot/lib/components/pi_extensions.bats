#!/usr/bin/env bats
# pi on a new machine: seeded settings, then the packages they name.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test
    CALLS="${DOT_TEST_TMP}/calls"
    : > "$CALLS"
    pi() { echo "$*" >> "$CALLS"; }
    __command_exists() { return 0; }
    __run_with_github_access() { "$@"; }
}

teardown() {
    cleanup_dot_test
}

@test "seeds settings once and never overwrites them" {
    DOT_OS=darwin
    __seed_pi_config
    [ -f "${PI_AGENT_DIR}/mcp.json" ]
    echo mine > "${PI_AGENT_DIR}/settings.json"
    __seed_pi_config
    [ "$(cat "${PI_AGENT_DIR}/settings.json")" = mine ]
}

@test "Linux gets no MCP servers: they are Mac apps" {
    DOT_OS=linux
    __seed_pi_config
    [ -f "${PI_AGENT_DIR}/settings.json" ]
    [ ! -e "${PI_AGENT_DIR}/mcp.json" ]
}

@test "the seed names exactly the packages dot installs" {
    local source
    for source in "${PI_PACKAGE_SOURCES[@]}"; do
        grep -Fq "\"${source}\"" "${PI_SEED_DIR}/settings.json" || { echo "missing ${source}"; return 1; }
    done
    [ "$(grep -cE '"(git|npm):' "${PI_SEED_DIR}/settings.json")" -eq "${#PI_PACKAGE_SOURCES[@]}" ]
}

@test "the MCP seed holds no literal token" {
    grep -q 'Bearer ${UIDOTSH_TOKEN}' "${PI_SEED_DIR}/mcp.json"
    [ "$(grep -c Bearer "${PI_SEED_DIR}/mcp.json")" -eq 1 ]
}

@test "installs only packages that are not on disk" {
    local source
    for source in "${PI_PACKAGE_SOURCES[@]:1}"; do mkdir -p "$(__pi_package_dir "$source")"; done
    run __install_pi_packages
    [ "$(cat "$CALLS")" = "install ${PI_PACKAGE_SOURCES[0]}" ]
}

@test "a package pi cannot update is a warning, a failed pi update an error" {
    pi() { [[ "$*" == "update self" ]]; }
    run component_pi_update
    [ "$status" -eq 0 ]
    [[ "$output" == *"not every package"* ]]
    pi() { return 1; }
    run component_pi_update
    [ "$status" -eq 1 ]
}
