# Remote Login (SSH) and Screen Sharing, turned on first so the rest of the
# setup can be watched or finished from another Mac. launchd's own state is the
# test: `launchctl print` needs no sudo and works for both.
__define_component remote_access darwin optional "Remote Login and Screen Sharing"

REMOTE_LOGIN_SERVICE="com.openssh.sshd"
REMOTE_LOGIN_PLIST="/System/Library/LaunchDaemons/ssh.plist"
SCREEN_SHARING_SERVICE="com.apple.screensharing"
SCREEN_SHARING_PLIST="/System/Library/LaunchDaemons/com.apple.screensharing.plist"
SHARING_SETTINGS_URL="x-apple.systempreferences:com.apple.Sharing-Settings.extension"

__system_service_is_on() {
    launchctl print "system/$1" >/dev/null 2>&1
}

__turn_on_system_service() {
    local title="$1" service="$2" plist="$3"
    if __system_service_is_on "$service"; then
        __print_success "${title} is on"
        return 0
    fi
    __authorize_sudo "$title" || return 1
    sudo launchctl enable "system/${service}" || return 1
    sudo launchctl bootstrap system "$plist" 2>/dev/null || true
    if __system_service_is_on "$service"; then
        __print_success "Turned on ${title}"
    else
        __print_warning "${title} is still off; turn it on in System Settings > General > Sharing"
        return 1
    fi
}

component_remote_access_install() {
    local status=0
    __turn_on_system_service "Remote Login" "$REMOTE_LOGIN_SERVICE" "$REMOTE_LOGIN_PLIST" || status=1
    __turn_on_system_service "Screen Sharing" "$SCREEN_SHARING_SERVICE" "$SCREEN_SHARING_PLIST" || status=1
    return "$status"
}

# update never turns them back on: off may be on purpose.
component_remote_access_update() {
    component_remote_access_check
}

component_remote_access_check() {
    if [[ -z "$(component_remote_access_pending)" ]]; then
        __print_success "Remote Login and Screen Sharing are on"
    else
        __print_info "$(component_remote_access_pending)"
    fi
}

component_remote_access_pending() {
    local off=""
    __system_service_is_on "$REMOTE_LOGIN_SERVICE" || off="Remote Login"
    __system_service_is_on "$SCREEN_SHARING_SERVICE" || off="${off:+${off} and }Screen Sharing"
    [[ -z "$off" ]] || echo "turn on ${off} in System Settings > General > Sharing"
}

component_remote_access_finish() {
    open "$SHARING_SETTINGS_URL"
}
