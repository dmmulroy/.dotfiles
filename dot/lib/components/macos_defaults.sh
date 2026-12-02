# macOS settings (Dock, keyboard, trackpad, Finder, window tiling, menu bar
# clock) from home/.config/macos/defaults.conf, written with `defaults write`.
# dotfiles-lite's install.sh applies the same file with the same logic
# (scripts/apply-macos-defaults.sh there); keep the two in step.
__define_component macos_defaults darwin optional "macOS settings (Dock, keyboard, Finder, ...)"

MACOS_DEFAULTS_FILE="${HOME_DIR}/.config/macos/defaults.conf"

component_macos_defaults_install() {
    __apply_macos_defaults
}

component_macos_defaults_check() {
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} update --only macos_defaults" \
        "macOS settings match home/.config/macos/defaults.conf" __macos_defaults_match
}

# Print "DOMAIN<TAB>KEY<TAB>TYPE<TAB>VALUE" for each setting in the file.
__read_macos_defaults() {
    local file="${1:-$MACOS_DEFAULTS_FILE}"
    local domain key type value
    while read -r domain key type value; do
        [[ -z "$domain" || "$domain" == \#* ]] && continue
        printf '%s\t%s\t%s\t%s\n' "$domain" "$key" "$type" "$value"
    done < "$file"
}

# True when `defaults read` output CURRENT already equals VALUE of TYPE.
__macos_default_matches() {
    local type="$1" value="$2" current="$3"
    case "$type" in
        bool)
            case "$value" in
                true|yes|1) value="1" ;;
                *) value="0" ;;
            esac
            [[ "$current" == "$value" ]]
            ;;
        float|int)
            [[ -n "$current" ]] && awk -v a="$current" -v b="$value" 'BEGIN { exit !(a + 0 == b + 0) }'
            ;;
        *)
            [[ "$current" == "$value" ]]
            ;;
    esac
}

# The process that rereads a domain when it restarts ("" when a logout is needed).
__macos_defaults_process_for_domain() {
    case "$1" in
        com.apple.dock) echo "Dock" ;;
        com.apple.finder) echo "Finder" ;;
        com.apple.menuextra.clock) echo "ControlCenter" ;;
        com.apple.WindowManager) echo "WindowManager" ;;
        *) echo "" ;;
    esac
}

# Settings whose current value differs from the file, one "DOMAIN KEY" per line.
__macos_defaults_drift() {
    local domain key type value current
    while IFS=$'\t' read -r domain key type value; do
        current="$(defaults read "$domain" "$key" 2>/dev/null || true)"
        __macos_default_matches "$type" "$value" "$current" || echo "${domain} ${key}"
    done < <(__read_macos_defaults)
}

__macos_defaults_match() {
    [[ -f "$MACOS_DEFAULTS_FILE" ]] && [[ -z "$(__macos_defaults_drift)" ]]
}

__apply_macos_defaults() {
    if [[ ! -f "$MACOS_DEFAULTS_FILE" ]]; then
        __print_warning "macOS settings file not found: ${MACOS_DEFAULTS_FILE}"
        return 0
    fi

    local domain key type value current process
    local changed=0 failed=0 unapplied=0 needs_logout=0
    local restart=""
    while IFS=$'\t' read -r domain key type value; do
        current="$(defaults read "$domain" "$key" 2>/dev/null || true)"
        __macos_default_matches "$type" "$value" "$current" && continue

        if ! defaults write "$domain" "$key" "-${type}" "$value"; then
            __print_error "Failed to write ${domain} ${key}"
            failed=1
            continue
        fi
        current="$(defaults read "$domain" "$key" 2>/dev/null || true)"
        if ! __macos_default_matches "$type" "$value" "$current"; then
            __print_warning "${domain} ${key} is still '${current}' after writing '${value}' (managed by a profile?)"
            unapplied=$((unapplied + 1))
            continue
        fi
        changed=$((changed + 1))
        process="$(__macos_defaults_process_for_domain "$domain")"
        if [[ -z "$process" ]]; then
            needs_logout=1
        elif [[ " ${restart} " != *" ${process} "* ]]; then
            restart="${restart:+${restart} }${process}"
        fi
    done < <(__read_macos_defaults)

    if (( changed == 0 )); then
        if (( failed == 0 && unapplied == 0 )); then
            __print_success "macOS settings are up to date"
        fi
        return "$failed"
    fi
    for process in $restart; do
        killall "$process" >/dev/null 2>&1 || true
    done
    __print_success "Wrote ${changed} macOS setting(s)${restart:+; restarted ${restart}}"
    if (( needs_logout )); then
        __print_info "Log out and back in for keyboard and trackpad changes to take effect"
    fi
    return "$failed"
}
