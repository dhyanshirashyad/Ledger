#!/bin/bash
# Run locally from the repository root. No account, provisioning or upload.
set -euo pipefail
mode=${1:-all}
case "$mode" in
  all|baseline|device) ;;
  *) echo "Usage: bash Checks/apple.sh [all|baseline|device]" >&2; exit 2 ;;
esac
xcodebuild -version
swift --version
cache="${LEDGER_BUILD_DIR:-$HOME/Library/Developer/Xcode/DerivedData/LedgerChecks}"
mkdir -p "$cache"
base=(-project Ledger.xcodeproj -scheme Ledger -derivedDataPath "$cache")
device() {
    local health="$1"
    local app="$cache/Build/Products/Release-iphoneos/Ledger.app"
    echo "Unsigned iPhone build, HealthKit $health"
    xcodebuild "${base[@]}" -configuration Release -destination 'generic/platform=iOS' \
        CODE_SIGNING_ALLOWED=NO LEDGER_HEALTH="$health" build
    test -f "$app/Ledger"
    test -d "$app/Ledger.momd" || { echo "Missing compiled Ledger model"; exit 1; }
    if [[ "$health" == YES ]]; then
        for purpose in NSHealthShareUsageDescription NSHealthUpdateUsageDescription; do
            plutil -extract "$purpose" raw -o - "$app/Info.plist"
        done
    fi
}
device NO
if [[ "$mode" == device ]]; then exit 0; fi

sim=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices = json.load(sys.stdin)["devices"]
phones = [(tuple(int(n) for n in os.split("iOS-")[-1].split("-")), d["state"]=="Booted", d["udid"])
          for os, group in devices.items() if ".iOS-" in os
          for d in group if d["name"].startswith("iPhone") and d["isAvailable"]]
if not phones or max(phones)[0][0] < 17: sys.exit("Install an iOS 17+ iPhone simulator")
print(max(phones)[2])')
args=("${base[@]}" -configuration Debug -destination "platform=iOS Simulator,id=$sim" -parallel-testing-enabled NO)
xcodebuild "${args[@]}" LEDGER_HEALTH=NO build-for-testing
results=$(mktemp -d "$cache/Run.XXXXXXXX")/Ledger.xcresult
echo "Simulator results: $results"
xcodebuild "${args[@]}" -resultBundlePath "$results" LEDGER_HEALTH=NO test-without-building
if [[ "$mode" == all ]]; then device YES; fi
