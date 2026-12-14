#!/bin/zsh
# Removes the pane and the background copy job. Keeps the copied records in
# ~/Library/Application Support/AirPodsHealth (delete that folder yourself if you want them gone).
sudo launchctl bootout system/local.airpodshealth.sync 2>/dev/null
sudo rm -f /Library/LaunchDaemons/local.airpodshealth.sync.plist
sudo rm -rf "/Library/Application Support/AirPodsHealth"
rm -rf ~/Library/PreferencePanes/AirPodsHealth.prefPane
echo "Removed. Copied records are still in ~/Library/Application Support/AirPodsHealth"
