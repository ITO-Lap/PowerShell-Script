#!/bin/bash
# Upgrade existing CrowdStrike Falcon sensor on macOS if version < MIN_VERSION.
# Endpoint Central Custom Script, run as root. Falcon .pkg is attached as Dependency File.

MIN_VERSION="7.36"
APP="/Applications/Falcon.app"
FALCONCTL="$APP/Contents/Resources/falconctl"
CID="C5BE3747226C4E6DB855EDD9415AB336-5F"
PKG_URL=""          # optional fallback download URL
PKG_SHA256=""       # optional checksum from Falcon console
LOG="/var/log/falcon_upgrade.log"

log() { echo "[$(date '+%F %T')] $*" | tee -a "$LOG"; }
ver_lt() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$1" ]; }
get_version() {
  local v
  v=$(defaults read "$APP/Contents/Info" CFBundleShortVersionString 2>/dev/null)
  [ -z "$v" ] && v=$("$FALCONCTL" stats 2>/dev/null | awk -F': *' '/[Vv]ersion/ {print $2; exit}')
  echo "$v"
}

[ "$(id -u)" -ne 0 ] && { echo "Must run as root"; exit 1; }

# 1. Only upgrade existing installs
if [ ! -d "$APP" ]; then
  log "Falcon.app not installed. Skipping."
  exit 0
fi

# 2. Version check
CUR=$(get_version)
[ -z "$CUR" ] && { log "Cannot read Falcon version."; exit 1; }
log "Current: $CUR | Minimum: $MIN_VERSION"
if ! ver_lt "$CUR" "$MIN_VERSION"; then
  log "Already >= $MIN_VERSION. Nothing to do."
  exit 0
fi

# 3. Disk space (need ~1 GB)
FREE_MB=$(df -m / | awk 'NR==2 {print $4}')
[ "${FREE_MB:-0}" -lt 1024 ] && { log "Low disk space (${FREE_MB} MB)."; exit 1; }

# 4. Locate the package (dependency file)
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PKG_LOCAL="$(ls -1 "$SCRIPT_DIR"/*.pkg 2>/dev/null | head -1)"
if [ -z "$PKG_LOCAL" ]; then
  PKG_LOCAL="$(find /private/var/tmp /tmp /Library/Application\ Support -maxdepth 5 -iname '*falcon*.pkg' 2>/dev/null | head -1)"
fi
if [ -z "$PKG_LOCAL" ] && [ -n "$PKG_URL" ]; then
  PKG_LOCAL="/tmp/FalconSensorMacOS.pkg"
  curl -fsSL --retry 3 --connect-timeout 30 -o "$PKG_LOCAL" "$PKG_URL" || { log "Download failed."; exit 1; }
fi
if [ -z "$PKG_LOCAL" ] || [ ! -f "$PKG_LOCAL" ]; then
  log "Falcon .pkg not found."
  exit 1
fi
log "Using package: $PKG_LOCAL"

# 5. Integrity checks
if [ -n "$PKG_SHA256" ]; then
  ACTUAL=$(shasum -a 256 "$PKG_LOCAL" | awk '{print $1}')
  [ "$ACTUAL" != "$PKG_SHA256" ] && { log "SHA256 mismatch."; exit 1; }
fi
pkgutil --check-signature "$PKG_LOCAL" >>"$LOG" 2>&1 || log "WARNING: signature check did not pass."

# 6. Install (in-place upgrade)
log "Installing..."
if ! installer -pkg "$PKG_LOCAL" -target / >>"$LOG" 2>&1; then
  log "Installer failed."
  exit 1
fi

# 7. Wait for sensor
sleep 30

# 8. Re-apply CID only if missing
if ! "$FALCONCTL" stats 2>/dev/null | grep -qi "customerid"; then
  log "CID not detected. Applying license."
  "$FALCONCTL" license "$CID" >>"$LOG" 2>&1 || log "falconctl license failed."
  sleep 15
fi

# 9. Verify
NEW=$(get_version)
log "Version after upgrade: $NEW"
"$FALCONCTL" stats 2>&1 | head -20 | tee -a "$LOG"
if ver_lt "$NEW" "$MIN_VERSION"; then
  log "FAILED: still below $MIN_VERSION"
  exit 1
fi
log "SUCCESS: Falcon at $NEW"
exit 0