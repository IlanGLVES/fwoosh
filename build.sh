#!/bin/zsh
# Builds Fwoosh and creates build/Fwoosh.app
set -euo pipefail
cd "${0:A:h}"
swift build -c release --product Fwoosh
binaries=("$(swift build -c release --show-bin-path)/Fwoosh")
# UNIVERSAL=1 also builds for Intel Macs.
if [[ "${UNIVERSAL:-0}" == 1 ]]; then
  for arch in arm64 x86_64; do
    [[ "$arch" == "$(uname -m)" ]] && continue
    other=(-c release --product Fwoosh --triple "$arch-apple-macosx14.0" --scratch-path ".build/$arch")
    swift build "${other[@]}"
    binaries+=("$(swift build "${other[@]}" --show-bin-path)/Fwoosh")
  done
fi
# Assembled in a temporary folder: the Desktop may add attributes that break code signing.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/Fwoosh.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build
lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/Fwoosh"
# Debug info holds the paths of this Mac, including the user name.
strip -S -x "$app/Contents/MacOS/Fwoosh"
if grep -aqF "$HOME" "$app/Contents/MacOS/Fwoosh"; then echo "The app still contains $HOME" >&2; exit 1; fi
cp Support/Info.plist "$app/Contents/"
cp -R Support/en.lproj Support/fr.lproj "$app/Contents/Resources/"
cp LICENSE "$app/Contents/Resources/"
swift Support/icon.swift "$work/AppIcon.iconset"
swift Support/sounds.swift "$app/Contents/Resources"
iconutil -c icns "$work/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
rm -rf build/Fwoosh.app
ditto "$app" build/Fwoosh.app
codesign --verify --strict build/Fwoosh.app
echo "Ready: $PWD/build/Fwoosh.app"
