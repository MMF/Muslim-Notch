#!/bin/zsh
# Builds "Muslim Notch.app" from the Swift package.
#   ./build.sh            release build -> build/Muslim Notch.app
#   ./build.sh --debug    debug build
#   ./build.sh --run      build, then launch
#   ./build.sh --install  build, copy to /Applications, then launch (best for Launch at Login)
#   ./build.sh --dmg      also package build/Muslim-Notch.dmg for download (GitHub Releases)
# Release builds are universal (Apple Silicon + Intel).
set -euo pipefail
cd "${0:A:h}"

CONFIG=release; RUN=0; INSTALL=0; DMG=0
for a in "$@"; do
  case $a in
    --debug) CONFIG=debug ;;
    --run) RUN=1 ;;
    --install) INSTALL=1; RUN=1 ;;
    --dmg) DMG=1 ;;
    *) echo "unknown option $a"; exit 1 ;;
  esac
done

# With only the Command Line Tools installed, the macOS 27 SDK's SwiftUI needs a
# macro plugin (SwiftUIMacros) that ships with Xcode only. Fall back to the newest
# macOS 26 SDK the CLT include, where @State is still a plain property wrapper.
if [[ -z "${SDKROOT:-}" && "$(xcode-select -p)" == *CommandLineTools* ]]; then
  CLT_SDK=$(ls -d /Library/Developer/CommandLineTools/SDKs/MacOSX26.*.sdk 2>/dev/null | sort -V | tail -1)
  if [[ -n "$CLT_SDK" && ! -e /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/libSwiftUIMacros.dylib ]]; then
    export SDKROOT="$CLT_SDK"
    echo "Using SDK: $SDKROOT"
  fi
fi

if [[ $CONFIG == release ]]; then
  # Build each architecture separately (they share an output folder, so copy each
  # binary aside), then merge them into one universal binary.
  UNI=.build/universal
  mkdir -p $UNI
  for ARCH in arm64 x86_64; do
    swift build -c release --triple $ARCH-apple-macosx14.0
    cp "$(swift build -c release --triple $ARCH-apple-macosx14.0 --show-bin-path)/MuslimNotch" "$UNI/MuslimNotch-$ARCH"
  done
  lipo -create -output "$UNI/MuslimNotch" "$UNI/MuslimNotch-arm64" "$UNI/MuslimNotch-x86_64"
  BIN="$UNI/MuslimNotch"
else
  swift build -c $CONFIG
  BIN="$(swift build -c $CONFIG --show-bin-path)/MuslimNotch"
fi

APP="build/Muslim Notch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/MuslimNotch"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp -R Resources/Fonts Resources/Licenses Resources/quran-uthmani.json "$APP/Contents/Resources/"
# Ad-hoc signature: required for SMAppService (Launch at Login) and a stable identity.
codesign --force --deep --sign - "$APP" >/dev/null
echo "Built: $PWD/$APP"

if [[ $DMG == 1 ]]; then
  # Disk image with the app and an Applications shortcut to drag it onto.
  STAGE=$(mktemp -d)
  cp -R "$APP" "$STAGE/"
  ln -s /Applications "$STAGE/Applications"
  rm -f build/Muslim-Notch.dmg
  hdiutil create -quiet -volname "Muslim Notch" -srcfolder "$STAGE" -ov -format UDZO build/Muslim-Notch.dmg
  rm -rf "$STAGE"
  echo "Disk image: $PWD/build/Muslim-Notch.dmg"
fi

if [[ $INSTALL == 1 ]]; then
  pkill -x MuslimNotch 2>/dev/null || true
  pkill -x MuslimAzkar 2>/dev/null || true          # the app's previous name
  rm -rf "/Applications/Muslim Azkar.app"           # replaced by Muslim Notch.app
  rm -rf "/Applications/Muslim Notch.app"
  cp -R "$APP" /Applications/
  APP="/Applications/Muslim Notch.app"
  echo "Installed: $APP"
fi
if [[ $RUN == 1 ]]; then
  pkill -x MuslimNotch 2>/dev/null || true
  open "$APP"
fi
