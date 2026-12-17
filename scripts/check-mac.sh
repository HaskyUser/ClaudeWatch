#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if ! command -v xcodebuild >/dev/null; then
  echo 'Установите Xcode и выберите его в xcode-select.' >&2
  exit 1
fi
plutil -lint ClaudeWatch.xcodeproj/project.pbxproj
xcodebuild -list -project ClaudeWatch.xcodeproj
xcodebuild -project ClaudeWatch.xcodeproj -scheme ClaudePhone -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath DerivedData/Phone CODE_SIGNING_ALLOWED=NO build
xcodebuild -project ClaudeWatch.xcodeproj -scheme ClaudeWatch -sdk watchsimulator -destination 'generic/platform=watchOS Simulator' -derivedDataPath DerivedData/Watch CODE_SIGNING_ALLOWED=NO build
