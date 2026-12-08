#!/usr/bin/env python3
"""Applies the native settings this app needs to the android/ and ios/ folders
that `flutter create` generates. Safe to run more than once.

Android: notification + exact-alarm permissions, boot receiver so alarms survive
a restart, show-over-lock-screen, core library desugaring (required by
flutter_local_notifications), INTERNET for USNO time sync in release builds.
iOS: notification delegate, deployment target 13, display name.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP_NAME = "IMT Scenario Clock"


def patch(path: pathlib.Path, fn):
    if not path.exists():
        print(f"skip (missing): {path.relative_to(ROOT)}")
        return
    before = path.read_text()
    after = fn(before)
    if after != before:
        path.write_text(after)
        print(f"patched: {path.relative_to(ROOT)}")
    else:
        print(f"unchanged: {path.relative_to(ROOT)}")


# ---------------------------------------------------------------- Android

PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.CAMERA",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.SCHEDULE_EXACT_ALARM",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.VIBRATE",
    "android.permission.WAKE_LOCK",
    "android.permission.USE_FULL_SCREEN_INTENT",
]

RECEIVERS = """
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver" />
"""


def android_manifest(s: str) -> str:
    perms = "".join(
        f'    <uses-permission android:name="{p}"/>\n' for p in PERMISSIONS if p not in s
    )
    if perms:
        s = re.sub(r"(<manifest[^>]*>\n)", lambda m: m.group(1) + perms, s, count=1)
    s = re.sub(r'android:label="[^"]*"', f'android:label="{APP_NAME}"', s, count=1)
    if "showWhenLocked" not in s:
        s = s.replace(
            'android:name=".MainActivity"',
            'android:name=".MainActivity"\n            android:showWhenLocked="true"\n            android:turnScreenOn="true"',
            1,
        )
    if "ScheduledNotificationReceiver" not in s:
        s = s.replace("</application>", RECEIVERS + "    </application>", 1)
    return s


DESUGAR = "com.android.tools:desugar_jdk_libs:2.1.4"


# CameraX (used by the QR scanner) needs compileSdk 36 and AGP 8.9.1+.
COMPILE_SDK = "36"
NDK = "27.0.12077973"
AGP = "8.9.1"
MIN_SDK = "23"  # mobile_scanner (Android 6.0)


def app_gradle_kts(s: str) -> str:
    s = s.replace("compileSdk = flutter.compileSdkVersion", f"compileSdk = {COMPILE_SDK}")
    s = s.replace("ndkVersion = flutter.ndkVersion", f'ndkVersion = "{NDK}"')
    s = s.replace("minSdk = flutter.minSdkVersion", f"minSdk = {MIN_SDK}")
    if "isCoreLibraryDesugaringEnabled" not in s:
        s = re.sub(r"(compileOptions\s*\{\n)", r"\1        isCoreLibraryDesugaringEnabled = true\n", s, count=1)
    if DESUGAR not in s:
        s = s.rstrip() + f'\n\ndependencies {{\n    coreLibraryDesugaring("{DESUGAR}")\n}}\n'
    return s


def app_gradle_groovy(s: str) -> str:
    s = s.replace("compileSdk = flutter.compileSdkVersion", f"compileSdk = {COMPILE_SDK}")
    s = s.replace("compileSdkVersion flutter.compileSdkVersion", f"compileSdkVersion {COMPILE_SDK}")
    s = s.replace("ndkVersion = flutter.ndkVersion", f'ndkVersion = "{NDK}"')
    s = s.replace("ndkVersion flutter.ndkVersion", f'ndkVersion "{NDK}"')
    if "coreLibraryDesugaringEnabled" not in s:
        s = re.sub(r"(compileOptions\s*\{\n)", r"\1        coreLibraryDesugaringEnabled true\n", s, count=1)
    if DESUGAR not in s:
        s = s.rstrip() + f"\n\ndependencies {{\n    coreLibraryDesugaring '{DESUGAR}'\n}}\n"
    return s


# -------------------------------------------------------------------- iOS


def app_delegate(s: str) -> str:
    if "import UserNotifications" not in s:
        s = s.replace("import UIKit\n", "import UIKit\nimport UserNotifications\n", 1)
    if "UNUserNotificationCenter.current().delegate" not in s:
        s = s.replace(
            "GeneratedPluginRegistrant.register(with: self)",
            "GeneratedPluginRegistrant.register(with: self)\n"
            "    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate",
            1,
        )
    return s


CAMERA_TEXT = "The camera scans the lead instructor's QR code so this device can follow their scenario clock."


def info_plist(s: str) -> str:
    # No custom encryption: skips App Store export-compliance questions.
    if "ITSAppUsesNonExemptEncryption" not in s:
        s = s.replace("<dict>", "<dict>\n\t<key>ITSAppUsesNonExemptEncryption</key>\n\t<false/>", 1)
    if "NSCameraUsageDescription" not in s:
        s = s.replace(
            "<dict>",
            f"<dict>\n\t<key>NSCameraUsageDescription</key>\n\t<string>{CAMERA_TEXT}</string>",
            1,
        )
    s = re.sub(
        r"(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)",
        rf"\g<1>{APP_NAME}\g<2>",
        s,
        count=1,
    )
    return s


def podfile(s: str) -> str:
    return re.sub(r"^#?\s*platform :ios, '[0-9.]+'", f"platform :ios, '{IOS_MIN}'", s, count=1, flags=re.M)


IOS_MIN = "13.0"


def pbxproj(s: str) -> str:
    def bump(m):
        return m.group(0) if float(m.group(1)) >= float(IOS_MIN) else f"IPHONEOS_DEPLOYMENT_TARGET = {IOS_MIN};"
    return re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = ([0-9.]+);", bump, s)


def settings_gradle(s: str) -> str:
    def bump(m):
        cur = tuple(int(x) for x in m.group(2).split("."))
        want = tuple(int(x) for x in AGP.split("."))
        return m.group(0) if cur >= want else f'{m.group(1)}"{AGP}"'
    return re.sub(r'(id\("com\.android\.application"\) version )"([0-9.]+)"', bump, s)


def main() -> int:
    a = ROOT / "android" / "app"
    patch(a / "src" / "main" / "AndroidManifest.xml", android_manifest)
    patch(a / "build.gradle.kts", app_gradle_kts)
    patch(a / "build.gradle", app_gradle_groovy)
    patch(ROOT / "android" / "settings.gradle.kts", settings_gradle)
    i = ROOT / "ios"
    patch(i / "Runner" / "AppDelegate.swift", app_delegate)
    patch(i / "Runner" / "Info.plist", info_plist)
    patch(i / "Podfile", podfile)
    patch(i / "Runner.xcodeproj" / "project.pbxproj", pbxproj)
    return 0


if __name__ == "__main__":
    sys.exit(main())
