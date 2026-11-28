# The trait library (github.com/dmmulroy/trait-library, private): Dillon's
# coding traits for Traits and traitlib, the CLI that installs them into
# projects and syncs changes back. Cloned to ~/Code/personal/trait-library over
# SSH (so after ssh_key; gh is the fallback while the key is not on GitHub
# yet), its dependencies installed with Vite+'s pnpm, and traitlib linked into
# ~/.local/bin. Its agent skill is home/.agents/skills/traitlib (stow).
__define_component trait_library all optional "Trait library and traitlib CLI"

TRAIT_LIBRARY_DIR="${TRAIT_LIBRARY_DIR:-${HOME}/Code/personal/trait-library}"
TRAIT_LIBRARY_REMOTE="${TRAIT_LIBRARY_REMOTE:-git@github.com:dmmulroy/trait-library.git}"
TRAIT_LIBRARY_GH_REPO="dmmulroy/trait-library"
TRAITLIB_LINK="${TRAITLIB_LINK:-${HOME}/.local/bin/traitlib}"

component_trait_library_install() {
    __try "trait library checkout" __clone_trait_library || return 1
    local status=0
    __try "trait library dependencies" __install_trait_library_deps || status=1
    __try "traitlib link" __link_traitlib || status=1
    return "$status"
}

component_trait_library_update() {
    if [[ ! -d "${TRAIT_LIBRARY_DIR}/.git" ]]; then
        component_trait_library_install
        return
    fi
    local status=0
    __try "trait library pull" __pull_trait_library || status=1
    __try "trait library dependencies" __install_trait_library_deps || status=1
    __try "traitlib link" __link_traitlib || status=1
    return "$status"
}

component_trait_library_check() {
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} init --only trait_library" \
        "trait library is cloned at ${TRAIT_LIBRARY_DIR}" test -d "${TRAIT_LIBRARY_DIR}/.git"
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} update --only trait_library" \
        "trait library dependencies match pnpm-lock.yaml" __trait_library_deps_current
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} update --only trait_library" \
        "traitlib is linked at ${TRAITLIB_LINK}" __traitlib_linked
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} update --only trait_library" \
        "traitlib runs" "$TRAITLIB_LINK" --version
}

# cksum of pnpm-lock.yaml at the last successful install.
__trait_library_deps_stamp() {
    printf '%s\n' "${TRAIT_LIBRARY_DIR}/node_modules/.dot-pnpm-lock.cksum"
}

__trait_library_deps_current() {
    local stamp lockfile="${TRAIT_LIBRARY_DIR}/pnpm-lock.yaml"
    stamp="$(__trait_library_deps_stamp)"
    [[ -f "$lockfile" && -f "$stamp" && "$(cat "$stamp")" == "$(cksum < "$lockfile")" ]]
}

__traitlib_target() {
    printf '%s\n' "${TRAIT_LIBRARY_DIR}/cli/bin/traitlib.ts"
}

__traitlib_linked() {
    [[ -L "$TRAITLIB_LINK" && "$(readlink "$TRAITLIB_LINK")" == "$(__traitlib_target)" ]]
}

# The library is private: clone over SSH once GitHub accepts this machine's
# key, otherwise with gh when it is logged in. A remote that is not GitHub over
# SSH (tests use a local repository) is cloned as is.
__clone_trait_library() {
    if [[ -d "${TRAIT_LIBRARY_DIR}/.git" ]]; then
        __print_success "trait library is already cloned at ${TRAIT_LIBRARY_DIR}"
        return 0
    fi
    if [[ -e "$TRAIT_LIBRARY_DIR" ]]; then
        __print_error "${TRAIT_LIBRARY_DIR} exists but is not a git checkout; move it aside, then run: ${SCRIPT_NAME} init --only trait_library"
        return 1
    fi
    mkdir -p "$(dirname "$TRAIT_LIBRARY_DIR")"
    __print_info "Cloning the trait library into ${TRAIT_LIBRARY_DIR}..."
    if [[ "$TRAIT_LIBRARY_REMOTE" != git@github.com:* ]] || __github_accepts_ssh_key; then
        if git clone --quiet "$TRAIT_LIBRARY_REMOTE" "$TRAIT_LIBRARY_DIR" </dev/null; then
            __print_success "trait library cloned"
            return 0
        fi
    elif __command_exists gh && gh auth status -h github.com >/dev/null 2>&1; then
        if gh repo clone "$TRAIT_LIBRARY_GH_REPO" "$TRAIT_LIBRARY_DIR" -- --quiet </dev/null; then
            __print_success "trait library cloned with gh"
            return 0
        fi
    else
        __print_error "GitHub does not accept this machine's SSH key yet and gh is not logged in, so the private trait library can't be cloned. Run: ${SCRIPT_NAME} init --only ssh_key (or gh auth login), then: ${SCRIPT_NAME} update --only trait_library"
        return 1
    fi
    __print_error "Failed to clone the trait library from ${TRAIT_LIBRARY_REMOTE}"
    return 1
}

# Fast-forward only: a checkout with local commits (an unpushed traitlib push)
# is left for a person to reconcile rather than merged.
__pull_trait_library() {
    if git -C "$TRAIT_LIBRARY_DIR" pull --ff-only --quiet </dev/null; then
        __print_success "trait library is up to date ($(git -C "$TRAIT_LIBRARY_DIR" rev-parse --short HEAD))"
    else
        __print_error "trait library could not be fast-forwarded; reconcile it in ${TRAIT_LIBRARY_DIR} (git status, git pull)"
        return 1
    fi
}

# Reinstalls only when pnpm-lock.yaml changed since the last install.
__install_trait_library_deps() {
    if ! __command_exists pnpm; then
        __print_error "pnpm not found (Vite+ provides it); can't install the trait library's dependencies"
        return 1
    fi
    if __trait_library_deps_current; then
        __print_success "trait library dependencies are up to date"
        return 0
    fi
    local lock_cksum
    lock_cksum="$(cksum < "${TRAIT_LIBRARY_DIR}/pnpm-lock.yaml")"
    __print_info "Installing the trait library's dependencies..."
    if (cd "$TRAIT_LIBRARY_DIR" && pnpm install --frozen-lockfile </dev/null); then
        mkdir -p "${TRAIT_LIBRARY_DIR}/node_modules"
        printf '%s\n' "$lock_cksum" > "$(__trait_library_deps_stamp)"
        __print_success "trait library dependencies installed"
    else
        __print_error "Failed to install the trait library's dependencies (traitlib will not run until they are)"
        return 1
    fi
}

# Never replaces a file that is not a symlink: it may be someone's own script.
__link_traitlib() {
    local target
    target="$(__traitlib_target)"
    if __traitlib_linked; then
        __print_success "traitlib is linked at ${TRAITLIB_LINK}"
        return 0
    fi
    if [[ -e "$TRAITLIB_LINK" && ! -L "$TRAITLIB_LINK" ]]; then
        __print_error "${TRAITLIB_LINK} exists and is not a symlink; move it aside, then run: ${SCRIPT_NAME} update --only trait_library"
        return 1
    fi
    mkdir -p "$(dirname "$TRAITLIB_LINK")"
    ln -sfn "$target" "$TRAITLIB_LINK"
    __print_success "traitlib linked at ${TRAITLIB_LINK}"
}
