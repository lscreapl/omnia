#!/usr/bin/env python3
"""Writes an AltStore/SideStore source JSON for the latest Omnia build.

usage: make_source.py <ipa> <version> <build> <owner/repo>
"""
import datetime
import json
import os
import sys

ipa, version, build, repo = sys.argv[1:5]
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
