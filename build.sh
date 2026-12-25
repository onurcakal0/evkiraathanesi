#!/bin/bash
# Ev Kıraathanesi derleme betiği. Xcode projesi gerekmez, yalnızca Swift derleyicisi yeterlidir.
#
#   ./build.sh             build/EvKiraathanesi.app üretir
#   ./build.sh --install   derler ve yalnızca /Applications klasörüne kurar
#   ./build.sh --test      iki oyunun kural testlerini çalıştırır
set -euo pipefail
cd "$(dirname "$0")"

MODE="${1:-}"
case "$MODE" in
    ""|--install|--test) ;;
    *) echo "Kullanım: ./build.sh [--install | --test]" >&2; exit 2 ;;
esac

if ! xcrun --find swiftc >/dev/null 2>&1; then
    echo "Swift derleyicisi bulunamadı. Önce şunu çalıştırın: xcode-select --install" >&2
    exit 1
fi

MIN_MACOS="13.0"
SWIFTC=(xcrun swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos$MIN_MACOS")
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if [ "$MODE" = "--test" ]; then
    "${SWIFTC[@]}" Sources/Shared/Shuffle.swift Sources/Pisti/Engine.swift Tests/Pisti/main.swift -o "$WORK/pisti-tests" &
    PISTI_PID=$!
    "${SWIFTC[@]}" Sources/Shared/Shuffle.swift Sources/Okey/{OkeyTiles,OkeyEngine,OkeyBot,RackLayout}.swift \
        Tests/Okey/main.swift -o "$WORK/okey-tests"
    "${SWIFTC[@]}" Sources/Shared/Kantin.swift Tests/Kantin/main.swift -o "$WORK/kantin-tests"
    wait "$PISTI_PID"
    "$WORK/pisti-tests" > "$WORK/pisti.log" 2>&1 &
    PISTI_PID=$!
    STATUS=0
    "$WORK/kantin-tests" || STATUS=1
    "$WORK/okey-tests" || STATUS=1
    wait "$PISTI_PID" || STATUS=1
    cat "$WORK/pisti.log"
    exit "$STATUS"
fi

# Paket geçici klasörde hazırlanır: iCloud ile eşitlenen klasörlerin ek öznitelikleri imzayı bozabilir.
APP="$WORK/EvKiraathanesi.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$WORK/AppIcon.iconset"

echo "Derleniyor..."
"${SWIFTC[@]}" Sources/Pisti/Engine.swift Sources/Shared/{Shuffle,Appearance,CardArt}.swift \
    Sources/Okey/{OkeyTiles,TileArt}.swift Tools/main.swift -o "$WORK/makeicon" &
ICON_PID=$!
"${SWIFTC[@]}" -whole-module-optimization Sources/*/*.swift -o "$APP/Contents/MacOS/EvKiraathanesi"
wait "$ICON_PID"

ditto Resources/Sounds "$APP/Contents/Resources/Sounds"
ditto Resources/Voices "$APP/Contents/Resources/Voices"

echo "Simge çiziliyor..."
"$WORK/makeicon" "$WORK/AppIcon.iconset"
iconutil -c icns "$WORK/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Ev Kıraathanesi</string>
    <key>CFBundleDisplayName</key><string>Ev Kıraathanesi</string>
    <key>CFBundleIdentifier</key><string>local.evkiraathanesi</string>
    <key>CFBundleExecutable</key><string>EvKiraathanesi</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>3.0</string>
    <key>CFBundleVersion</key><string>3</string>
    <key>CFBundleDevelopmentRegion</key><string>tr</string>
    <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.card-games</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
printf 'APPL????' > "$APP/Contents/PkgInfo"

xattr -cr "$APP"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

# Uygulama tek yerde durur; aynı kimlikli eski kopya kalırsa Spotlight ve Launchpad'de birden çok simge görünür.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
remove_app() {
    [ -d "$1/EvKiraathanesi.app" ] || return 0
    "$LSREGISTER" -u "$1/EvKiraathanesi.app" 2>/dev/null || true
    rm -rf "$1/EvKiraathanesi.app"
}
install_app() {
    remove_app "$1"
    ditto "$APP" "$1/EvKiraathanesi.app"
    "$LSREGISTER" -f "$1/EvKiraathanesi.app"
    echo "Hazır: $1/EvKiraathanesi.app"
}

if [ "$MODE" = "--install" ]; then
    remove_app "$PWD/build"
    if [ -w /Applications ]; then
        install_app /Applications
    else
        mkdir -p "$HOME/Applications"
        install_app "$HOME/Applications"
    fi
else
    mkdir -p build
    touch build/.metadata_never_index   # Spotlight geliştirme çıktısını listelemesin
    install_app "$PWD/build"
fi
