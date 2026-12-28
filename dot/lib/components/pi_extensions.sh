# pi extensions: the npm dependencies of the local extensions (home/.pi is an
# npm workspace) and the pi packages a fresh machine needs (PI_PACKAGE_SOURCES).
# Runs after the pi component: `pi install` needs pi. pi's package commands
# (install, list, update) do not load the local extensions, so they work
# before the npm dependencies are installed.
__define_component pi_extensions all optional "pi extensions and packages"

PI_EXTENSIONS_WORKSPACE="${HOME_DIR}/.pi"
PI_EXTENSIONS_LOCKFILE="${PI_EXTENSIONS_WORKSPACE}/package-lock.json"
# cksum of the lockfile at the last successful install.
PI_EXTENSIONS_STAMP="${PI_EXTENSIONS_WORKSPACE}/node_modules/.dot-package-lock.cksum"
# pi packages every machine gets; keep dot/seeds/pi/settings.json in step.
# pi-claude-cli (private) is the provider for the Claude subscription, through
# Claude Code. `pi update --all` (pi component) keeps them current.
PI_PACKAGE_SOURCES=(
    git:github.com/dmmulroy/pi-claude-cli
    git:github.com/dmmulroy/pi-web-tools
    git:github.com/dmmulroy/rex-sdk
    git:github.com/dmmulroy/pi-extmgr
    npm:@plannotator/pi-extension
)

component_pi_extensions_install() {
    local status=0
    __try "pi extension dependencies" __install_pi_extension_deps || status=1
    __try "pi packages" __install_pi_packages || status=1
    return "$status"
}

component_pi_extensions_check() {
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} update --only pi_extensions" \
        "pi extension dependencies match package-lock.json" __pi_extension_deps_current
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} init --only pi_extensions" \
        "pi packages are installed" __pi_packages_installed
}

__pi_extension_deps_current() {
    [[ -f "$PI_EXTENSIONS_STAMP" && "$(cat "$PI_EXTENSIONS_STAMP")" == "$(cksum < "$PI_EXTENSIONS_LOCKFILE")" ]]
}

# Reinstalls only when package-lock.json changed since the last install.
# Without these pi fails at startup: "Cannot find module 'mpl'" / 'effect'.
__install_pi_extension_deps() {
    if [[ ! -f "$PI_EXTENSIONS_LOCKFILE" ]]; then
        __print_warning "No ${PI_EXTENSIONS_LOCKFILE}; skipping pi extension dependencies"
        return 0
    fi
    if ! __command_exists npm; then
        __print_error "npm not found (Vite+ provides it); can't install pi extension dependencies"
        return 1
    fi
    if __pi_extension_deps_current; then
        __print_success "pi extension dependencies are up to date"
        return 0
    fi

    local lock_cksum
    lock_cksum="$(cksum < "$PI_EXTENSIONS_LOCKFILE")"
    __print_info "Installing pi extension dependencies..."
    # The lockfile pins github dependencies (mpl) as git+ssh. They are public, so
    # fetch over https: a new machine has no GitHub SSH key yet during `dot init`.
    if (cd "$PI_EXTENSIONS_WORKSPACE" &&
        GIT_CONFIG_COUNT=2 \
        GIT_CONFIG_KEY_0="url.https://github.com/.insteadOf" GIT_CONFIG_VALUE_0="ssh://git@github.com/" \
        GIT_CONFIG_KEY_1="url.https://github.com/.insteadOf" GIT_CONFIG_VALUE_1="git@github.com:" \
        npm ci --no-audit --no-fund </dev/null); then
        printf '%s\n' "$lock_cksum" > "$PI_EXTENSIONS_STAMP"
        __print_success "pi extension dependencies installed"
    else
        __print_error "Failed to install pi extension dependencies (pi will not start until they are)"
        return 1
    fi
}

# Print where pi keeps an installed package: git:HOST/PATH or npm:NAME.
__pi_package_dir() {
    case "$1" in
        git:*) printf '%s\n' "${PI_AGENT_DIR}/git/${1#git:}" ;;
        npm:*) printf '%s\n' "${PI_AGENT_DIR}/npm/node_modules/${1#npm:}" ;;
    esac
}

# On disk, not `pi list`: that also lists packages settings.json only names.
__pi_packages_installed() {
    local source
    for source in "${PI_PACKAGE_SOURCES[@]}"; do
        [[ -d "$(__pi_package_dir "$source")" ]] || return 1
    done
}

__install_pi_packages() {
    if ! __command_exists pi; then
        __print_error "pi is not installed; can't install its packages"
        return 1
    fi
    local source status=0
    for source in "${PI_PACKAGE_SOURCES[@]}"; do
        if [[ -d "$(__pi_package_dir "$source")" ]]; then
            __print_success "${source} is already installed"
            continue
        fi
        __print_info "Installing ${source}..."
        if __run_with_github_access pi install "$source" </dev/null; then
            __print_success "${source} installed"
        else
            __print_error "Failed to install ${source}"
            status=1
        fi
    done
    return "$status"
}
