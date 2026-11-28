#!/usr/bin/env bats
# Remote skills update: a stub vpx stands in for the skills CLI, so nothing
# touches GitHub, the real repo, or the real ~/.agents.

setup() {
    load "../../tests/test-helpers"
    load_dot_for_test

    DOTFILES_DIR="${DOT_TEST_TMP}/repo"
    SKILLS="${DOTFILES_DIR}/home/.agents/skills"
    LOCK="${DOTFILES_DIR}/home/.agents/.skill-lock.json"
    VPX_CALLS="${DOT_TEST_TMP}/vpx-calls"
    : > "$VPX_CALLS"
    mkdir -p "${SKILLS}/alpha" "${SKILLS}/beta" "${SKILLS}/cua-driver" "${SKILLS}/mine"
    echo "alpha v1" > "${SKILLS}/alpha/SKILL.md"
    echo "beta v1" > "${SKILLS}/beta/SKILL.md"
    echo "cua" > "${SKILLS}/cua-driver/SKILL.md"
    echo "local" > "${SKILLS}/mine/SKILL.md"
    cat > "$LOCK" <<'EOF'
{"version":3,"skills":{"alpha":{"skillFolderHash":"a1"},"beta":{"skillFolderHash":"b1"},"cua-driver":{"skillFolderHash":"c1"}}}
EOF

    # The live stow link the CLI must never replace.
    mkdir -p "${HOME}/.agents/skills"
    ln -s "${SKILLS}/alpha" "${HOME}/.agents/skills/alpha"

    # Stub skills CLI: updates alpha (new file, dropped file) and its lock entry.
    vpx() {
        echo "HOME=${HOME} $*" >> "$VPX_CALLS"
        [[ "${VPX_FAIL:-}" == 1 ]] && return 1
        echo "alpha v2" > "${HOME}/.agents/skills/alpha/SKILL.md"
        echo "extra" > "${HOME}/.agents/skills/alpha/EXTRA.md"
        jq '.skills.alpha.skillFolderHash = "a2"' "${HOME}/.agents/.skill-lock.json" > "${HOME}/lock.tmp"
        mv "${HOME}/lock.tmp" "${HOME}/.agents/.skill-lock.json"
    }
    export -f vpx
    export VPX_CALLS
}

teardown() {
    cleanup_dot_test
}

@test "updates lock skills except cua-driver against a scratch HOME" {
    run component_remote_skills_update
    [ "$status" -eq 0 ]
    [ "$(wc -l < "$VPX_CALLS" | tr -d ' ')" = "1" ]
    [[ "$(cat "$VPX_CALLS")" == *"skills update --global --yes alpha beta" ]]
    [[ "$(cat "$VPX_CALLS")" != "HOME=${HOME} "* ]]
    [[ "$output" == *"Remote skills changed (alpha)"* ]]
}

@test "copies updated skills and the lock file back into the repo" {
    component_remote_skills_update
    [ "$(cat "${SKILLS}/alpha/SKILL.md")" = "alpha v2" ]
    [ "$(cat "${SKILLS}/alpha/EXTRA.md")" = "extra" ]
    [ "$(cat "${SKILLS}/beta/SKILL.md")" = "beta v1" ]
    [ "$(cat "${SKILLS}/cua-driver/SKILL.md")" = "cua" ]
    [ "$(cat "${SKILLS}/mine/SKILL.md")" = "local" ]
    [ "$(jq -r '.skills.alpha.skillFolderHash' "$LOCK")" = "a2" ]
}

@test "leaves the live ~/.agents/skills stow link in place" {
    component_remote_skills_update
    [ -L "${HOME}/.agents/skills/alpha" ]
    [ "$(readlink "${HOME}/.agents/skills/alpha")" = "${SKILLS}/alpha" ]
}

@test "a failed CLI run leaves the repo unchanged" {
    export VPX_FAIL=1
    run component_remote_skills_update
    [ "$status" -eq 1 ]
    [ "$(cat "${SKILLS}/alpha/SKILL.md")" = "alpha v1" ]
    [ "$(jq -r '.skills.alpha.skillFolderHash' "$LOCK")" = "a1" ]
}

@test "doctor fails the check when a lock skill is missing from the repo" {
    run __remote_skills_all_present
    [ "$status" -eq 0 ]
    rm -rf "${SKILLS}/beta"
    assert_fails __remote_skills_all_present
}
