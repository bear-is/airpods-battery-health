#!/bin/zsh
# Installs the "AirPods Battery" System Settings pane (for this user) and the background copy job (system-wide, needs admin).
set -e
cd "${0:A:h}"
[[ -d build/AirPodsHealth.prefPane ]] || ./build.sh
ME=$(id -un)

echo "1/3  Pane -> ~/Library/PreferencePanes"
mkdir -p ~/Library/PreferencePanes
rm -rf ~/Library/PreferencePanes/AirPodsHealth.prefPane
cp -R build/AirPodsHealth.prefPane ~/Library/PreferencePanes/

echo "2/3  Copy job -> /Library/Application Support/AirPodsHealth (admin password needed)"
sudo mkdir -p "/Library/Application Support/AirPodsHealth"
sed "s/__USER__/$ME/" support/sync.sh | sudo tee "/Library/Application Support/AirPodsHealth/sync.sh" >/dev/null
sudo chown -R root:wheel "/Library/Application Support/AirPodsHealth"
sudo chmod 755 "/Library/Application Support/AirPodsHealth/sync.sh"

echo "3/3  Start it (launchd: local.airpodshealth.sync)"
sudo install -m 644 -o root -g wheel support/local.airpodshealth.sync.plist /Library/LaunchDaemons/
sudo launchctl bootout system/local.airpodshealth.sync 2>/dev/null || true
sudo launchctl bootstrap system /Library/LaunchDaemons/local.airpodshealth.sync.plist
sleep 3
ls "$HOME/Library/Application Support/AirPodsHealth" >/dev/null 2>&1 && echo "Records copied." || echo "No records copied yet."
open "x-apple.systempreferences:local.airpodshealth.pane" || true
echo "Done. Look for \"AirPods Battery\" at the bottom of the System Settings sidebar. Remove with ./uninstall.sh"
