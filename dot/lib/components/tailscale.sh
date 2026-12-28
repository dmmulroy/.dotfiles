# Tailscale sign-in on Macs (the app is a cask in packages/bundle). The tailnet
# wants an admin to approve new devices (iac repo, infra/tailnet), so signing
# in is not the last step. exe.dev VMs join from their first boot instead.
__define_component tailscale darwin optional "Tailscale"

TAILSCALE_APP="/Applications/Tailscale.app"
TAILSCALE_MACHINES_URL="https://login.tailscale.com/admin/machines"

component_tailscale_install() {
    component_tailscale_check
}

component_tailscale_check() {
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} init --only packages" "Tailscale is installed" test -d "$TAILSCALE_APP"
}

# Print Tailscale's BackendState (Running, NeedsLogin, NeedsMachineAuth,
# Stopped, ...); nothing when the app is not running.
__tailscale_backend_state() {
    TAILSCALE_BE_CLI=1 __run_with_time_limit 10 "${TAILSCALE_APP}/Contents/MacOS/Tailscale" status --json 2>/dev/null \
        | sed -n 's/.*"BackendState": *"\([A-Za-z]*\)".*/\1/p' | head -1
}

component_tailscale_pending() {
    [[ -d "$TAILSCALE_APP" ]] || return 0
    case "$(__tailscale_backend_state)" in
        Running|Starting|Stopped) ;;  # Stopped: signed in, switched off on purpose
        NeedsMachineAuth) echo "signed in; approve this Mac in the admin console" ;;
        *) echo "open Tailscale, allow its extension, and sign in" ;;
    esac
}

component_tailscale_finish() {
    if [[ "$(__tailscale_backend_state)" == "NeedsMachineAuth" ]]; then
        open "$TAILSCALE_MACHINES_URL"
    else
        open -a "$TAILSCALE_APP"
    fi
}
