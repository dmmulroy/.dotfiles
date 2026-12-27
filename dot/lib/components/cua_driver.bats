#!/usr/bin/env bats
# Cua Driver skill sync: the upstream pack is copied into the repo skill, our
# local files survive, and SKILL.md gets the LOCAL.md pointer once.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test

    DOTFILES_DIR="${DOT_TEST_TMP}/repo"
    DEST="${DOTFILES_DIR}/home/.agents/skills/cua-driver"
    PACK="${DOT_TEST_TMP}/pack"
    mkdir -p "$DEST" "$PACK"

    printf -- '---\nname: cua-driver\nmetadata:\n  version: 1.2.3 # x-release-please-version\n---\n\n# cua-driver\n\nOperate one target.\n\n## Efficient loop\n' > "${PACK}/SKILL.md"
    echo "new macos" > "${PACK}/MACOS.md"

    echo "ours" > "${DEST}/LOCAL.md"
    echo "license" > "${DEST}/LICENSE.md"
    echo "old macos" > "${DEST}/MACOS.md"
    echo "dropped upstream" > "${DEST}/OLD.md"
}

teardown() {
    cleanup_dot_test
}

@test "copies the pack, keeps local files, drops files upstream removed" {
    run __cua_driver_copy_skill_pack "$PACK"
    [ "$status" -eq 0 ]
    [ "$(cat "${DEST}/MACOS.md")" = "new macos" ]
    [ "$(cat "${DEST}/LOCAL.md")" = "ours" ]
    [ "$(cat "${DEST}/LICENSE.md")" = "license" ]
    [ ! -e "${DEST}/OLD.md" ]
}

@test "injects the LOCAL.md pointer once, right after the heading" {
    __cua_driver_copy_skill_pack "$PACK"
    __cua_driver_copy_skill_pack "$PACK"

    [ "$(grep -c '^## Dotfiles integration' "${DEST}/SKILL.md")" -eq 1 ]
    run sed -n '7,9p' "${DEST}/SKILL.md"
    [ "${lines[0]}" = "# cua-driver" ]
    [ "${lines[1]}" = "## Dotfiles integration — read first" ]
    grep -q '^Operate one target.$' "${DEST}/SKILL.md"
    [ "$(sed -n 4p "${DEST}/SKILL.md")" = "  version: 1.2.3 # x-release-please-version" ]
}

@test "fails without SKILL.md and leaves the repo skill alone" {
    rm "${PACK}/SKILL.md"
    run __cua_driver_copy_skill_pack "$PACK"
    [ "$status" -eq 1 ]
    [ -e "${DEST}/OLD.md" ]
}

@test "doctor: skill version must match the binary" {
    __cua_driver_copy_skill_pack "$PACK"
    cua-driver() { echo "cua-driver 1.2.3"; }
    __cua_driver_skill_matches_binary
    cua-driver() { echo "cua-driver 9.9.9"; }
    assert_fails __cua_driver_skill_matches_binary
}

@test "the installer gets only flags upstream still accepts" {
    __run_remote_installer() { echo "$*"; }
    run __cua_driver_run_installer
    [ "$status" -eq 0 ]
    [ "$output" = "${CUA_DRIVER_INSTALL_URL} bash --no-permissions --no-modify-path" ]
}
