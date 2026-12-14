#!/bin/sh
# Runs as root from launchd (local.airpodshealth.sync). Copies the AirPods records macOS's uarpd
# keeps in a root-only folder into the user's Library so the settings pane can read them.
# Old copies are kept, so history builds up beyond the week uarpd keeps. Read-only on the source.
U="__USER__"
SRC=/var/db/accessoryupdater/uarpd/sysdiagnose/assets/metrics
HOME_DIR=$(/usr/bin/dscl . -read "/Users/$U" NFSHomeDirectory | /usr/bin/awk '{print $2}')
DST="$HOME_DIR/Library/Application Support/AirPodsHealth"

[ -d "$SRC" ] || exit 0
/bin/mkdir -p "$DST/metrics"
/usr/bin/rsync -a "$SRC/" "$DST/metrics/"
# Paired AirPods (names + left/right/case serial numbers) so the pane can group parts into sets.
/usr/bin/sudo -u "$U" /usr/sbin/system_profiler SPBluetoothDataType -json > "$DST/devices.json.tmp" 2>/dev/null \
  && /bin/mv "$DST/devices.json.tmp" "$DST/devices.json"
/usr/sbin/chown -R "$U" "$DST"
/bin/chmod 700 "$DST"
