# pi, the coding agent, installed globally through Vite+. `pi update --all`
# updates pi and every package in its settings (pi_extensions).
__define_component pi all required "pi"

PI_AGENT_DIR="${HOME}/.pi/agent"
PI_SEED_DIR="${DOT_ROOT}/seeds/pi"

# pi rewrites settings.json, so it is gitignored; a new machine starts from the
# copies in dot/seeds/pi and owns them from then on. Before anything runs pi,
# which creates the file. The MCP servers there are Mac apps, so Macs only.
__seed_pi_config() {
    local file
    mkdir -p "$PI_AGENT_DIR"
    for file in settings.json mcp.json; do
        [[ "$file" == "mcp.json" && "$DOT_OS" != "darwin" ]] && continue
        [[ -e "${PI_AGENT_DIR}/${file}" ]] && continue
        cp "${PI_SEED_DIR}/${file}" "${PI_AGENT_DIR}/${file}" || return 1
        chmod 600 "${PI_AGENT_DIR}/${file}"
        __print_success "Created ${PI_AGENT_DIR}/${file} from dot/seeds/pi"
    done
}

component_pi_install() {
    __try "pi settings" __seed_pi_config || true
    if __command_exists pi; then
        __print_success "pi is already installed"
        return 0
    fi
    __print_info "Installing pi..."
    if vp install -g @earendil-works/pi-coding-agent; then
        __print_success "pi installed"
    else
        __print_error "Failed to install pi"
        return 1
    fi
}

component_pi_update() {
    if ! __command_exists pi; then
        component_pi_install
        return
    fi
    __print_info "Updating pi and configured packages..."
    # From the repo so pi sees the checked-out (just re-stowed) project settings.
    if (cd "$DOTFILES_DIR" && __run_with_github_access pi update --all); then
        __print_success "pi and configured packages updated"
    elif pi update self; then
        # One package it cannot reach (pi-claude-cli is private) fails --all.
        __print_warning "pi updated, but not every package (is this machine's SSH key on GitHub?)"
    else
        __print_error "Failed to update pi"
        return 1
    fi
}

component_pi_check() {
    __doctor_check --hint "run: ${SCRIPT_NAME} init --only pi" "pi is installed" __command_exists pi
}

component_pi_pending() {
    __command_exists pi || return 0
    __run_with_time_limit 20 pi auth check --provider openai-codex >/dev/null 2>&1 || echo "sign in to ChatGPT/Codex"
}

component_pi_finish() {
    pi auth login openai-codex
}
