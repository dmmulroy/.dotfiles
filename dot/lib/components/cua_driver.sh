# Cua Driver (GUI automation for agents; /Applications/CuaDriver.app with
# ~/.local/bin/cua-driver) and its agent skill. The skill lives in this repo at
# home/.agents/skills/cua-driver: the upstream pack plus our own files
# (CUA_DRIVER_SKILL_LOCAL_FILES) and a pointer to LOCAL.md injected into
# SKILL.md. init and update refresh the pack and copy it into the repo; commit
# the diff afterwards.
__define_component cua_driver darwin optional "Cua Driver"

CUA_DRIVER_INSTALL_URL="https://cua.ai/driver/install.sh"
# --no-permissions: do not open the macOS permission guide in the middle of dot.
# The installer exits on flags it does not know, so keep to the ones it lists.
CUA_DRIVER_INSTALL_ARGS=(--no-permissions --no-modify-path)
# Files in the repo skill that upstream does not ship; the sync keeps them.
CUA_DRIVER_SKILL_LOCAL_FILES=(LOCAL.md LICENSE.md)

__cua_driver_skill_dir() {
    printf '%s\n' "${DOTFILES_DIR}/home/.agents/skills/cua-driver"
}

# Section injected right after SKILL.md's "# cua-driver" heading.
__cua_driver_skill_local_section() {
    cat <<'EOF'
## Dotfiles integration — read first

Read [LOCAL.md](LOCAL.md) before the upstream guidance below. This setup uses
the persistent `computer` MCP server for GUI workflows. LOCAL.md defines our
Helium profile rules and overrides upstream transport defaults. Installed tool
schemas take precedence over stale examples.
EOF
}

__cua_driver_is_local_skill_file() {
    local name="$1" local_file
    for local_file in "${CUA_DRIVER_SKILL_LOCAL_FILES[@]}"; do
        [[ "$name" == "$local_file" ]] && return 0
    done
    return 1
}

# Copy the upstream skill pack in <pack> into the repo skill dir: drop files
# upstream no longer ships, keep our local files, inject the local section.
__cua_driver_copy_skill_pack() {
    local pack="$1"
    local dest
    dest="$(__cua_driver_skill_dir)"

    if [[ ! -f "${pack}/SKILL.md" ]]; then
        __print_error "Cua Driver skill pack has no SKILL.md: ${pack}"
        return 1
    fi
    mkdir -p "$dest"

    local path name
    for path in "$dest"/*; do
        [[ -e "$path" ]] || continue
        name="$(basename "$path")"
        __cua_driver_is_local_skill_file "$name" && continue
        [[ -e "${pack}/${name}" ]] || rm -rf "$path"
    done
    cp -R "$pack"/. "$dest"/ || return 1

    local skill="${dest}/SKILL.md" tmp
    tmp="$(mktemp)" || return 1
    # The first "# " heading after the front matter gets the section below it.
    # (ENVIRON, not -v: macOS awk rejects newlines in -v values.)
    if ! CUA_DRIVER_SKILL_SECTION="$(__cua_driver_skill_local_section)" awk '
        BEGIN { section = ENVIRON["CUA_DRIVER_SKILL_SECTION"] }
        NR == 1 && /^---$/ { in_front = 1; print; next }
        in_front { if (/^---$/) in_front = 0; print; next }
        !done && /^# / { print; print ""; print section; done = 1; next }
        { print }
        END { exit done ? 0 : 1 }
    ' "$skill" > "$tmp"; then
        rm -f "$tmp"
        __print_error "Cua Driver SKILL.md has no '# ' heading; LOCAL.md pointer not added"
        return 1
    fi
    mv "$tmp" "$skill"
}

# Refresh the pack for every platform (the repo skill is shared with Linux
# hosts) and copy it into the repo. `skills update` also links agents that
# have no cua-driver skill yet; existing stow links are left alone.
__cua_driver_sync_skill() {
    local pack
    if ! cua-driver skills update --all-platforms >/dev/null; then
        __print_warning "cua-driver skills update failed"
        return 1
    fi
    pack="$(cua-driver skills path)" || return 1
    __cua_driver_copy_skill_pack "$pack" || return 1
    if [[ -n "$(git -C "$DOTFILES_DIR" status --porcelain -- home/.agents/skills/cua-driver 2>/dev/null)" ]]; then
        __print_info "Cua Driver skill changed; review and commit home/.agents/skills/cua-driver"
    else
        __print_success "Cua Driver skill is up to date"
    fi
}

__cua_driver_run_installer() {
    if __run_remote_installer "$CUA_DRIVER_INSTALL_URL" bash "${CUA_DRIVER_INSTALL_ARGS[@]}"; then
        export PATH="${HOME}/.local/bin:${PATH}"
        return 0
    fi
    return 1
}

# Exit 0 when GitHub has a newer release than the installed binary.
__cua_driver_update_available() {
    cua-driver check-update --json --no-cache 2>/dev/null | grep -q '"update_available": *true'
}

component_cua_driver_install() {
    if __command_exists cua-driver; then
        __print_success "Cua Driver is already installed"
    else
        __print_info "Installing Cua Driver..."
        if ! __cua_driver_run_installer; then
            __print_error "Failed to install Cua Driver"
            return 1
        fi
        __print_success "Cua Driver installed"
    fi
    __cua_driver_sync_skill
}

component_cua_driver_update() {
    if ! __command_exists cua-driver; then
        component_cua_driver_install
        return
    fi
    if __cua_driver_update_available; then
        __print_info "Updating Cua Driver..."
        if __cua_driver_run_installer; then
            __print_success "Cua Driver updated to $(cua-driver --version 2>/dev/null)"
        else
            __print_warning "Cua Driver update failed"
        fi
    else
        __print_success "Cua Driver is up to date"
    fi
    __cua_driver_sync_skill
}

# Exit 0 when the repo skill was copied from the installed driver's release.
__cua_driver_skill_matches_binary() {
    local binary_version skill_version
    binary_version="$(cua-driver --version 2>/dev/null | awk '{ print $2 }')"
    skill_version="$(sed -n 's/^  version: \([^ ]*\).*/\1/p' "$(__cua_driver_skill_dir)/SKILL.md" 2>/dev/null)"
    [[ -n "$binary_version" && "$binary_version" == "$skill_version" ]]
}

component_cua_driver_check() {
    if ! __command_exists cua-driver; then
        __doctor_check --warn --hint "run: ${SCRIPT_NAME} init --only cua_driver" "Cua Driver is installed" __command_exists cua-driver
        return 0
    fi
    __print_success "Cua Driver is installed"
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} update --only cua_driver" "Cua Driver skill matches the installed version" __cua_driver_skill_matches_binary
}

# Print the macOS permissions still off, joined with "and". Status lines look
# like "Screen Recording (see your screen):          ❌ off".
__cua_driver_permissions_off() {
    __run_with_time_limit 15 cua-driver permissions status 2>/dev/null \
        | awk '/ off$/ { sub(/ \(.*/, ""); out = out (out ? " and " : "") $0 } END { if (out) print out }'
}

component_cua_driver_pending() {
    __command_exists cua-driver || return 0
    local off
    off="$(__cua_driver_permissions_off)"
    [[ -z "$off" ]] || echo "allow ${off} for CuaDriver"
}

component_cua_driver_finish() {
    cua-driver permissions grant
}
