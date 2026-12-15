#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Keep test images distinct. A missing identity must never downgrade a release.
mode=${1:-dev}
case "$mode" in
    release)
        : "${SIGN_IDENTITY:?Set SIGN_IDENTITY to a Developer ID Application identity}"
        : "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool keychain profile}"
        ;;
    local)
        : "${SIGN_IDENTITY:?Set SIGN_IDENTITY to your persistent code signing identity}"
        ;;
    dev) ;;
    *) echo "Usage: ./build.sh [dev|local|release]" >&2; exit 2 ;;
esac
if [[ "$mode" != dev && "$SIGN_IDENTITY" == - ]]; then
    echo "A persistent identity is required" >&2
    exit 2
fi

version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Info.plist)
name="AltTabZen-$version"
if [[ "$mode" != release ]]; then name="$name-$mode"; fi
mkdir -p dist
stage=$(mktemp -d "${TMPDIR:-/tmp}/alttabzen.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/image/AltTabZen.app"
mkdir -p "$app/Contents/MacOS"
for arch in arm64 x86_64; do
    swift build -c release --arch "$arch"
    # Some toolchains share the products directory across architectures.
    bin=$(swift build -c release --arch "$arch" --show-bin-path)
    cp "$bin/AltTabZen" "$stage/AltTabZen-$arch"
done
exe="$app/Contents/MacOS/AltTabZen"
lipo -create "$stage/AltTabZen-arm64" "$stage/AltTabZen-x86_64" -output "$exe"
archs=$(lipo -archs "$exe")
for arch in arm64 x86_64; do
    if [[ " $archs " != *" $arch "* ]]; then
        echo "Missing $arch slice in AltTabZen (found: $archs)" >&2
        exit 1
    fi
done
strip -S "$exe"
icons="$stage/AppIcon.iconset"
mkdir -p "$icons" "$app/Contents/Resources"
for side in 16 32 128 256 512; do
    sips -z "$side" "$side" Resources/AppIcon.png --out "$icons/icon_${side}x${side}.png" >/dev/null
    sips -z "$((side*2))" "$((side*2))" Resources/AppIcon.png --out "$icons/icon_${side}x${side}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
cp Resources/MenuBarTemplate*.png "$app/Contents/Resources/"
cp -R Resources/en.lproj "$app/Contents/Resources/"
sparkle=$(find .build/artifacts -type d -name Sparkle.xcframework -print -quit)
test -n "$sparkle"
mkdir -p "$app/Contents/Frameworks"
ditto "$sparkle/macos-arm64_x86_64/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
cp "$(dirname "$sparkle")/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"
install -m 0644 .build/checkouts/zen-kit/LICENSE "$app/Contents/Resources/ZenKit-LICENSE.txt"
install -m 0644 LICENSE "$app/Contents/Resources/LICENSE.txt"
install -m 0644 NOTICE "$app/Contents/Resources/NOTICE.txt"
cp Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
xattr -cr "$app"

case "$mode" in
    dev) codesign --force --sign - "$app" ;;
    local) codesign --force --options runtime --timestamp=none --sign "$SIGN_IDENTITY" "$app" ;;
    release)
        codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
        codesign -dv --verbose=4 "$app" 2>&1 | grep '^Authority=Developer ID Application:'
        ;;
esac
codesign --verify --deep --all-architectures --strict "$app"
codesign -dr - "$app"
if [[ "$mode" != dev ]]; then
    requirement=$(codesign -dr - "$app" 2>&1 | sed -n 's/^designated => //p')
    if [[ -z "$requirement" || "$requirement" == *cdhash* ]]; then
        echo "Signature has no stable designated requirement" >&2
        exit 1
    fi
fi

ln -s /Applications "$stage/image/Applications"
image="$stage/$name.dmg"
hdiutil create -quiet -format UDZO -fs HFS+ -volname AltTabZen -srcfolder "$stage/image" "$image"
if [[ "$mode" == release ]]; then
    codesign --timestamp --sign "$SIGN_IDENTITY" "$image"
    xcrun notarytool submit "$image" --keychain-profile "$NOTARY_PROFILE" --wait --output-format plist > "$stage/notary.plist"
    status=$(plutil -extract status raw "$stage/notary.plist")
    if [[ "$status" != Accepted ]]; then
        plutil -p "$stage/notary.plist" >&2
        exit 1
    fi
    xcrun stapler staple "$image"
    xcrun stapler validate "$image"
    spctl --assess --type open --context context:primary-signature -v "$image"
fi
hdiutil verify -quiet "$image"
# Publish only the verified app and image. Avoid overwriting another signing mode's bundle.
out="dist/$mode"
mkdir -p "$out"
if [[ -e "$out/AltTabZen.app" ]]; then mv "$out/AltTabZen.app" "$stage/previous.app"; fi
mv "$app" "$out/AltTabZen.app"
mv "$image" "$out/"
(cd "$out" && LC_ALL=C shasum -a 256 "$name.dmg" > "$name.dmg.sha256")
echo "$out/$name.dmg"
