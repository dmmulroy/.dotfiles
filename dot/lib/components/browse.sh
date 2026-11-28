# browse (github.com/anomalyco/browse): an MCP server plus a Chromium extension
# that lets agents drive Helium with its logins. The binary lives in
# ~/.local/bin/browse and updates itself hourly, so dot only installs it.
# Pi's MCP entry is in home/.pi/agent/mcp.json (untracked); pairing a Helium profile
# is a manual browser step: `browse install --agent none` (first profile) or
# `browse pair` (another one). Agent guidance: home/.agents/skills/browse.
__define_component browse all optional "browse"

BROWSE_INSTALL_URL="https://opencode.ai/browse/install"
# --no-setup: binary only; `browse install` would edit every agent's config
# and wait on the browser in the middle of dot.
BROWSE_INSTALL_ARGS=(--no-setup)
BROWSE_PAIR_HINT="pair Helium: browse install --agent none (another profile: browse pair)"

component_browse_install() {
    if __command_exists browse; then
        __print_success "browse is already installed"
        return 0
    fi
    __print_info "Installing browse..."
    if __run_remote_installer "$BROWSE_INSTALL_URL" bash "${BROWSE_INSTALL_ARGS[@]}"; then
        export PATH="${HOME}/.local/bin:${PATH}"
        __print_success "browse installed (${BROWSE_PAIR_HINT})"
    else
        __print_error "Failed to install browse"
        return 1
    fi
}

# browse updates itself; update only installs it when missing.
component_browse_update() {
    component_browse_install
}

# Exit 0 when at least one browser profile is paired with the relay.
__browse_has_paired_browser() {
    local paired
    paired="$(browse pair --list 2>/dev/null)" || return 1
    [[ -n "$paired" && "$paired" != "No paired browsers"* ]]
}

component_browse_check() {
    if ! __command_exists browse; then
        __doctor_check --warn --hint "run: ${SCRIPT_NAME} init --only browse" "browse is installed" __command_exists browse
        return 0
    fi
    __print_success "browse is installed"
    # Linux hosts only pair when a Mac's browser connects with --remote.
    [[ "$DOT_OS" == "darwin" ]] || return 0
    __doctor_check --warn --hint "$BROWSE_PAIR_HINT" "browse has a paired browser" __browse_has_paired_browser
}
