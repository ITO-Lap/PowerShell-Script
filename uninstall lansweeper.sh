#!/bin/bash
# Uninstall Lansweeper Agent (LsAgent) on macOS - run as root via Endpoint Central

LOG="/var/log/lansweeper_uninstall.log"
exec >>"$LOG" 2>&1
echo "=== $(date) Lansweeper uninstall started ==="

PATTERN="lansweeper|lsagent"

# 0. Run the vendor uninstaller if present (BitRock-style installers ship one)
for u in /Applications/Lansweeper*/uninstall* /Applications/LsAgent*/uninstall* \
         /Library/Lansweeper*/uninstall* /opt/lansweeper*/uninstall*; do
  [ -e "$u" ] || continue
  bin="$u"
  [ -d "$u" ] && bin=$(find "$u" -type f -perm +111 -path "*MacOS*" 2>/dev/null | head -n1)
  [ -x "$bin" ] || continue
  echo "Running vendor uninstaller: $bin"
  "$bin" --mode unattended 2>/dev/null
done

# 1. Stop and remove launchd jobs
for dir in /Library/LaunchDaemons /Library/LaunchAgents; do
  find "$dir" -maxdepth 1 -type f \( -iname "*lansweeper*.plist" -o -iname "*lsagent*.plist" \) 2>/dev/null |
  while read -r plist; do
    echo "Unloading $plist"
    launchctl bootout system "$plist" 2>/dev/null || launchctl unload -w "$plist" 2>/dev/null
    rm -f "$plist"
  done
done

# 2. Kill remaining processes
pkill -f -i lansweeper 2>/dev/null
pkill -f -i lsagent 2>/dev/null
sleep 2

# 3. Remove app and support files
rm -rf /Applications/Lansweeper* /Applications/LsAgent* \
       /Applications/*/LsAgent* \
       "/Library/Application Support/Lansweeper"* \
       /Library/Lansweeper* /Library/LsAgent* \
       /usr/local/lansweeper* /usr/local/LsAgent* \
       /opt/lansweeper* /opt/LsAgent* \
       /Library/Logs/Lansweeper* /var/log/lansweeper* 2>/dev/null

# 3b. Per-user leftovers (installer copies)
for home in /Users/*; do
  [ -d "$home" ] || continue
  rm -rf "$home"/Downloads/LsAgent* "$home"/Desktop/LsAgent* \
         "$home"/Applications/LsAgent* \
         "$home"/Library/Application\ Support/Lansweeper* 2>/dev/null
done

# 4. Forget package receipts
for pkg in $(pkgutil --pkgs | grep -iE "$PATTERN"); do
  echo "Forgetting receipt $pkg"
  pkgutil --forget "$pkg"
done

# 5. Verify
LEFTOVER=$(find /Applications /Library /opt /usr/local -maxdepth 3 \
  \( -iname "*lansweeper*" -o -iname "*lsagent*" \) 2>/dev/null)

if pgrep -fiE "$PATTERN" >/dev/null || pkgutil --pkgs | grep -qiE "$PATTERN" || [ -n "$LEFTOVER" ]; then
  echo "Uninstall incomplete. Remaining: $LEFTOVER"
  exit 1
fi

echo "Lansweeper removed successfully"
exit 0