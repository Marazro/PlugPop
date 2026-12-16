#!/usr/bin/env bash
# Baut PlugPop.app und PlugPop.dmg nur mit den Command Line Tools (kein Xcode-Projekt).
# Start: im Projektordner  chmod +x build.sh && ./build.sh   → Ergebnis in ./build/
#
# Zum Weitergeben an andere (ohne Gatekeeper-Warnung) mit Apple-Developer-Account:
#   SIGN_IDENTITY="Developer ID Application: Vorname Nachname (TEAMID)" \
#   NOTARY_PROFILE="plugpop-notary" ./build.sh
# Ohne diese Variablen wird nur lokal (ad hoc) signiert – reicht für den eigenen Mac.
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="PlugPop"
BUNDLE_ID="app.plugpop.PlugPop"
# Version steht in der Datei VERSION (für Updates erhöhen, z. B. 1.0.1)
VERSION="$(tr -d '[:space:]' < VERSION 2>/dev/null || echo 1.0.0)"
BUILD_NUMBER="$VERSION"
MIN_MACOS="14.0"
SPARKLE_VERSION="2.11.0"

# Optionale Update-Einstellungen (Adresse des Appcasts, öffentlicher Schlüssel)
[ -f updates.env ] && . ./updates.env
FEED_URL="${FEED_URL:-}"
ED_PUBLIC_KEY="${ED_PUBLIC_KEY:-}"

BUILD_DIR="build"
# Testversion: PLUGPOP_TEST=1 ./build.sh  → build-test/PlugPop.app mit Dock-Symbol,
# und die Blasen sind auf Bildschirmfotos/Aufnahmen sichtbar (zum Testen und Zeigen).
PLUGPOP_TEST="${PLUGPOP_TEST:-}"
TEST_FLAGS=()
LSUI="<true/>"
if [ -n "$PLUGPOP_TEST" ]; then
    BUILD_DIR="build-test"
    TEST_FLAGS=(-D PLUGPOP_TEST)
    LSUI="<false/>"
fi
ARCH="$(uname -m)"   # arm64 auf dem MacBook Air M4

# hdiutil meldet seit macOS 26 „deprecated“ – harmlos, funktioniert weiter. Hinweis ausblenden,
# echte Fehler bleiben sichtbar.
hdiutil_q() { hdiutil "$@" 2> >(grep -v "is deprecated" >&2); }

say() { printf "\033[1;34m▸\033[0m %s\n" "$1"; }

if ! command -v swiftc >/dev/null 2>&1; then
    echo "swiftc fehlt. Installieren mit:  xcode-select --install" >&2
    exit 1
fi
SDK_PATH="$(xcrun --sdk macosx --show-sdk-path)"

# Das Projekt liegt in ~/Documents (iCloud). iCloud/Finder hängen dort erweiterte
# Attribute an Dateien, und codesign bricht dann mit „resource fork, Finder information,
# or similar detritus not allowed“ ab. Deshalb wird das Bundle in einem temporären
# Ordner außerhalb von iCloud gebaut und signiert und erst fertig nach ./build kopiert.
WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/plugpop-build.XXXXXX")"
trap 'rm -rf "$WORK_DIR"' EXIT
FINAL_APP="$BUILD_DIR/$APP_NAME.app"
APP_DIR="$WORK_DIR/$APP_NAME.app"
CONTENTS="$APP_DIR/Contents"

# Sparkle (Auto-Update) einmalig herunterladen und in Vendor/ ablegen
SPARKLE_DIR="Vendor/Sparkle"
if [ ! -d "$SPARKLE_DIR/Sparkle.framework" ]; then
    say "Lade Sparkle $SPARKLE_VERSION (einmalig)"
    mkdir -p "$SPARKLE_DIR"
    if curl -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz" \
        -o "$SPARKLE_DIR/sparkle.tar.xz" && tar -xf "$SPARKLE_DIR/sparkle.tar.xz" -C "$SPARKLE_DIR"; then
        rm -rf "$SPARKLE_DIR/sparkle.tar.xz" "$SPARKLE_DIR/Sparkle Test App.app" "$SPARKLE_DIR/Symbols"
        xattr -cr "$SPARKLE_DIR" 2>/dev/null || true
    else
        echo "  (Sparkle nicht geladen – App wird ohne Auto-Update gebaut)"
        rm -rf "$SPARKLE_DIR"
    fi
fi
SPARKLE_FLAGS=()
if [ -d "$SPARKLE_DIR/Sparkle.framework" ]; then
    SPARKLE_FLAGS=(-F "$SPARKLE_DIR" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
fi

say "Aufräumen"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR" "$CONTENTS/MacOS" "$CONTENTS/Resources"

say "Kompiliere Swift-Quellen ($ARCH, macOS $MIN_MACOS+)"
swiftc \
    -O -whole-module-optimization \
    -swift-version 5 \
    -target "$ARCH-apple-macos$MIN_MACOS" \
    -sdk "$SDK_PATH" \
    -module-name "$APP_NAME" \
    -framework AppKit -framework SwiftUI -framework IOKit \
    -framework CoreAudio -framework DiskArbitration -framework ServiceManagement \
    -framework IOBluetooth \
    ${SPARKLE_FLAGS[@]+"${SPARKLE_FLAGS[@]}"} \
    ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"} \
    -o "$CONTENTS/MacOS/$APP_NAME" \
    Sources/PlugPop/*.swift

say "Schreibe Info.plist"
cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>     <string>en</string>
    <key>CFBundleLocalizations</key>         <array><string>de</string><string>en</string></array>
    <key>CFBundleAllowMixedLocalizations</key><true/>
    <key>CFBundleExecutable</key>            <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>            <string>$BUNDLE_ID</string>
    <key>CFBundleInfoDictionaryVersion</key> <string>6.0</string>
    <key>CFBundleName</key>                  <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>           <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>           <string>APPL</string>
    <key>CFBundleShortVersionString</key>    <string>$VERSION</string>
    <key>CFBundleVersion</key>               <string>$BUILD_NUMBER</string>
    <key>CFBundleIconFile</key>              <string>AppIcon</string>
    <key>LSMinimumSystemVersion</key>        <string>$MIN_MACOS</string>
    <key>LSUIElement</key>                   $LSUI
    <key>LSApplicationCategoryType</key>     <string>public.app-category.utilities</string>
    <key>NSHighResolutionCapable</key>       <true/>
    <key>NSSupportsAutomaticTermination</key><false/>
$( [ -n "$FEED_URL" ] && printf '    <key>SUFeedURL</key><string>%s</string>\n    <key>SUPublicEDKey</key><string>%s</string>\n    <key>SUEnableAutomaticChecks</key><true/>\n' "$FEED_URL" "$ED_PUBLIC_KEY" )
    <key>NSBluetoothAlwaysUsageDescription</key><string>PlugPop shows a bubble when a Bluetooth device connects.</string>
    <key>NSAppleEventsUsageDescription</key><string>PlugPop adds itself to your login items so it starts when you log in.</string>
    <key>NSHumanReadableCopyright</key>      <string>© 2026 PlugPop</string>
</dict>
</plist>
PLIST
printf "APPL????" > "$CONTENTS/PkgInfo"
# Sparkle einbetten
if [ -d "$SPARKLE_DIR/Sparkle.framework" ]; then
    mkdir -p "$CONTENTS/Frameworks"
    ditto "$SPARKLE_DIR/Sparkle.framework" "$CONTENTS/Frameworks/Sparkle.framework"
fi
# Platz-Geräusche
if [ -d Resources/Sounds ]; then
    mkdir -p "$CONTENTS/Resources/Sounds"
    cp Resources/Sounds/*.wav "$CONTENTS/Resources/Sounds/"
fi
# Übersetzte Texte für die Bluetooth-Abfrage
mkdir -p "$CONTENTS/Resources/de.lproj" "$CONTENTS/Resources/en.lproj"
printf '"NSBluetoothAlwaysUsageDescription" = "PlugPop zeigt eine Blase, wenn sich ein Bluetooth-Gerät verbindet.";\n"NSAppleEventsUsageDescription" = "PlugPop trägt sich in deine Anmeldeobjekte ein, damit es beim Anmelden startet.";\n' \
    > "$CONTENTS/Resources/de.lproj/InfoPlist.strings"
printf '"NSBluetoothAlwaysUsageDescription" = "PlugPop shows a bubble when a Bluetooth device connects.";\n"NSAppleEventsUsageDescription" = "PlugPop adds itself to your login items so it starts when you log in.";\n' \
    > "$CONTENTS/Resources/en.lproj/InfoPlist.strings"
plutil -lint "$CONTENTS/Info.plist" >/dev/null

say "Erzeuge App-Icon"
if swift Tools/make_icon.swift "$BUILD_DIR/icon_1024.png" >/dev/null 2>&1; then
    ICONSET="$BUILD_DIR/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for size in 16 32 128 256 512; do
        sips -z "$size" "$size" "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z "$double" "$double" "$BUILD_DIR/icon_1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$CONTENTS/Resources/AppIcon.icns"
    rm -rf "$ICONSET" "$BUILD_DIR/icon_1024.png"
else
    echo "  (Icon übersprungen – App funktioniert trotzdem)"
fi

SIGN_IDENTITY="${SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
xattr -cr "$APP_DIR"
if [ -n "$SIGN_IDENTITY" ]; then
    say "Signiere mit Developer ID (Hardened Runtime)"
    codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP_DIR"
else
    say "Signiere ad hoc"
    codesign --force --deep --timestamp=none --sign - "$APP_DIR" 2>&1 | grep -v "replacing existing signature" || true
fi
codesign --verify --deep --strict "$APP_DIR"

# Fertige App nach ./build kopieren (ohne erweiterte Attribute)
ditto --norsrc --noextattr --noacl "$APP_DIR" "$FINAL_APP"

say "Baue DMG"
STAGING="$WORK_DIR/dmg-staging"
mkdir -p "$STAGING"
cp -R "$APP_DIR" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
ICNS="$CONTENTS/Resources/AppIcon.icns"
if [ -f "$ICNS" ]; then
    # Icon des eingehängten Laufwerks
    cp "$ICNS" "$STAGING/.VolumeIcon.icns"
    command -v SetFile >/dev/null 2>&1 && SetFile -a C "$STAGING" || true
fi
# Hübsches Installationsfenster: Hintergrundbild, große Symbole, Pfeil zum Programme-Ordner.
# Dafür wird ein beschreibbares Abbild eingehängt, der Finder richtet das Fenster ein,
# danach wird es komprimiert. Klappt das Einrichten nicht, bleibt es ein normales DMG.
BG_OK=0
mkdir -p "$STAGING/.background"
if swift Tools/make_dmg_background.swift "$WORK_DIR" >/dev/null 2>&1 \
   && tiffutil -cathidpicheck "$WORK_DIR/background.png" "$WORK_DIR/background@2x.png" \
        -out "$STAGING/.background/background.tiff" >/dev/null 2>&1; then
    BG_OK=1
fi
RW_DMG="$WORK_DIR/rw.dmg"
hdiutil_q create -volname "$APP_NAME" -srcfolder "$STAGING" -fs HFS+ -format UDRW -ov "$RW_DMG" >/dev/null
# Ein noch eingehängtes altes PlugPop-DMG abmelden, sonst heißt das neue „PlugPop 1“
[ -d "/Volumes/$APP_NAME" ] && hdiutil detach "/Volumes/$APP_NAME" -force >/dev/null 2>&1 || true
MOUNT_DIR="$(hdiutil_q attach "$RW_DMG" -readwrite -noverify -noautoopen | awk -F'\t' '/\/Volumes\//{print $NF}' | tail -1)"
if [ -n "$MOUNT_DIR" ]; then
    VOL_NAME="$(basename "$MOUNT_DIR")"
    BG_LINE=""
    [ "$BG_OK" = 1 ] && BG_LINE='set background picture of opts to file ".background:background.tiff"'
    if ! osascript >/dev/null 2>&1 <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOL_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {200, 120, 860, 568}
        set opts to the icon view options of container window
        set arrangement of opts to not arranged
        set icon size of opts to 112
        set text size of opts to 13
        $BG_LINE
        set position of item "$APP_NAME.app" of container window to {170, 215}
        set position of item "Applications" of container window to {490, 215}
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT
    then
        echo "  (Fenster-Layout übersprungen: Terminal darf den Finder nicht steuern –"
        echo "   Systemeinstellungen › Datenschutz & Sicherheit › Automation › Terminal › Finder erlauben)"
    fi
    chmod -Rf go-w "$MOUNT_DIR" 2>/dev/null || true
    sync
    hdiutil detach "$MOUNT_DIR" -force >/dev/null 2>&1 || true
fi
hdiutil_q convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -ov -o "$BUILD_DIR/$APP_NAME.dmg" >/dev/null
rm -rf "$STAGING"
DMG="$BUILD_DIR/$APP_NAME.dmg"
if [ -n "$SIGN_IDENTITY" ]; then
    codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi
if [ -n "$SIGN_IDENTITY" ] && [ -n "$NOTARY_PROFILE" ]; then
    say "Notarisiere bei Apple (dauert meist 1–5 Minuten)"
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
fi
# Icon der DMG-Datei im Finder. Nur bei lokalen Builds: bei signierten DMGs würde das
# zusätzliche Finder-Info die Prüfung durch Gatekeeper stören. Das Laufwerks-Icon bleibt.
if [ -f "$ICNS" ] && [ -z "$SIGN_IDENTITY" ]; then
    swift Tools/set_file_icon.swift "$ICNS" "$DMG" >/dev/null 2>&1 || true
fi

echo
say "Fertig:"
echo "   App: $PWD/$FINAL_APP"
echo "   DMG: $PWD/$BUILD_DIR/$APP_NAME.dmg"
echo
echo "   Starten:      open \"$FINAL_APP\""
echo "   Installieren: DMG öffnen und PlugPop nach Programme ziehen"
