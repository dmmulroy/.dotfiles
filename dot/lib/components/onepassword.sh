# 1Password sign-in. The app and `op` come from packages/bundle. `op` lists an
# account once the app is signed in and connected to it, which is the only
# state dot can read without opening the app's own data.
__define_component onepassword darwin optional "1Password"

ONEPASSWORD_APP="/Applications/1Password.app"

component_onepassword_install() {
    component_onepassword_check
}

component_onepassword_check() {
    __doctor_check --warn --hint "run: ${SCRIPT_NAME} init --only packages" "1Password is installed" test -d "$ONEPASSWORD_APP"
}

component_onepassword_pending() {
    [[ -d "$ONEPASSWORD_APP" ]] && __command_exists op || return 0
    if [[ -z "$(__run_with_time_limit 10 op account list 2>/dev/null)" ]]; then
        echo "sign in, then turn on Settings > Developer > Integrate with 1Password CLI"
    fi
}

component_onepassword_finish() {
    open -a "$ONEPASSWORD_APP"
}
