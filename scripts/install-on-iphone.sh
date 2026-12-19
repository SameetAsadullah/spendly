#!/bin/bash
# Builds origin/main from a separate clean checkout and installs it over the app on the iPhone.
# Usage: install-on-iphone.sh <device-id> [days-left]
# With days-left, it skips while the installed build has more than that many days left.
# The launchd agent runs a copy in ~/Library/Application Support/Spendly, because launchd jobs
# cannot read ~/Documents without a privacy prompt. Run scripts/setup-auto-reinstall.sh after a change.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

DEVICE="${1:?usage: install-on-iphone.sh <device-id> [days-left]}"
DAYS_LEFT="${2:-0}"
BUNDLE_ID="com.sameetasadullah.spendly"
REPO_URL="https://github.com/SameetAsadullah/spendly.git"
BASE="$HOME/Library/Application Support/Spendly"
CHECKOUT="$BASE/checkout"
DERIVED="$BASE/DerivedData"
APP="$DERIVED/Build/Products/Debug-iphoneos/Spendly.app"
# Expiry of the installed build's provisioning profile, in seconds since 1970.
EXPIRES="$BASE/expires"
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"

log() { echo "$(date '+%F %T') $1"; }
notify() { osascript -e "display notification \"$1\" with title \"Spendly reinstall\"" >/dev/null 2>&1 || true; }
fail() { log "FAILED: $1"; notify "Failed: $1"; exit 1; }
profile_field() { security cms -D -i "$1" 2>/dev/null | plutil -extract "$2" raw -o - - 2>/dev/null; }
profile_devices() { security cms -D -i "$1" 2>/dev/null | plutil -extract ProvisionedDevices json -o - - 2>/dev/null; }

# A free profile lasts 7 days from its creation and Xcode reuses it until then.
# Removing the cached one makes Xcode fetch a new profile, so each install gets 7 full days.
remove_cached_profile() {
    for profile in "$PROFILES"/*.mobileprovision; do
        [[ -f "$profile" ]] || continue
        [[ "$(profile_field "$profile" Name)" == "iOS Team Provisioning Profile: $BUNDLE_ID" ]] && rm -f "$profile"
    done
    return 0
}

build() {
    xcodebuild -project "$CHECKOUT/Spendly.xcodeproj" -scheme Spendly -configuration Debug \
        -destination "$1" -derivedDataPath "$DERIVED" -allowProvisioningUpdates "${@:2}" -quiet build
}

hours_left=-1
[[ -f "$EXPIRES" ]] && hours_left=$(( ($(cat "$EXPIRES") - $(date +%s)) / 3600 ))
(( DAYS_LEFT > 0 && hours_left > DAYS_LEFT * 24 )) && exit 0

# The agent runs every 30 minutes, so an iPhone that cannot be reached, for example when it is
# locked and idle or on another network, is only logged. It notifies when the installed build has
# less than 6 hours left. The time limit stops an iPhone that never answers, for example one
# without its developer disk image.
if ! xcrun devicectl --timeout 30 device info details --device "$DEVICE" >/dev/null 2>&1; then
    log "iPhone cannot be reached, skipped"
    if [[ -f "$EXPIRES" ]] && (( hours_left < 6 )); then
        notify "Spendly expires in $hours_left h. Unlock the iPhone on the same Wi-Fi as the Mac."
    fi
    exit 0
fi

log "start"
xcodebuild -checkFirstLaunchStatus || fail "Xcode needs its update to finish. Open Xcode once."

mkdir -p "$BASE"
[[ -d "$CHECKOUT/.git" ]] || git clone -q "$REPO_URL" "$CHECKOUT" || fail "git clone"
git -C "$CHECKOUT" fetch -q origin main || fail "git fetch"
git -C "$CHECKOUT" reset -q --hard origin/main
git -C "$CHECKOUT" clean -qfdx
commit=$(git -C "$CHECKOUT" rev-parse --short HEAD)

(cd "$CHECKOUT" && xcodegen generate --quiet) || fail "xcodegen"
remove_cached_profile
# After a new sign-in, the team has no registered devices, and a build for any iPhone cannot
# register one. A build for the iPhone itself registers it. It needs a new profile, because Xcode
# skips registration while a cached one exists.
if ! build "generic/platform=iOS" || [[ "$(profile_devices "$APP/embedded.mobileprovision")" != *"\"$DEVICE\""* ]]; then
    log "registering the iPhone with the team"
    remove_cached_profile
    build "id=$DEVICE" -allowProvisioningDeviceRegistration \
        || fail "registration of the iPhone. Is it unlocked and on the same Wi-Fi?"
    remove_cached_profile
    build "generic/platform=iOS" || fail "build of $commit. Check the Apple ID in Xcode → Settings → Accounts."
fi
xcrun devicectl device install app --device "$DEVICE" "$APP" \
    || fail "install. Is the iPhone on the same Wi-Fi and unlocked?"

expiry=$(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$(profile_field "$APP/embedded.mobileprovision" ExpirationDate)" +%s) \
    || fail "could not read the profile expiry of $commit"
echo "$expiry" > "$EXPIRES"
until_text=$(date -r "$expiry" '+%-d %b %H:%M')
log "installed $commit, runs until $until_text"
notify "Installed $commit. It runs until $until_text."
