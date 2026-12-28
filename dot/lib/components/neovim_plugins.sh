# Neovim's plugins at the versions in home/.config/nvim/lazy-lock.json, the
# tree-sitter parsers, and Mason's language servers, installed headless so the
# first `nvim` opens ready. `dot update` only adds what is missing: move plugin
# versions with :Lazy, then commit the lock file.
__define_component neovim_plugins all optional "Neovim plugins and language servers"

NEOVIM_LOCKFILE="${HOME_DIR}/.config/nvim/lazy-lock.json"
NEOVIM_INSTALL_TIME_LIMIT_SECONDS=900

# Print the plugins in the lock file that are not installed, one per line.
__missing_neovim_plugins() {
    local plugins_dir="${XDG_DATA_HOME:-${HOME}/.local/share}/nvim/lazy" plugin
    sed -n 's/^  "\([^"]*\)": {.*/\1/p' "$NEOVIM_LOCKFILE" | while IFS= read -r plugin; do
        [[ -d "${plugins_dir}/${plugin}" ]] || printf '%s\n' "$plugin"
    done
}

__neovim_plugins_installed() {
    [[ -z "$(__missing_neovim_plugins)" ]]
}

component_neovim_plugins_install() {
    if ! __command_exists nvim; then
        __print_error "Neovim is not installed; can't install its plugins"
        return 1
    fi
    if __neovim_plugins_installed; then
        __print_success "Neovim plugins are installed"
        return 0
    fi
    __print_info "Installing Neovim plugins, parsers, and language servers (about a minute)..."
    local log_file status=0
    log_file="$(mktemp)" || return 1
    # treesitter.lua leaves its parser install task in dmmulroy_parser_install.
    __run_with_time_limit "$NEOVIM_INSTALL_TIME_LIMIT_SECONDS" nvim --headless \
        "+Lazy! restore" \
        "+lua if dmmulroy_parser_install then dmmulroy_parser_install:wait(300000) end" \
        "+Lazy! load nvim-lspconfig" "+MasonToolsInstallSync" +qa \
        </dev/null >"$log_file" 2>&1 || status=$?
    if [[ $status -ne 0 ]] || ! __neovim_plugins_installed; then
        __print_error "Failed to install Neovim plugins; last lines of the output:"
        tail -5 "$log_file" | cut -c1-200 | sed 's/^/  /'
        rm -f "$log_file"
        return 1
    fi
    rm -f "$log_file"
    __print_success "Neovim plugins installed"
}

component_neovim_plugins_check() {
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} init --only neovim_plugins" \
        "Neovim plugins are installed" __neovim_plugins_installed
}
