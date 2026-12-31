#!/bin/bash
set -euo pipefail
mkdir -p out/ui work
if [ -d /Applications/Xcode_27.2.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode_27.2.app/Contents/Developer
fi
xcodebuild -version | tee out/ui/runtime.txt
xcrun --sdk macosx clang -Wall -Wextra -Werror -O2 tests/ios/check.c -framework CoreGraphics -framework CoreFoundation -framework ImageIO -o work/check
xcrun simctl list devices available --json > work/devices.json
udid=$(python3 - <<'PY'
import json, re, sys
with open("work/devices.json") as f:
    devices = json.load(f)["devices"]
options = []
for runtime, group in devices.items():
    match = re.search(r"[.]iOS-27-(\d+)(?:-\d+)?$", runtime)
    if not match:
        continue
    minor = int(match[1])
    for device in group:
        name = device["name"]
        if device.get("isAvailable", True) and name.startswith("iPhone"):
            options.append((minor != 2, -minor, name != "iPhone 17", name, runtime, device["udid"]))
if not options:
    sys.exit("No available iOS 27 iPhone in " + str(list(devices)))
*_, name, runtime, udid = min(options)
with open("out/ui/runtime.txt", "a") as f:
    print(name, runtime, udid, file=f)
print(udid)
PY
)
cat out/ui/runtime.txt
cleanup() { xcrun simctl shutdown "$udid" || true; }
trap cleanup EXIT
xcrun simctl bootstatus "$udid" -b | tee out/ui/boot.txt
capture() {
    local name=$1
    for delay in 4 6 10 15; do
        sleep "$delay"
        if xcrun simctl io "$udid" screenshot --type=png "out/ui/$name.png" &&
           work/check "out/ui/$name.png"; then return 0; fi
    done
    return 1
}
capture 01-home
xcrun simctl launch "$udid" com.apple.Preferences | tee out/ui/settings.txt
grep -Eq 'com.apple.Preferences: [1-9][0-9]*' out/ui/settings.txt
capture 02-settings
work/check out/ui/01-home.png out/ui/02-settings.png | tee out/ui/pixels.txt
xcrun simctl terminate "$udid" com.apple.Preferences
capture 03-return
{
    echo '### Apple Simulator UI reference'
    echo
    echo 'The images are from CoreSimulator on macOS. They do not test Windows guest execution.'
    echo
    cat out/ui/runtime.txt out/ui/settings.txt out/ui/pixels.txt
} >> "$GITHUB_STEP_SUMMARY"
