#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
node --test Web/*.test.mjs
npx --yes esbuild@0.25.12 Web/app.mjs --bundle --format=iife --platform=browser --outfile=Web/bundle.js
root="$RUNNER_TEMP/HUSHWeb"
app="$root/Payload/HUSHWeb.app"
mkdir -p "$app/Web" dist
cp Web/{index.html,style.css,bundle.js,brand.svg,icon.svg,icon-192.png,icon-512.png,manifest.webmanifest} "$app/Web/"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos swiftc -O -target arm64-apple-ios16.0 -sdk "$sdk" -framework UIKit -framework WebKit -parse-as-library HUSHWeb.swift HushPage.swift HushPolicy.swift HushDownloadStore.swift -o "$app/HUSHWeb"
sips -z 120 120 Web/icon-512.png --out "$app/AppIcon60x60@2x.png" >/dev/null
sips -z 180 180 Web/icon-512.png --out "$app/AppIcon60x60@3x.png" >/dev/null
APP_PATH="$app" python3 - <<'PY'
import os, plistlib
from pathlib import Path
p=Path(os.environ['APP_PATH'])/'Info.plist'
p.write_bytes(plistlib.dumps({
'CFBundleDevelopmentRegion':'en','CFBundleExecutable':'HUSHWeb','CFBundleIdentifier':'Azor8289','CFBundleInfoDictionaryVersion':'6.0','CFBundleName':'HUSH Web Browser','CFBundleDisplayName':'HUSH Web','CFBundlePackageType':'APPL','CFBundleShortVersionString':'0.8.1','CFBundleVersion':'3','CFBundleSupportedPlatforms':['iPhoneOS'],'MinimumOSVersion':'16.0','LSRequiresIPhoneOS':True,'UIDeviceFamily':[1],'UILaunchScreen':{},'UISupportedInterfaceOrientations':['UIInterfaceOrientationPortrait'],'CFBundleIcons':{'CFBundlePrimaryIcon':{'CFBundleIconFiles':['AppIcon60x60'],'CFBundleIconName':'AppIcon'}},'UIRequiresFullScreen':True,
}))
PY
plutil -lint "$app/Info.plist"
test "$(plutil -extract CFBundleIdentifier raw "$app/Info.plist")" = Azor8289
xcrun lipo -archs "$app/HUSHWeb" | grep -w arm64
xcrun vtool -show-build "$app/HUSHWeb" | grep -w IOS
test -s "$app/Web/bundle.js"
grep -q 'Web Browser v0.8' "$app/Web/index.html"
(cd "$root" && zip -qry "$GITHUB_WORKSPACE/hush-web-ios/dist/HUSH-Web-Browser-v0.8.1-Azor8289-unsigned.ipa" Payload)
unzip -tq dist/HUSH-Web-Browser-v0.8.1-Azor8289-unsigned.ipa
shasum -a 256 dist/HUSH-Web-Browser-v0.8.1-Azor8289-unsigned.ipa > dist/HUSH-Web-Browser-v0.8.1-Azor8289-unsigned.ipa.sha256
