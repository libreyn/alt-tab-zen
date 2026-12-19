#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export LC_ALL=C
# A local rehearsal signs from a temporary copy outside the source checkout.
account=${SWITCHZEN_SPARKLE_ACCOUNT:-$(git -C "${2:-.}" config --local --get switchzen.sparkleAccount || true)}
: "${account:?Set switchzen.sparkleAccount in local Git config or export SWITCHZEN_SPARKLE_ACCOUNT}"
version=$(plutil -extract CFBundleShortVersionString raw Info.plist)
asset="$(plutil -extract assetPrefix raw ZenApp.json)-$version.dmg"
case "${1:-release}" in
    release)
        name="release/$asset"
        ./notarize.sh verify-image "dist/$name"
        ;;
    dev)
        name="$asset"
        cp "dist/dev/SwitchZen-$version-dev.dmg" "dist/$asset"
        (cd dist && shasum -a 256 "$asset" > "$asset.sha256")
        ;;
    *) echo "Usage: ./sign-release.sh [dev|release]" >&2; exit 2 ;;
esac
out="dist/$(dirname "$name")"
(cd "$out" && shasum -a 256 -c "$asset.sha256")
tools=$(dirname "$(find .build/artifacts -name generate_appcast -type f -print -quit)")
bundle=$(plutil -extract CFBundleIdentifier raw Info.plist)
expected=$(plutil -extract SUPublicEDKey raw Info.plist)
test "$("$tools/generate_keys" --account "$account" -p)" = "$expected"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp "dist/$name" "$stage/"
base="https://github.com/thezensuite/switch-zen/releases/download/v$version"
"$tools/generate_appcast" --account "$account" --download-url-prefix "$base/" "$stage"
grep -Fq "$base/$asset" "$stage/appcast.xml"
grep -Fq "<sparkle:bundleIdentifier>$bundle</sparkle:bundleIdentifier>" "$stage/appcast.xml"
grep -q 'sparkle:edSignature=' "$stage/appcast.xml"
signature=$(sed -n 's/.*sparkle:edSignature="\([^"]*\)".*/\1/p' "$stage/appcast.xml")
"$tools/sign_update" --account "$account" --verify "$stage/appcast.xml"
"$tools/sign_update" --account "$account" --verify "$stage/$asset" "$signature"
mv "$stage/appcast.xml" "$out/appcast.xml"
