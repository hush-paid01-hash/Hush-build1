#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
npx --yes esbuild@0.25.12 Web/app.mjs --bundle --format=iife --platform=browser --outfile=Web/bundle.js
app="$RUNNER_TEMP/HUSHSmoke.app"
mkdir -p "$app/Web" smoke
cp Web/{index.html,style.css,bundle.js,brand.svg,icon.svg,icon-192.png,icon-512.png,manifest.webmanifest} "$app/Web/"
sdk="$(xcrun --sdk iphonesimulator --show-sdk-path)"
xcrun --sdk iphonesimulator swiftc -D HUSH_SMOKE_TEST -target arm64-apple-ios16.0-simulator -sdk "$sdk" -framework UIKit -framework WebKit -framework NetworkExtension -framework Security -parse-as-library HUSHWeb.swift HushPage.swift HushPolicy.swift HushDownloadStore.swift HushVPN.swift -o "$app/HUSHSmoke"
APP_PATH="$app" python3 - <<'PY'
import os,plistlib
from pathlib import Path
(Path(os.environ['APP_PATH'])/'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable':'HUSHSmoke','CFBundleIdentifier':'com.hush.webbrowser.smoke','CFBundleName':'HUSH Web Smoke','CFBundlePackageType':'APPL','CFBundleVersion':'1','CFBundleShortVersionString':'0.8.0','CFBundleSupportedPlatforms':['iPhoneSimulator'],'MinimumOSVersion':'16.0','LSRequiresIPhoneOS':True,'UIDeviceFamily':[1],'UILaunchScreen':{}}))
PY
codesign --force --sign - "$app"
device="$(xcrun simctl list devices available -j | python3 -c 'import sys,json; d=json.load(sys.stdin)["devices"]; print(next(x["udid"] for k in sorted(d,reverse=True) for x in d[k] if x["name"].startswith("iPhone") and x["isAvailable"]))')"
xcrun simctl boot "$device" || true
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$app"
xcrun simctl launch "$device" com.hush.webbrowser.smoke
data="$(xcrun simctl get_app_container "$device" com.hush.webbrowser.smoke data)"
for i in {1..45}; do if test -f "$data/Documents/hush-smoke.json";then break;fi; sleep 2;done
xcrun simctl io "$device" screenshot smoke/start-page.png || true
test -f "$data/Documents/hush-smoke.json"
cp "$data/Documents/hush-smoke.json" smoke/result.json
test ! -f "$data/Documents/hush-start.png" || cp "$data/Documents/hush-start.png" smoke/hush-start.png
cat smoke/result.json
python3 -c 'import json; d=json.load(open("smoke/result.json")); assert d["ok"] and d["encryptedSession"] and d["socialIcons"]==16 and d["downloadStorage"] and d["contentRulesCompiled"] and d["inAppInstagramView"] and d["vpnControlsRendered"] and not d["vpnTunnelTested"]'
