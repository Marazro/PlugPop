#!/usr/bin/env bash
# Veröffentlicht eine neue PlugPop-Version für Auto-Updates (Sparkle).
#
# Einmalig vorher:
#   1. Vendor/Sparkle/bin/generate_keys      → legt den privaten Schlüssel im Schlüsselbund ab
#                                              und zeigt den öffentlichen Schlüssel an
#   2. updates.env anlegen (Vorlage: updates.env.example) mit FEED_URL, ED_PUBLIC_KEY, DOWNLOAD_PREFIX
#
# Für jede neue Version:
#   1. VERSION erhöhen (z. B. 1.0.1)
#   2. Tools/release.sh
#   3. Inhalt von build/releases/ hochladen (DMG + appcast.xml) an die Adresse aus DOWNLOAD_PREFIX
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f updates.env ] || { echo "updates.env fehlt (siehe updates.env.example)" >&2; exit 1; }
. ./updates.env
: "${FEED_URL:?FEED_URL fehlt in updates.env}"
: "${ED_PUBLIC_KEY:?ED_PUBLIC_KEY fehlt in updates.env}"
: "${DOWNLOAD_PREFIX:?DOWNLOAD_PREFIX fehlt in updates.env}"

./build.sh

VERSION="$(tr -d '[:space:]' < VERSION)"
RELEASES="build/releases"
mkdir -p "$RELEASES"
cp "build/PlugPop.dmg" "$RELEASES/PlugPop-$VERSION.dmg"

Vendor/Sparkle/bin/generate_appcast --download-url-prefix "$DOWNLOAD_PREFIX" "$RELEASES"
echo
echo "Fertig. Lade jetzt alles aus $RELEASES hoch:"
ls -1 "$RELEASES"
echo "appcast.xml muss unter $FEED_URL erreichbar sein."
