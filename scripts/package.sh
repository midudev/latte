#!/bin/bash
# Compila Latte en Release (universal: Apple silicon e Intel) y la empaqueta en dist/:
# un DMG con el acceso a Aplicaciones, un zip y las sumas SHA-256.
#
#   scripts/package.sh [versión]      p. ej. scripts/package.sh 1.0.1
#
# Sin versión usa la del proyecto (MARKETING_VERSION). Firma con Developer ID y notariza
# solo si encuentra estas variables de entorno; sin ellas, la app lleva firma ad hoc:
#   SIGN_IDENTITY   "Developer ID Application: Nombre (TEAMID)", ya en el llavero
#   TEAM_ID         equipo de Apple Developer
#   NOTARY_PROFILE  perfil de notarytool guardado en el llavero, o bien:
#   NOTARY_KEY      ruta al .p8 de una clave de la API de App Store Connect
#   NOTARY_KEY_ID   id de esa clave
#   NOTARY_ISSUER   issuer id de la cuenta
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-$(xcodebuild -project Latte.xcodeproj -scheme Latte -showBuildSettings 2>/dev/null | awk '$1 == "MARKETING_VERSION" {print $3; exit}')}"
MARKETING="${VERSION%%-*}"                       # 1.1.0-beta.1 → 1.1.0 (CFBundleShortVersionString solo admite números)
BUILD="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
DERIVED=build/DerivedData
APP="$DERIVED/Build/Products/Release/Latte.app"
DIST=dist
NAME="Latte-$VERSION"

sign=()
if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  # Sin los derechos que añade Xcode para depurar (get-task-allow): Apple no notariza con ellos.
  sign=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$SIGN_IDENTITY" "DEVELOPMENT_TEAM=${TEAM_ID:?falta TEAM_ID}"
    "OTHER_CODE_SIGN_FLAGS=--timestamp" CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO)
fi
notary=()
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  notary=(--keychain-profile "$NOTARY_PROFILE")
elif [[ -n "${NOTARY_KEY:-}" ]]; then
  notary=(--key "$NOTARY_KEY" --key-id "${NOTARY_KEY_ID:?falta NOTARY_KEY_ID}" --issuer "${NOTARY_ISSUER:?falta NOTARY_ISSUER}")
fi
if (( ${#notary[@]} )) && [[ -z "${SIGN_IDENTITY:-}" ]]; then echo "Para notarizar hace falta firmar (SIGN_IDENTITY)"; exit 1; fi

notarize() {  # $1: zip o dmg. Espera a Apple y falla con su informe si no lo acepta.
  local out id status
  out=$(xcrun notarytool submit "$1" "${notary[@]}" --wait --timeout 30m --output-format json)
  id=$(plutil -extract id raw -o - - <<<"$out")
  status=$(plutil -extract status raw -o - - <<<"$out")
  echo "  notarización de $(basename "$1"): $status"
  if [[ "$status" != Accepted ]]; then xcrun notarytool log "$id" "${notary[@]}"; exit 1; fi
}

echo "→ Compilando Latte $VERSION (build $BUILD)"
xcodebuild -project Latte.xcodeproj -scheme Latte -configuration Release -derivedDataPath "$DERIVED" -destination "generic/platform=macOS" \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  MARKETING_VERSION="$MARKETING" CURRENT_PROJECT_VERSION="$BUILD" \
  ${sign[@]+"${sign[@]}"} -quiet clean build
codesign --verify --deep --strict "$APP"
echo "  $(lipo -archs "$APP/Contents/MacOS/Latte") · $(codesign -dvv "$APP" 2>&1 | awk -F= '/^Authority/ && !n++ {print $2}' | grep . || echo 'firma ad hoc')"

rm -rf "$DIST" && mkdir -p "$DIST"
if (( ${#notary[@]} )); then
  echo "→ Notarizando la app"
  ditto -c -k --keepParent "$APP" "$DIST/notarize.zip"
  notarize "$DIST/notarize.zip"
  rm "$DIST/notarize.zip"
  xcrun stapler staple -q "$APP"
fi

echo "→ Empaquetando"
stage=$(mktemp -d)
ditto "$APP" "$stage/Latte.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname Latte -srcfolder "$stage" -fs HFS+ -format UDZO -ov "$DIST/$NAME.dmg"
rm -rf "$stage"
if (( ${#sign[@]} )); then codesign --sign "$SIGN_IDENTITY" --timestamp "$DIST/$NAME.dmg"; fi
if (( ${#notary[@]} )); then
  notarize "$DIST/$NAME.dmg"
  xcrun stapler staple -q "$DIST/$NAME.dmg"
fi
ditto -c -k --keepParent "$APP" "$DIST/$NAME.zip"
(cd "$DIST" && shasum -a 256 "$NAME.dmg" "$NAME.zip" > SHA256SUMS.txt)

ls -lh "$DIST" | awk 'NR > 1 {print "  " $5 "\t" $9}'
