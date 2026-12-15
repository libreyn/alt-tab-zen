#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
    "") names=(ZenTarget ZenStart) ;;
    --fixtures) names=(ZenTarget ZenStart ZenEmpty) ;;
    *) echo "Usage: $0 [--fixtures]" >&2; exit 2 ;;
esac
stage=$(mktemp -d)
cleanup() {
    # These jobs belong to this invocation only.
    for pid in $(jobs -pr); do
        kill "$pid" 2>/dev/null || true
    done
    wait 2>/dev/null || true
    rm -rf "$stage"
}
trap cleanup EXIT
swiftc -parse-as-library WindowChoice.swift -o "$stage/window-check"
for name in "${names[@]}"; do
    app="$stage/$name.app"
    mkdir -p "$app/Contents/MacOS"
    cp "$stage/window-check" "$app/Contents/MacOS/$name"
    cat > "$app/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.chanjeon-dev.AltTabZen.test.$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>$name</string>
</dict></plist>
EOF
    codesign --force --sign - "$app"
done
cd "$stage"
if [[ "${1:-}" == --fixtures ]]; then
    ./ZenEmpty.app/Contents/MacOS/ZenEmpty 0 --interactive &
    ./ZenTarget.app/Contents/MacOS/ZenTarget 2 --interactive &
    ./ZenStart.app/Contents/MacOS/ZenStart 1 --interactive
else
    ./window-check
fi
