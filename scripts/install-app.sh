#!/bin/bash
# Build Leaf, install it in /Applications, and register it as a PDF app.
set -euo pipefail

cd "$(dirname "$0")/.."
if [[ $# -gt 0 ]]; then
  echo "Usage: scripts/install-app.sh" >&2
  exit 2
fi

bundle_id=com.leaf.reader
destination=/Applications/Leaf.app
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

if [[ ! -w /Applications ]]; then
  echo "This account cannot write to /Applications. Run this from an administrator account." >&2
  exit 1
fi
# Other apps are also called Leaf. Only ever replace our own.
if [[ -e "$destination" ]]; then
  installed_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$destination/Contents/Info.plist" 2>/dev/null || true)"
  if [[ "$installed_id" != "$bundle_id" ]]; then
    echo "$destination is a different app (${installed_id:-unknown}); leaving it alone." >&2
    exit 1
  fi
fi
if pgrep -f "^$destination/Contents/MacOS/Leaf" >/dev/null; then
  echo "Leaf is running. Save your work, quit Leaf, then run this again." >&2
  exit 1
fi

./scripts/build-app.sh

# Copy and verify beside the destination before replacing the installed app.
stage_dir="$(mktemp -d /Applications/.leaf-install.XXXXXX)"
trap 'rm -rf "$stage_dir"' EXIT
ditto dist/Leaf.app "$stage_dir/Leaf.app"
codesign --verify --deep --strict "$stage_dir/Leaf.app"
rm -rf "$destination"
mv "$stage_dir/Leaf.app" "$destination"

# Drop the build copy so Finder lists Leaf once, and points at the installed app.
"$lsregister" -u "$PWD/dist/Leaf.app" >/dev/null 2>&1 || true
"$lsregister" -f "$destination"

echo "Installed $destination"
echo "To make it the default: select a PDF in Finder, press Command-I, choose Leaf under Open with, then Change All."
