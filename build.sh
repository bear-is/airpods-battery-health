#!/bin/zsh
# Build the System Settings pane (build/AirPodsHealth.prefPane) and the snapshot test tool (build/snapshot).
set -e
cd "${0:A:h}"
mkdir -p build
SDK=$(xcrun --show-sdk-path)
FLAGS=(-O -sdk "$SDK" -target arm64-apple-macos14 -swift-version 5)

# Snapshot tool
swiftc "${FLAGS[@]}" -o build/snapshot Sources/Shared/*.swift Sources/Snapshot/main.swift

# Pane bundle
P=build/AirPodsHealth.prefPane/Contents
rm -rf build/AirPodsHealth.prefPane
mkdir -p $P/MacOS $P/Resources
swiftc "${FLAGS[@]}" -parse-as-library -emit-library -module-name AirPodsHealthPane \
  -framework PreferencePanes -o $P/MacOS/AirPodsHealth Sources/Shared/*.swift Sources/Pane/Pane.swift
cat > $P/Info.plist <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.airpodshealth.pane</string>
  <key>CFBundleName</key><string>AirPods Battery</string>
  <key>CFBundleExecutable</key><string>AirPodsHealth</string>
  <key>CFBundlePackageType</key><string>BNDL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>NSPrincipalClass</key><string>AirPodsHealthPane</string>
  <key>NSPrefPaneIconLabel</key><string>AirPods Battery</string>
  <key>NSPrefPaneIconFile</key><string>icon.icns</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
</dict></plist>
EOF
# Icon: the SF Symbol "airpodspro" on a rounded tile, rendered by the snapshot tool's sibling script.
[[ -f Resources/icon.icns ]] && cp Resources/icon.icns $P/Resources/
codesign --force --sign - --deep build/AirPodsHealth.prefPane
echo "built build/AirPodsHealth.prefPane and build/snapshot"
