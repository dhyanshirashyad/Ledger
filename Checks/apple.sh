#!/bin/bash
# Run from the repository root with Xcode selected. No credentials required.
set -euo pipefail
xcodebuild -version
swift --version
sim=$(xcrun simctl list devices available -j | python3 -c '
import json,sys
devices = json.load(sys.stdin)["devices"]
phones = [(tuple(int(n) for n in os.split("iOS-")[-1].split("-")), d["udid"])
          for os, group in devices.items() if ".iOS-" in os
          for d in group if d["name"].startswith("iPhone") and d["isAvailable"]]
if not phones or max(phones)[0][0] < 17: sys.exit("Install an iOS 17+ iPhone simulator")
print(max(phones)[1])')
args=(-project Ledger.xcodeproj -scheme Ledger -configuration Debug -destination "platform=iOS Simulator,id=$sim" -parallel-testing-enabled NO)
xcodebuild "${args[@]}" build-for-testing
xcodebuild "${args[@]}" test-without-building
xcodebuild -project Ledger.xcodeproj -scheme Ledger -configuration Release -destination 'generic/platform=iOS' LEDGER_HEALTH=YES CODE_SIGNING_ALLOWED=NO build
