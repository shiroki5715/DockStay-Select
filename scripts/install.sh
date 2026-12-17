#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SOURCE_APP="$SCRIPT_DIR/../.build/DockStay Select.app"
INSTALL_APP="/Applications/DockStay Select.app"
EXECUTABLE="$INSTALL_APP/Contents/MacOS/DockStaySelect"
STAGING_APP="/Applications/.DockStay Select.app.installing.$$"
BACKUP_APP="/Applications/.DockStay Select.app.backup.$$"
MODE="${1:-install}"
RESTORE_STARTUP=0
RESTORE_RUNNING=0
STOPPED=0
UNREGISTERING=0
REPLACED=0
DONE=0

fail() { echo "error: $*" >&2; exit 1; }
[[ $# -le 1 && ( "$MODE" == install || "$MODE" == --update || "$MODE" == --migrate ) ]] || fail "usage: $0 [--update | --migrate]"

# Treat another copy of this new app as running, too. Never target DockStay.
pids() {
    /usr/bin/pgrep -x DockStaySelect || [[ $? == 1 ]]
}
wait_stopped() {
    local deadline=$((SECONDS + 10)) current
    while (( SECONDS < deadline )); do
        current="$(pids)" || return 1
        [[ -z "$current" ]] && return 0
        /bin/sleep 0.1
    done
    return 1
}
wait_running() {
    local deadline=$((SECONDS + 30)) current
    while (( SECONDS < deadline )); do
        current="$(pids)" || return 1
        if [[ "$current" =~ ^[0-9]+$ ]]; then return 0; fi
        /bin/sleep 0.2
    done
    return 1
}
stop_installed() {
    UNREGISTERING=1
    "$EXECUTABLE" --unregister || return 1
    UNREGISTERING=0
    [[ "$("$EXECUTABLE" --service-status)" == disabled ]] || return 1
    "$EXECUTABLE" --quit || return 1
    wait_stopped || return 1
}
restore_state() {
    if [[ "$RESTORE_STARTUP" == 1 ]]; then
        "$EXECUTABLE" --register || return 1
        [[ "$("$EXECUTABLE" --service-status)" == enabled ]] || return 1
    fi
    if [[ "$RESTORE_RUNNING" == 1 ]]; then
        /usr/bin/open -g -a "$INSTALL_APP" --args --background || return 1
        wait_running || return 1
    fi
}
cleanup() {
    local result=$?
    trap - EXIT INT TERM
    if [[ "$UNREGISTERING" == 1 ]]; then
        echo "error: unregistration did not complete; current app and any backup retained. Resolve service state before retrying." >&2
    fi
    if [[ "$DONE" == 0 && "$STOPPED" == 1 && "$UNREGISTERING" == 0 ]]; then
        # Never restore over a live or still registered replacement.
        if [[ "$REPLACED" == 1 ]]; then
            # An OS denial during the update must also survive rollback.
            local current_status
            current_status="$("$EXECUTABLE" --service-status)" || current_status=unknown
            if [[ "$current_status" == requiresApproval || "$current_status" == unknown ]]; then RESTORE_STARTUP=0; fi
            if ! stop_installed; then
                echo "error: replacement could not be stopped; backup retained at $BACKUP_APP" >&2
                exit 1
            fi
            /bin/rm -rf "$INSTALL_APP"
        fi
        if [[ -d "$BACKUP_APP" && ! -e "$INSTALL_APP" ]]; then
            /bin/mv "$BACKUP_APP" "$INSTALL_APP" || exit 1
        fi
        if ! restore_state; then
            echo "error: previous app restored but startup/running state needs attention: open $INSTALL_APP" >&2
        fi
    fi
    [[ ! -e "$STAGING_APP" ]] || /bin/rm -rf "$STAGING_APP"
    exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

[[ -x "$SOURCE_APP/Contents/MacOS/DockStaySelect" ]] || fail "Run scripts/build.sh first."
/usr/bin/codesign --verify --deep --strict "$SOURCE_APP" || fail "invalid build signature"
NEW_DR="$(/usr/bin/codesign -d -r- "$SOURCE_APP" 2>/dev/null)"
NEW_DR="${NEW_DR#designated => }"
# The supported self-signed identity must be bound to a concrete certificate.
EXPECTED_DR='^identifier "dev\.koji\.DockStaySelect" and (certificate leaf = |anchor )H"[0-9a-f]{40}"$'
[[ "$NEW_DR" =~ $EXPECTED_DR ]] || fail "expected the default certificate-bound DockStay Select requirement"

if [[ -d "$INSTALL_APP" ]]; then
    if [[ "$MODE" != --migrate ]]; then
        /usr/bin/codesign --verify --deep --strict "$INSTALL_APP" || fail "installed signature invalid; inspect before migration"
        OLD_DR="$(/usr/bin/codesign -d -r- "$INSTALL_APP" 2>/dev/null)"
        OLD_DR="${OLD_DR#designated => }"
        [[ "$OLD_DR" == "$NEW_DR" ]] || fail "signing identity changed; stop/unregister first, then use --migrate and reapprove Accessibility"
        /usr/bin/codesign --verify -R "=$OLD_DR" "$SOURCE_APP" || fail "new app is not the same signing identity"
        /usr/bin/codesign --verify -R "=$NEW_DR" "$INSTALL_APP" || fail "old app is not the same signing identity"
    fi
    STATUS="$("$EXECUTABLE" --service-status)" || fail "cannot read startup state"
    CURRENT="$(pids)" || fail "cannot inspect running processes; no files replaced"
    if [[ "$MODE" == --update ]]; then
        case "$STATUS" in
            enabled) RESTORE_STARTUP=1 ;;
            disabled) ;;
            *) fail "startup is $STATUS; resolve approval before updating" ;;
        esac
        [[ -z "$CURRENT" ]] || RESTORE_RUNNING=1
    else
        [[ "$STATUS" == disabled && -z "$CURRENT" ]] || fail "disable login startup and quit DockStay Select before installation"
    fi
elif [[ "$MODE" == --update ]]; then
    fail "no installed app to update"
fi

# Stage and validate before interrupting the installed service.
/usr/bin/ditto "$SOURCE_APP" "$STAGING_APP"
/usr/bin/codesign --verify --deep --strict "$STAGING_APP"
if [[ "$MODE" == --update ]]; then
    stop_installed || fail "DockStay Select could not be unregistered/stopped; no files replaced. Login startup may now be disabled; confirm service and process state before retrying."
    STOPPED=1
fi
if [[ -d "$INSTALL_APP" ]]; then
    STOPPED=1
    /bin/mv "$INSTALL_APP" "$BACKUP_APP"
fi
/bin/mv "$STAGING_APP" "$INSTALL_APP"
REPLACED=1
restore_state || fail "updated app could not restore startup/running state"
DONE=1
# Retain the previous build for explicit recovery after app-level verification.
[[ ! -d "$BACKUP_APP" ]] || echo "Previous build: $BACKUP_APP"
echo "Installed: $INSTALL_APP"
echo "Login startup restored: $RESTORE_STARTUP; running state restored: $RESTORE_RUNNING."
