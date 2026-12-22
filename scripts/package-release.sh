#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
if [[ $# -gt 0 ]]; then
  echo "Usage: scripts/package-release.sh" >&2
  echo "Optional: LEAF_SIGN_IDENTITY and LEAF_NOTARY_PROFILE (see docs/RELEASING.md)." >&2
  exit 2
fi

if [[ -n "${LEAF_NOTARY_PROFILE:-}" && "${LEAF_SIGN_IDENTITY:--}" == - ]]; then
  echo "Notarization requires LEAF_SIGN_IDENTITY to name a Developer ID Application identity." >&2
  exit 2
fi

./scripts/build-app.sh
app_path="$PWD/dist/Leaf.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app_path/Contents/Info.plist")"
architecture="$(lipo -archs "$app_path/Contents/MacOS/Leaf")"
case "$architecture" in
  arm64|x86_64) ;;
  *) echo "Expected a single host architecture; got: $architecture" >&2; exit 1 ;;
esac
if [[ ! "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Unexpected app version: $version" >&2
  exit 1
fi

archive_name="Leaf-$version-macos-$architecture.zip"
image_name="Leaf-$version-macos-$architecture.dmg"
stage_dir="$(mktemp -d "$PWD/dist/.leaf-release.XXXXXX")"
trap 'rm -rf "$stage_dir"' EXIT
archive_path="$stage_dir/$archive_name"
image_path="$stage_dir/$image_name"

notarize() {
  # Credentials stay in Keychain; this script takes only the saved profile name.
  local report_path="$stage_dir/notarization.json"
  if ! xcrun notarytool submit "$1" \
      --keychain-profile "$LEAF_NOTARY_PROFILE" --wait --output-format json > "$report_path"; then
    cat "$report_path" >&2
    exit 1
  fi
  if [[ "$(plutil -extract status raw -o - "$report_path")" != Accepted ]]; then
    cat "$report_path" >&2
    echo "Notarization was not accepted; no new release files were produced." >&2
    exit 1
  fi
}

ditto -c -k --sequesterRsrc --keepParent "$app_path" "$archive_path"

if [[ -n "${LEAF_NOTARY_PROFILE:-}" ]]; then
  notarize "$archive_path"
  xcrun stapler staple "$app_path"
  xcrun stapler validate "$app_path"
  # ZIP files cannot be stapled. Recreate the archive from the stapled app.
  rm "$archive_path"
  ditto -c -k --sequesterRsrc --keepParent "$app_path" "$archive_path"
fi

# The disk image shows Leaf beside an Applications shortcut, so installing is one drag.
image_root="$stage_dir/image"
mkdir "$image_root"
ditto "$app_path" "$image_root/Leaf.app"
ln -s /Applications "$image_root/Applications"
hdiutil create -quiet -volname Leaf -srcfolder "$image_root" -fs HFS+ -format UDZO "$image_path"
if [[ "${LEAF_SIGN_IDENTITY:--}" != - ]]; then
  codesign --force --timestamp --sign "$LEAF_SIGN_IDENTITY" "$image_path"
fi
if [[ -n "${LEAF_NOTARY_PROFILE:-}" ]]; then
  notarize "$image_path"
  xcrun stapler staple "$image_path"
  xcrun stapler validate "$image_path"
fi

codesign --verify --deep --strict "$app_path"
unzip -tq "$archive_path"
hdiutil verify -quiet "$image_path"
(
  cd "$stage_dir"
  for name in "$image_name" "$archive_name"; do
    shasum -a 256 "$name" > "$name.sha256"
    shasum -a 256 -c "$name.sha256"
  done
)
for name in "$image_name" "$archive_name"; do
  mv "$stage_dir/$name" "$PWD/dist/$name"
  mv "$stage_dir/$name.sha256" "$PWD/dist/$name.sha256"
  echo "Packaged $PWD/dist/$name (checksum: $name.sha256)"
done
if [[ "${LEAF_SIGN_IDENTITY:--}" == - ]]; then
  echo "Ad hoc beta build: these files are not Developer ID signed or notarized."
elif [[ -z "${LEAF_NOTARY_PROFILE:-}" ]]; then
  echo "Signed build: notarization was not requested."
else
  echo "Developer ID signed and notarized; the app includes a stapled ticket."
fi
