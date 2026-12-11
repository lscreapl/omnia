#!/usr/bin/env python3
"""Writes an AltStore/SideStore source JSON for the latest Omnia build.

usage: make_source.py <ipa> <version> <build> <owner/repo>
"""
import datetime
import json
import os
import plistlib
import sys
import zipfile

ipa, version, build, repo = sys.argv[1:5]

# SideStore refuses the install when the source disagrees with the app's Info.plist,
# so take the versions from the .ipa itself and fail the build on any mismatch.
with zipfile.ZipFile(ipa) as z:
    plists = [n for n in z.namelist() if n.endswith(".app/Info.plist") or n.endswith(".appex/Info.plist")]
    infos = {n: plistlib.loads(z.read(n)) for n in plists}
for name, info in infos.items():
    got = (info.get("CFBundleShortVersionString"), info.get("CFBundleVersion"))
    if got != (version, build):
        sys.exit(f"{name}: Info.plist has {got}, expected {(version, build)}")
base = f"https://github.com/{repo}"
source = {
    "name": "Omnia",
    "subtitle": "Личное приложение «всё в одном»",
    "website": base,
    "tintColor": "#4F7DF3",
    "apps": [
        {
            "name": "Omnia",
            "bundleIdentifier": "com.lscreapl.omnia",
            "developerName": "lscreapl",
            "subtitle": "Расписание, задачи, входящие, диктофон",
            "localizedDescription": "Расписание пар с переносами и посещаемостью, домашка, входящие, диктофон с расшифровкой и виджеты.",
            "iconURL": f"https://raw.githubusercontent.com/{repo}/main/OmniaApp/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png",
            "tintColor": "#4F7DF3",
            "category": "productivity",
            "versions": [
                {
                    "version": version,
                    "buildVersion": build,
                    "date": datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat(),
                    "downloadURL": f"{base}/releases/download/latest/Omnia.ipa",
                    "size": os.path.getsize(ipa),
                    "minOSVersion": "27.0",
                    "localizedDescription": f"Сборка {version}",
                }
            ],
            "appPermissions": {
                "entitlements": ["com.apple.security.application-groups"],
                "privacy": {
                    "NSMicrophoneUsageDescription": "Запись голосовых заметок и лекций.",
                    "NSLocationWhenInUseUsageDescription": "Прогноз погоды по месту.",
                },
            },
        }
    ],
}
json.dump(source, sys.stdout, ensure_ascii=False, indent=2)
