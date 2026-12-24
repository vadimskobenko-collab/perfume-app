#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
xcodegen generate
for target in Gagarin Minina; do
  xcodebuild -project PerfumeStores.xcodeproj -scheme "$target" -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath "build/$target" CODE_SIGNING_ALLOWED=NO build
done
