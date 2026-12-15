#!/bin/bash
# Uninstall CrowdStrike Falcon (macOS) if version < MIN_VERSION.
# Endpoint Central Custom Script, run as root.
# Maintenance token is passed as Script Argument $1 (tick "Mask sensitive data").

MIN_VERSION="7.36"
APP="/Applications/Falcon.app"
FALCONCTL="$APP/Contents/Resources/falconctl"
TOKEN="$1"
LOG="/var/log/falcon_uninstall.log"

log() { echo "[$(date '+%F %T')] $*" | tee -a "$LOG"; }
ver_lt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]; }
get_version() {
  local v
  v=$(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null)
  [ -z "$v" ] && v=$("$FALCONCTL" stats 2>/dev/null | awk -F': *' '/[Vv]ersion/ {print $2; exit}')
  echo "$v"
}

[ "$(id -u)" -ne 0 ] && { echo "Must run as root"; exit 1; }

# 1. Falcon present?
if [ ! -d "$APP" ]; then
  log "Falcon.app not installed. Nothing to do."
  exit 0
fi

# 2. Version gate
CUR=$(get_version)
[ -z "$CUR" ] && { log "Cannot read Falcon version. Aborting."; exit 1; }
log "Current: $CUR | Uninstall only if below $MIN_VERSION"
if ! ver_lt "$CUR" "$MIN_VERSION"; then
  log "Version is >= $MIN_VERSION. Not uninstalling."
  exit 0
fi

# 3. Uninstall
if [ -n "$TOKEN" ]; then
  log "Uninstalling with maintenance token..."
  echo "$TOKEN" | "$FALCONCTL" uninstall --maintenance-token >>"$LOG" 2>&1
else
  log "No token supplied. Trying uninstall without token (works only if uninstall protection is off)..."
  "$FALCONCTL" uninstall >>"$LOG" 2>&1
fi
RC=$?
log "falconctl exit code: $RC"

sleep 20

# 4. Verify
if [ -d "$APP" ] || pgrep -qi "falcond"; then
  log "FAILED: Falcon still present. Check token / uninstall protection / MDM approvals."
  exit 1
fi
log "SUCCESS: Falcon $CUR removed."
exit 0