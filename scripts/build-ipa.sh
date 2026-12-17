#!/bin/bash
set -euo pipefail

mkdir -p build
xcodebuild \
  -project Vocalima.xcodeproj \
  -scheme Vocalima \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/DerivedData \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY= \
  ARCHS=arm64 \
  build 2>&1 | tee build/xcodebuild.log

package_dir=$(mktemp -d)
trap 'rm -rf "$package_dir"' EXIT
mkdir -p "$package_dir/Payload"
ditto build/DerivedData/Build/Products/Release-iphoneos/Vocalima.app "$package_dir/Payload/Vocalima.app"

# A local ad-hoc signature retains the App Group declaration so AltStore can
# provision and replace it with the user's real Apple signing identity.
# This template is not a device-installable Apple provisioning profile.
python3 - "$package_dir" <<'PY'
from pathlib import Path
import plistlib, sys
root = Path(sys.argv[1])
app = root / 'Payload/Vocalima.app'
with (app / 'Info.plist').open('rb') as stream:
    group = plistlib.load(stream)['AppGroupIdentifier']
assert group.startswith('group.') and '$(' not in group
with (root / 'sideload.entitlements').open('wb') as stream:
    plistlib.dump({'com.apple.security.application-groups': [group]}, stream)
assert (app / 'PlugIns/VocalimaWidgetExtension.appex').is_dir(), 'Widget extension was not embedded'
PY

codesign --force --sign - --entitlements "$package_dir/sideload.entitlements" \
  "$package_dir/Payload/Vocalima.app/PlugIns/VocalimaWidgetExtension.appex"
codesign --force --sign - --entitlements "$package_dir/sideload.entitlements" \
  "$package_dir/Payload/Vocalima.app"
codesign --verify --deep --strict "$package_dir/Payload/Vocalima.app"

ditto -c -k --keepParent "$package_dir/Payload" "$PWD/build/Vocalima.ipa"
python3 - <<'PY'
from zipfile import ZipFile
with ZipFile('build/Vocalima.ipa') as archive:
    assert archive.testzip() is None
    names = archive.namelist()
    assert 'Payload/Vocalima.app/Info.plist' in names
    assert 'Payload/Vocalima.app/PlugIns/VocalimaWidgetExtension.appex/Info.plist' in names
print('Created build/Vocalima.ipa with the native app and widget. Install through AltStore to sign it for your device.')
PY
