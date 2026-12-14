#!/bin/zsh
# Copy the Mac uarpd metrics + captures into a folder (read-only copy), owned by the user.
dst="${1:?usage: grabmac.sh <output folder>}"
mkdir -p $dst
sudo cp -R /var/db/accessoryupdater/uarpd/sysdiagnose/assets/metrics /var/db/accessoryupdater/uarpd/pcapfiles /var/db/accessoryupdater/uarpd/device/assets/mappedanalytics $dst/ && sudo chown -R $(id -un) $dst && echo "COPIED $(find $dst -type f | wc -l) files"
