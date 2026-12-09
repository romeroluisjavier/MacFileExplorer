#!/usr/bin/env zsh
set -euo pipefail

cd "$(dirname "$0")"

echo "Compilando MacFileExplorer, MacDocs, MacSheets y MacSlides..."
swift build

package_companion_app() {
    local app_name="$1"
    local bundle_id="$2"
    local target_dir="${3:-${app_name}.app}"
    local bin_dir=".build/debug"

    rm -rf "$target_dir"
    mkdir -p "${target_dir}/Contents/MacOS" "${target_dir}/Contents/Resources"
    cp "${bin_dir}/${app_name}" "${target_dir}/Contents/MacOS/${app_name}"
    chmod +x "${target_dir}/Contents/MacOS/${app_name}"
    cp "Config/${app_name}/Info.plist" "${target_dir}/Contents/Info.plist"
    cp "Sources/MacFileExplorerCore/Resources/${app_name}.icns" "${target_dir}/Contents/Resources/${app_name}.icns"

    if [ -d "${bin_dir}/MacFileExplorer_MacFileExplorerCore.bundle" ]; then
        cp -R "${bin_dir}/MacFileExplorer_MacFileExplorerCore.bundle" "${target_dir}/Contents/Resources/"
    fi

    xattr -cr "$target_dir" 2>/dev/null || true
    codesign --force --sign - --identifier "$bundle_id" -r="designated => identifier \"${bundle_id}\"" "$target_dir"
}

echo "Empaquetando MacFileExplorer.app con icono transparente (Light/Dark)..."
mkdir -p MacFileExplorer.app/Contents/MacOS
mkdir -p MacFileExplorer.app/Contents/Resources

cp .build/debug/MacFileExplorer MacFileExplorer.app/Contents/MacOS/MacFileExplorer
chmod +x MacFileExplorer.app/Contents/MacOS/MacFileExplorer

if [ -f Config/Info.plist ]; then
    cp Config/Info.plist MacFileExplorer.app/Contents/Info.plist
fi

cp Sources/MacFileExplorerCore/Resources/AppIcon.icns MacFileExplorer.app/Contents/Resources/AppIcon.icns
cp Sources/MacFileExplorerCore/Resources/AppIcon-Light.png MacFileExplorer.app/Contents/Resources/AppIcon-Light.png
cp Sources/MacFileExplorerCore/Resources/AppIcon-Dark.png MacFileExplorer.app/Contents/Resources/AppIcon-Dark.png
cp Sources/MacFileExplorerCore/Resources/AppIcon-MacOS.png MacFileExplorer.app/Contents/Resources/AppIcon-MacOS.png
cp Sources/MacFileExplorerCore/Resources/AppIcon-MonoDark.png MacFileExplorer.app/Contents/Resources/AppIcon-MonoDark.png
cp Sources/MacFileExplorerCore/Resources/AppIcon-MonoLight.png MacFileExplorer.app/Contents/Resources/AppIcon-MonoLight.png
cp Sources/MacFileExplorerCore/Resources/AppIcon-GlassLayers.png MacFileExplorer.app/Contents/Resources/AppIcon-GlassLayers.png
find MacFileExplorer.app/Contents/Resources -maxdepth 1 -name 'StartIcon-*.png' -delete
cp Sources/MacFileExplorerCore/Resources/StartIcon-Brain.png MacFileExplorer.app/Contents/Resources/StartIcon-Brain.png
cp Sources/MacFileExplorerCore/Resources/KoFi-QR.png MacFileExplorer.app/Contents/Resources/KoFi-QR.png

mkdir -p MacFileExplorer.app/Contents/Resources/en.lproj
mkdir -p MacFileExplorer.app/Contents/Resources/es.lproj
if [ -f Config/en.lproj/InfoPlist.strings ]; then
    cp Config/en.lproj/InfoPlist.strings MacFileExplorer.app/Contents/Resources/en.lproj/InfoPlist.strings
fi
if [ -f Config/es.lproj/InfoPlist.strings ]; then
    cp Config/es.lproj/InfoPlist.strings MacFileExplorer.app/Contents/Resources/es.lproj/InfoPlist.strings
fi

if [ -d ".build/debug/MacFileExplorer_MacFileExplorerCore.bundle" ]; then
    rm -rf MacFileExplorer.app/Contents/Resources/MacFileExplorer_MacFileExplorerCore.bundle
    cp -R .build/debug/MacFileExplorer_MacFileExplorerCore.bundle MacFileExplorer.app/Contents/Resources/
fi

# Empaquetar las 3 apps compañeras (MacDocs, MacSheets, MacSlides) en la raíz y embebidas en Contents/Applications
echo "Empaquetando MacDocs.app, MacSheets.app y MacSlides.app..."
package_companion_app "MacDocs" "com.macfileexplorer.macdocs" "MacDocs.app"
package_companion_app "MacSheets" "com.macfileexplorer.macsheets" "MacSheets.app"
package_companion_app "MacSlides" "com.macfileexplorer.macslides" "MacSlides.app"

rm -rf MacFileExplorer.app/Contents/Applications
mkdir -p MacFileExplorer.app/Contents/Applications
ditto MacDocs.app MacFileExplorer.app/Contents/Applications/MacDocs.app
ditto MacSheets.app MacFileExplorer.app/Contents/Applications/MacSheets.app
ditto MacSlides.app MacFileExplorer.app/Contents/Applications/MacSlides.app

# Empaquetar helper integrado Music Decoy (0% CPU, bloquea apertura automática de Apple Music)
DECOY_APP="MacFileExplorer.app/Contents/Helpers/MacFileExplorerMusicDecoy.app"
rm -rf "$DECOY_APP"
mkdir -p "${DECOY_APP}/Contents/MacOS" "${DECOY_APP}/Contents/Resources"
cp .build/debug/MacFileExplorerMusicDecoy "${DECOY_APP}/Contents/MacOS/MacFileExplorerMusicDecoy"
chmod +x "${DECOY_APP}/Contents/MacOS/MacFileExplorerMusicDecoy"
cp Config/MusicDecoy/Info.plist "${DECOY_APP}/Contents/Info.plist"
cp Config/MusicDecoy/MusicDecoy.sdef "${DECOY_APP}/Contents/Resources/MusicDecoy.sdef"

touch MacFileExplorer.app
codesign --force --sign - --identifier "com.apple.Music" "$DECOY_APP"
codesign --force --sign - --identifier "com.macfileexplorer.app" -r='designated => identifier "com.macfileexplorer.app"' MacFileExplorer.app

if pgrep -x "MacFileExplorerMusicDecoy" >/dev/null 2>&1; then
    pkill -x "MacFileExplorerMusicDecoy" || true
fi

if pgrep -x "MacFileExplorer" >/dev/null 2>&1; then
    echo "Reiniciando instancia previa de MacFileExplorer.app..."
    osascript -e 'tell application id "com.macfileexplorer.app" to quit' >/dev/null 2>&1 || true
    for _ in {1..20}; do
        if ! pgrep -x "MacFileExplorer" >/dev/null 2>&1; then
            break
        fi
        sleep 0.1
    done
    if pgrep -x "MacFileExplorer" >/dev/null 2>&1; then
        pkill -x "MacFileExplorer" || true
        sleep 0.2
    fi
fi

echo "Abriendo MacFileExplorer.app..."
open MacFileExplorer.app
