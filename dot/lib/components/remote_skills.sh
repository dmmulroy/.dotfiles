# Remote agent skills: skills in home/.agents/skills that were installed with
# `vpx skills add -g` and are tracked in home/.agents/.skill-lock.json.
# `dot update` refreshes them with the skills CLI (`vpx skills update -g`),
# then copies the result into the repo; commit the diff afterwards.
#
# The CLI replaces ~/.agents/skills/<name> with a real directory, which breaks
# the stow symlink into this repo. So it runs against a scratch HOME holding a
# copy of the lock file and of the repo skills, and only the repo copies and
# the lock file are written back. The live symlinks are never touched.
__define_component remote_skills all optional "Remote agent skills"

# Lock entries that another component keeps in sync (cua_driver adds LOCAL.md
# and a section in SKILL.md that `skills update` would delete).
REMOTE_SKILLS_MANAGED_ELSEWHERE=(cua-driver)

__remote_skills_dir() {
    printf '%s\n' "${DOTFILES_DIR}/home/.agents/skills"
}

__remote_skills_lock_file() {
    printf '%s\n' "${DOTFILES_DIR}/home/.agents/.skill-lock.json"
}

__remote_skills_is_managed_elsewhere() {
    local name="$1" other
    for other in "${REMOTE_SKILLS_MANAGED_ELSEWHERE[@]}"; do
        [[ "$name" == "$other" ]] && return 0
    done
    return 1
}

# Print the lock file's skill names that this component updates, one per line.
__remote_skills_names() {
    local lock name
    lock="$(__remote_skills_lock_file)"
    [[ -f "$lock" ]] || return 0
    jq -r '.skills | keys[]' "$lock" | while IFS= read -r name; do
        __remote_skills_is_managed_elsewhere "$name" || printf '%s\n' "$name"
    done
}

# GitHub token for the CLI's fast path (tree API instead of a git clone).
__remote_skills_github_token() {
    if [[ -n "${GITHUB_TOKEN:-}" ]]; then
        printf '%s\n' "$GITHUB_TOKEN"
    elif [[ -n "${GH_TOKEN:-}" ]]; then
        printf '%s\n' "$GH_TOKEN"
    elif __command_exists gh; then
        gh auth token 2>/dev/null || true
    fi
}

# Run `skills update -g <names>` against the scratch HOME <scratch>.
__remote_skills_run_cli() {
    local scratch="$1"
    shift
    local token
    token="$(__remote_skills_github_token)"
    (
        cd "$scratch" || exit 1
        unset XDG_STATE_HOME
        HOME="$scratch" DISABLE_TELEMETRY=1 GITHUB_TOKEN="$token" \
            vpx skills update --global --yes "$@"
    )
}

# Copy each skill from <scratch> into the repo when it changed; print the
# names of the ones that changed.
__remote_skills_copy_back() {
    local scratch="$1"
    shift
    local repo_dir name src dest
    repo_dir="$(__remote_skills_dir)"
    for name in "$@"; do
        src="${scratch}/.agents/skills/${name}"
        dest="${repo_dir}/${name}"
        [[ -f "${src}/SKILL.md" ]] || continue
        if [[ -d "$dest" ]] && diff -rq "$src" "$dest" >/dev/null 2>&1; then
            continue
        fi
        rm -rf "$dest"
        mkdir -p "$dest"
        cp -R "$src"/. "$dest"/ || return 1
        printf '%s\n' "$name"
    done
}

__remote_skills_update() {
    local names=() name
    while IFS= read -r name; do
        names+=("$name")
    done < <(__remote_skills_names)
    if [[ "${#names[@]}" -eq 0 ]]; then
        __print_success "No remote agent skills in $(__remote_skills_lock_file)"
        return 0
    fi

    local scratch repo_dir lock
    scratch="$(mktemp -d)" || return 1
    repo_dir="$(__remote_skills_dir)"
    lock="$(__remote_skills_lock_file)"
    mkdir -p "${scratch}/.agents/skills"
    cp "$lock" "${scratch}/.agents/.skill-lock.json"
    for name in "${names[@]}"; do
        [[ -d "${repo_dir}/${name}" ]] && cp -R "${repo_dir}/${name}" "${scratch}/.agents/skills/"
    done

    __print_info "Updating remote agent skills: ${names[*]}"
    if ! __remote_skills_run_cli "$scratch" "${names[@]}"; then
        rm -rf "$scratch"
        __print_warning "vpx skills update failed; repo skills left unchanged"
        return 1
    fi

    local changed
    if ! changed="$(__remote_skills_copy_back "$scratch" "${names[@]}")"; then
        rm -rf "$scratch"
        __print_error "Failed to copy updated skills into ${repo_dir}"
        return 1
    fi
    # cat, not cp: keeps the repo file (and anything linking to it) in place.
    cat "${scratch}/.agents/.skill-lock.json" > "$lock"
    rm -rf "$scratch"

    if [[ -n "$changed" ]]; then
        __print_info "Remote skills changed ($(tr '\n' ' ' <<< "$changed" | sed 's/ $//')); review and commit home/.agents"
    else
        __print_success "Remote agent skills are up to date"
    fi
}

# The skills ship in the repo, so install has nothing to fetch.
component_remote_skills_install() {
    __print_success "Remote agent skills ship in home/.agents/skills (${SCRIPT_NAME} update refreshes them)"
}

component_remote_skills_update() {
    if ! __command_exists vpx; then
        __print_warning "vpx not found; skipping remote agent skills (run: ${SCRIPT_NAME} init --only vite_plus)"
        return 1
    fi
    if ! __command_exists jq; then
        __print_warning "jq not found; skipping remote agent skills"
        return 1
    fi
    __remote_skills_update
}

# Exit 0 when every remote skill in the lock file has a SKILL.md in the repo.
__remote_skills_all_present() {
    local repo_dir name
    repo_dir="$(__remote_skills_dir)"
    while IFS= read -r name; do
        [[ -f "${repo_dir}/${name}/SKILL.md" ]] || return 1
    done < <(__remote_skills_names)
}

component_remote_skills_check() {
    if ! __command_exists jq; then
        __doctor_check --warn --hint "install jq (packages/bundle, apt, pacman)" "jq is installed" __command_exists jq
        return 0
    fi
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} update --only remote_skills" "Remote agent skills from the lock file are in home/.agents/skills" __remote_skills_all_present
}
