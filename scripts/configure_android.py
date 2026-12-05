import os
import re
import shutil
from pathlib import Path

is_play_store = os.environ.get("PLAY_STORE") == "1"

# 0. Copy custom tvOS Glass app icon & Android TV banner (and remove default Flutter adaptive XML)
icon_src = Path("assets/app_icon.png")
if icon_src.exists():
    res_root = Path("android/app/src/main/res")
    for anydpi in res_root.glob("mipmap-anydpi*"):
        if anydpi.is_dir():
            shutil.rmtree(anydpi)
    for md in res_root.glob("mipmap-*"):
        if md.is_dir():
            shutil.copy2(icon_src, md / "ic_launcher.png")
            shutil.copy2(icon_src, md / "ic_launcher_round.png")
banner_src = Path("docs/store_assets/tv_banner_320x180.png")
if banner_src.exists():
    dr = Path("android/app/src/main/res/drawable")
    dr.mkdir(parents=True, exist_ok=True)
    shutil.copy2(banner_src, dr / "tv_banner.png")

# 1. Patch AndroidManifest.xml
# NOTE: REQUEST_INSTALL_PACKAGES and FileProvider APK-installer intents are intentionally
# omitted from ALL Android builds so Google Play Protect never flags the APK as an
# APK-dropper / potentially harmful app.
manifest = Path("android/app/src/main/AndroidManifest.xml")
txt = manifest.read_text(encoding="utf-8")
if "<application" not in txt or "</application>" not in txt:
    raise RuntimeError("Unexpected AndroidManifest.xml template: <application> tag missing")

perms = [
    '    <uses-permission android:name="android.permission.INTERNET"/>',
    '    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>',
    '    <uses-feature android:name="android.software.leanback" android:required="false"/>',
    '    <uses-feature android:name="android.hardware.touchscreen" android:required="false"/>',
]
missing = "\n".join(x for x in perms if x.strip() not in txt)
if missing:
    txt = txt.replace("<application", f"{missing}\n    <application", 1)
if 'android:usesCleartextTraffic=' not in txt:
    txt = txt.replace("<application", '<application\n        android:usesCleartextTraffic="true"', 1)
if 'android:allowBackup=' not in txt:
    txt = txt.replace("<application", '<application\n        android:allowBackup="false"', 1)
if 'android:banner=' not in txt and Path("docs/store_assets/tv_banner_320x180.png").exists():
    txt = txt.replace("<application", '<application\n        android:banner="@drawable/tv_banner"', 1)
txt = txt.replace('android:label="open_iptv"', 'android:label="Zıdlas IPTV"')
if 'android.intent.category.LEANBACK_LAUNCHER' not in txt:
    txt = txt.replace(
        '<category android:name="android.intent.category.LAUNCHER"/>',
        '<category android:name="android.intent.category.LAUNCHER"/>\n                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>',
        1,
    )

# Ensure no REQUEST_INSTALL_PACKAGES or FileProvider remains
txt = re.sub(r'\s*<uses-permission android:name="android\.permission\.REQUEST_INSTALL_PACKAGES"\s*/>', "", txt)
txt = re.sub(
    r'\s*<provider[^>]*android:name="androidx\.core\.content\.FileProvider"[\s\S]*?</provider>',
    "",
    txt,
)
manifest.write_text(txt, encoding="utf-8")

fp_file = Path("android/app/src/main/res/xml/file_paths.xml")
if fp_file.exists():
    fp_file.unlink()

# 2. Patch MainActivity.kt
# Play Store builds use a minimal FlutterActivity.
# Direct-download builds expose ONLY getSupportedAbis (read-only) for arm64/armv7 matching,
# with NO APK-dropper / package-archive install intent.
if is_play_store:
    MAIN_KT = """package com.openiptv.open_iptv

import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity()
"""
else:
    MAIN_KT = """package com.openiptv.open_iptv

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.openiptv.open_iptv/installer")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getSupportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    else -> result.notImplemented()
                }
            }
    }
}
"""

kt_files = list(Path("android/app/src/main/kotlin").rglob("MainActivity.kt"))
if not kt_files:
    raise RuntimeError("MainActivity.kt not found under android/app/src/main/kotlin")
for kt in kt_files:
    kt.write_text(MAIN_KT, encoding="utf-8")

# 3. Patch build.gradle / build.gradle.kts:
#    - Disable AGP lintVitalRelease crash
#    - For Play Store builds, set permanent applicationId = "com.zidlas.iptv"
for gname in ("android/app/build.gradle.kts", "android/app/build.gradle"):
    gp = Path(gname)
    if gp.exists():
        gt = gp.read_text(encoding="utf-8")
        if "checkReleaseBuilds" not in gt and "android {" in gt:
            gt = gt.replace(
                "android {",
                "android {\n    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }",
                1,
            )
        if is_play_store:
            new_gt, count = re.subn(
                r'applicationId(\s*=\s*|\s+)"com\.openiptv\.open_iptv"',
                r'applicationId\1"com.zidlas.iptv"',
                gt,
            )
            if count == 0:
                raise RuntimeError(f"Failed to set Play Store applicationId in {gname}")
            gt = new_gt
        gp.write_text(gt, encoding="utf-8")

print(f"Android project configured cleanly (PLAY_STORE={is_play_store}, PlayProtect-safe).")
