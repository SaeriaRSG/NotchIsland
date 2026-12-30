#!/usr/bin/env bash
# Compile Notch Island et assemble "Notch Island.app" dans ./build
# Usage : ./build.sh                  → construit l'app
#         ./build.sh --install        → construit, copie dans /Applications et lance
#         ./build.sh --dmg            → construit et crée build/NotchIsland.dmg à partager
#         ./build.sh --install --dmg  → les deux
#         ./build.sh --universal      → binaire Intel + Apple Silicon (à combiner avec les autres)
set -euo pipefail
cd "$(dirname "$0")"

INSTALL=0
DMG=0
UNIVERSAL=0
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=1 ;;
    --dmg) DMG=1 ;;
    --universal) UNIVERSAL=1 ;;
  esac
done

echo "▸ Compilation (release)…"
CLANG_ARCHS=""
if [[ $UNIVERSAL -eq 1 ]]; then
  # Une compilation par architecture, puis lipo les réunit (marche sans Xcode complet).
  mkdir -p .build/universal
  # Chaque binaire est mis de côté aussitôt compilé : selon la version de SwiftPM, les deux
  # architectures sortent dans le même dossier et la seconde écraserait la première.
  for arch in arm64 x86_64; do
    swift build -c release --triple "$arch-apple-macosx13.0"
    cp "$(swift build -c release --triple "$arch-apple-macosx13.0" --show-bin-path)/NotchIsland" \
       ".build/universal/NotchIsland-$arch"
  done
  lipo -create -output .build/universal/NotchIsland \
    .build/universal/NotchIsland-arm64 .build/universal/NotchIsland-x86_64
  BIN=".build/universal/NotchIsland"
  CLANG_ARCHS="-arch arm64 -arch x86_64"
else
  swift build -c release
  BIN="$(swift build -c release --show-bin-path)/NotchIsland"
fi

APP="build/Notch Island.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/NotchIsland"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/en.lproj Resources/fr.lproj "$APP/Contents/Resources/"

echo "▸ Pont MediaRemote (lecture en cours de YouTube, Safari, Chrome…)…"
clang -dynamiclib -fobjc-arc -O2 -framework Foundation $CLANG_ARCHS \
  -o "$APP/Contents/Resources/MediaRemoteAdapter.dylib" Adapter/MediaRemoteAdapter.m
cp Adapter/mediaremote-adapter.pl "$APP/Contents/Resources/"

# Certificat local stable (Tools/creer-certificat.sh) s'il existe, sinon signature ad hoc.
# Avec une identité stable, macOS garde les autorisations d'une compilation à l'autre.
SIGN_ID="-"
if security find-certificate -c "Notch Island Dev" >/dev/null 2>&1; then
  SIGN_ID="Notch Island Dev"
  echo "▸ Signature avec le certificat local « $SIGN_ID »…"
else
  echo "▸ Signature ad hoc (lance Tools/creer-certificat.sh pour garder les autorisations)…"
fi
codesign --force --sign "$SIGN_ID" "$APP/Contents/Resources/MediaRemoteAdapter.dylib"
codesign --force --deep --sign "$SIGN_ID" "$APP"
echo "✓ $APP"

if [[ $DMG -eq 1 ]]; then
  echo "▸ Image disque à partager…"
  VOLNAME="Notch Island"
  DMG_PATH="build/NotchIsland.dmg"
  RW_DMG="build/NotchIsland-rw.dmg"
  STAGE="build/dmg"
  rm -rf "$STAGE" "$DMG_PATH" "$RW_DMG"
  mkdir -p "$STAGE/.background"
  ditto "$APP" "$STAGE/Notch Island.app"
  # Raccourci vers Applications : on glisse l'app dessus pour l'installer.
  ln -s /Applications "$STAGE/Applications"
  # Fond de fenêtre (1x + Retina réunis dans un seul TIFF).
  tiffutil -cathidpicheck Resources/dmg/background.png Resources/dmg/background@2x.png \
    -out "$STAGE/.background/background.tiff" >/dev/null 2>&1
  # Icône du volume monté.
  cp Resources/AppIcon.icns "$STAGE/.VolumeIcon.icns"

  # Image modifiable, montée le temps de régler la fenêtre du Finder.
  hdiutil detach "/Volumes/$VOLNAME" -force >/dev/null 2>&1 || true
  hdiutil create -volname "$VOLNAME" -srcfolder "$STAGE" -fs HFS+ -format UDRW -ov "$RW_DMG" >/dev/null
  MOUNT_DIR="/Volumes/$VOLNAME"
  hdiutil attach "$RW_DMG" -readwrite -noverify -noautoopen >/dev/null
  sleep 1
  SetFile -a C "$MOUNT_DIR" 2>/dev/null || true

  # Mise en page : grandes icônes (128 pt), fond, positions, sans barre d'outils.
  # (macOS peut demander une fois l'autorisation pour que le Terminal pilote le Finder.)
  osascript <<APPLESCRIPT || echo "  (mise en page du Finder ignorée : autorisation refusée)"
tell application "Finder"
  tell disk "$VOLNAME"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 542}
    set viewOptions to the icon view options of container window
    set arrangement of viewOptions to not arranged
    set icon size of viewOptions to 128
    set text size of viewOptions to 14
    set background picture of viewOptions to file ".background:background.tiff"
    set position of item "Notch Island.app" of container window to {165, 190}
    set position of item "Applications" of container window to {495, 190}
    update without registering applications
    delay 2
    close
  end tell
end tell
APPLESCRIPT

  sync
  hdiutil detach "$MOUNT_DIR" >/dev/null || hdiutil detach "$MOUNT_DIR" -force >/dev/null
  hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$DMG_PATH" >/dev/null
  rm -rf "$STAGE" "$RW_DMG"
  echo "✓ $DMG_PATH"
fi

if [[ $INSTALL -eq 1 ]]; then
  pkill -x NotchIsland 2>/dev/null || true
  rm -rf "/Applications/Notch Island.app"
  cp -R "$APP" /Applications/
  open "/Applications/Notch Island.app"
  echo "✓ Installée dans /Applications et lancée"
fi
