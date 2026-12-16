#!/usr/bin/env bash
# CI and tagged releases ship the same universal app. Only tags override
# the version committed in the project.
set -euo pipefail
zip_path=${1:?expected output ZIP path}
shift

xcodebuild build \
    -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
    -derivedDataPath "$RUNNER_TEMP/DerivedData" \
    -destination 'generic/platform=macOS' \
    CURRENT_PROJECT_VERSION="$GITHUB_RUN_NUMBER" CODE_SIGNING_ALLOWED=NO "$@"

# create-dmg copies the contents of its input folder. Give it one complete
# bundle, without the other products Xcode writes beside the app.
app="$RUNNER_TEMP/dmg-root/$SCHEME.app"
mkdir "$RUNNER_TEMP/dmg-root"
ditto "$RUNNER_TEMP/DerivedData/Build/Products/Release/$SCHEME.app" "$app"
for arch in arm64 x86_64; do
    lipo "$app/Contents/MacOS/$SCHEME" -verify_arch "$arch"
done

# Apple Silicon requires at least an ad-hoc signature to launch. Gatekeeper
# still warns because the app has no Developer ID signature or notarization.
codesign --force --deep --sign - "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$zip_path"
