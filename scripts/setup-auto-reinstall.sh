#!/bin/bash
# Installs or updates the launchd agent that keeps Spendly installed on the iPhone.
# Usage: setup-auto-reinstall.sh <device-id>
# The agent runs every 30 minutes from 08:15 to 22:45, so an iPhone that was locked or away at one
# run is tried again soon. The minutes keep it clear of another project's agent, which runs at :00
# and :30.
# Remove: launchctl bootout gui/$(id -u)/com.sameetasadullah.spendly.reinstall
#         rm ~/Library/LaunchAgents/com.sameetasadullah.spendly.reinstall.plist
set -euo pipefail

DEVICE="${1:?usage: setup-auto-reinstall.sh <device-id>}"
LABEL="com.sameetasadullah.spendly.reinstall"
BASE="$HOME/Library/Application Support/Spendly"
SCRIPT="$BASE/install-on-iphone.sh"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

mkdir -p "$BASE" "$HOME/Library/LaunchAgents"
install -m 755 "$(dirname "$0")/install-on-iphone.sh" "$SCRIPT"
rm -f "$BASE/last-install"

times=""
for hour in $(seq 8 22); do
    for minute in 15 45; do
        times+="        <dict><key>Hour</key><integer>$hour</integer><key>Minute</key><integer>$minute</integer></dict>
"
    done
done

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$SCRIPT</string>
        <string>$DEVICE</string>
        <string>2</string>
    </array>
    <key>StartCalendarInterval</key>
    <array>
$times    </array>
    <key>StandardOutPath</key>
    <string>$BASE/reinstall.log</string>
    <key>StandardErrorPath</key>
    <string>$BASE/reinstall.log</string>
</dict>
</plist>
EOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"
echo "Agent $LABEL runs every 30 minutes from 08:15 to 22:45 and reinstalls when the iPhone can be reached and the installed build has 2 days or less left."
