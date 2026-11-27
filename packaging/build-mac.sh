#!/bin/sh
# Build the release CleanShare.app and zip it for the Homebrew cask.
#
#   packaging/build-mac.sh <version>
#
# Writes dist/release/CleanShare-<version>.zip. The app is ad-hoc signed
# (CODE_SIGN_IDENTITY=-), so the build needs no developer certificate and runs
# anywhere, but Apple has not notarized it: Gatekeeper will ask before the
# first launch on another Mac. A Developer ID build would replace the identity.
set -eu

if [ $# -ne 1 ]; then
	sed -n '2,7p' "$0" | sed 's/^# \{0,1\}//'
	exit 2
fi
version=$1
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

xcodegen generate
xcodebuild -project CleanShare.xcodeproj -scheme CleanShareMac -configuration Release \
	-derivedDataPath build CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- \
	PROVISIONING_PROFILE_SPECIFIER= -quiet build

app=build/Build/Products/Release/CleanShare.app
[ -d "$app" ] || { echo "missing $app" >&2; exit 1; }

mkdir -p dist/release
ditto -c -k --sequesterRsrc --keepParent "$app" "dist/release/CleanShare-$version.zip"
echo "dist/release/CleanShare-$version.zip"
