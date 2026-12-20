#!/bin/zsh
# Builds Fwoosh for Apple silicon and Intel, then creates build/Fwoosh.dmg.
# Finder arranges the window, so macOS may ask to let your terminal control Finder.
set -euo pipefail
cd "${0:A:h}"
[[ "${SKIP_BUILD:-0}" == 1 ]] || UNIVERSAL=1 ./build.sh

work=$(mktemp -d)
device=""
trap '[[ -z "$device" ]] || hdiutil detach "$device" -force -quiet || true; rm -rf "$work"' EXIT

# Window contents: the app, a shortcut to Applications and the background.
mkdir -p "$work/root/.background" "$work/art"
ditto build/Fwoosh.app "$work/root/Fwoosh.app"
ln -s /Applications "$work/root/Applications"
swift Support/dmg-background.swift "$work/art"
tiffutil -cathidpicheck "$work/art/background.png" "$work/art/background@2x.png" -out "$work/root/.background/background.tiff" 2>/dev/null

hdiutil create -quiet -volname Fwoosh -srcfolder "$work/root" -fs HFS+ -format UDRW "$work/draft.dmg"
attached=$(hdiutil attach "$work/draft.dmg" -readwrite -noverify -noautoopen | grep /Volumes/)
device=${attached%%[[:space:]]*}
volume="/Volumes/${attached##*/Volumes/}"

osascript - "${volume:t}" <<'APPLESCRIPT'
on run argv
  tell application "Finder"
    tell disk (item 1 of argv)
      open
      set w to container window
      set current view of w to icon view
      set toolbar visible of w to false
      set statusbar visible of w to false
      set bounds of w to {240, 160, 920, 648}
      set o to icon view options of w
      set arrangement of o to not arranged
      set icon size of o to 128
      set text size of o to 14
      set background picture of o to file ".background:background.tiff"
      set extension hidden of item "Fwoosh.app" to true
      set position of item "Fwoosh.app" to {160, 205}
      set position of item "Applications" to {520, 205}
      update without registering applications
      delay 1
      close
    end tell
  end tell
end run
APPLESCRIPT

# Finder writes the layout a moment after the window closes.
for _ in {1..20}; do [[ -s "$volume/.DS_Store" ]] && break; sleep 0.5; done
[[ -s "$volume/.DS_Store" ]] || { echo "Finder did not save the window layout" >&2; exit 1; }
# Last, because the volume icon does not survive the steps above.
cp build/Fwoosh.app/Contents/Resources/AppIcon.icns "$volume/.VolumeIcon.icns"
SetFile -a C "$volume"
rm -rf "$volume/.fseventsd" "$volume/.Trashes"
sync
hdiutil detach "$device" -quiet || { sleep 2; hdiutil detach "$device" -force -quiet; }
device=""

rm -f build/Fwoosh.dmg
hdiutil convert "$work/draft.dmg" -quiet -format UDZO -imagekey zlib-level=9 -o build/Fwoosh.dmg
hdiutil verify -quiet build/Fwoosh.dmg
echo "Ready: $PWD/build/Fwoosh.dmg"
