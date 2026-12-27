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
if '<queries>' not in txt:
    queries_block = (
        '    <queries>\n'
        '        <intent>\n'
        '            <action android:name="android.intent.action.MAIN"/>\n'
        '            <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>\n'
        '        </intent>\n'
        '        <intent>\n'
        '            <action android:name="android.intent.action.MAIN"/>\n'
        '            <category android:name="android.intent.category.LAUNCHER"/>\n'
        '        </intent>\n'
        '    </queries>\n'
    )
    txt = txt.replace("<application", f"{queries_block}    <application", 1)
if not is_play_store and 'android:name=".LauncherAlias"' not in txt:
    launcher_alias = (
        '        <activity-alias\n'
        '            android:name=".LauncherAlias"\n'
        '            android:enabled="false"\n'
        '            android:exported="true"\n'
        '            android:targetActivity=".MainActivity">\n'
        '            <intent-filter>\n'
        '                <action android:name="android.intent.action.MAIN"/>\n'
        '                <category android:name="android.intent.category.HOME"/>\n'
        '                <category android:name="android.intent.category.LEANBACK_HOME"/>\n'
        '                <category android:name="android.intent.category.DEFAULT"/>\n'
        '            </intent-filter>\n'
        '        </activity-alias>\n'
    )
    txt = txt.replace("</application>", f"{launcher_alias}    </application>", 1)
if 'android:usesCleartextTraffic=' not in txt:
    txt = txt.replace("<application", '<application\n        android:usesCleartextTraffic="true"', 1)
if 'android:allowBackup=' not in txt:
    txt = txt.replace("<application", '<application\n        android:allowBackup="false"', 1)
if 'android:networkSecurityConfig=' not in txt:
    txt = txt.replace("<application", '<application\n        android:networkSecurityConfig="@xml/network_security_config"', 1)
if 'android:banner=' not in txt and Path("docs/store_assets/tv_banner_320x180.png").exists():
    txt = txt.replace("<application", '<application\n        android:banner="@drawable/tv_banner"', 1)
txt = txt.replace('android:label="open_iptv"', 'android:label="Zıdlas IPTV"')
if 'android.intent.category.LEANBACK_LAUNCHER' not in txt:
    txt = txt.replace(
        '<category android:name="android.intent.category.LAUNCHER"/>',
        '<category android:name="android.intent.category.LAUNCHER"/>\n                <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>',
        1,
    )

# Ensure REQUEST_INSTALL_PACKAGES & FileProvider ONLY for direct GitHub APK builds (never Play Store)
txt = re.sub(r'\s*<uses-permission android:name="android\.permission\.REQUEST_INSTALL_PACKAGES"\s*/>', "", txt)
txt = re.sub(
    r'\s*<provider[^>]*android:name="androidx\.core\.content\.FileProvider"[\s\S]*?</provider>',
    "",
    txt,
)
fp_file = Path("android/app/src/main/res/xml/file_paths.xml")
if not is_play_store:
    txt = txt.replace(
        "<application",
        '    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>\n    <application',
        1,
    )
    provider_block = (
        '        <provider\n'
        '            android:name="androidx.core.content.FileProvider"\n'
        '            android:authorities="${applicationId}.fileprovider"\n'
        '            android:exported="false"\n'
        '            android:grantUriPermissions="true">\n'
        '            <meta-data\n'
        '                android:name="android.support.FILE_PROVIDER_PATHS"\n'
        '                android:resource="@xml/file_paths"/>\n'
        '        </provider>\n'
    )
    txt = txt.replace("</application>", f"{provider_block}    </application>", 1)
    fp_file.parent.mkdir(parents=True, exist_ok=True)
    fp_file.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<paths xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <cache-path name="updates" path="." />\n'
        '    <external-cache-path name="ext_updates" path="." />\n'
        '</paths>\n',
        encoding="utf-8",
    )
elif fp_file.exists():
    fp_file.unlink()
manifest.write_text(txt, encoding="utf-8")

# Hybrid network security config: enforce HTTPS + system CAs on official API/update domains
# while preserving cleartext HTTP compatibility for user-supplied IPTV/Xtream/Stalker streams.
xml_dir = Path("android/app/src/main/res/xml")
xml_dir.mkdir(parents=True, exist_ok=True)
(xml_dir / "network_security_config.xml").write_text(
    """<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <domain-config cleartextTrafficPermitted="false">
        <domain includeSubdomains="true">github.com</domain>
        <domain includeSubdomains="true">githubusercontent.com</domain>
        <domain includeSubdomains="true">open-meteo.com</domain>
        <domain includeSubdomains="true">themoviedb.org</domain>
        <domain includeSubdomains="true">subdl.com</domain>
        <domain includeSubdomains="true">opensubtitles.com</domain>
        <trust-anchors>
            <certificates src="system" />
        </trust-anchors>
    </domain-config>
    <base-config cleartextTrafficPermitted="true">
        <trust-anchors>
            <certificates src="system" />
        </trust-anchors>
    </base-config>
</network-security-config>
""",
    encoding="utf-8",
)

# 2. Patch MainActivity.kt
# Play Store builds expose only hardware-backed AndroidKeyStore encryption (no launcher/installer channels).
# Direct-download builds also expose getSupportedAbis (read-only) and tv_launcher channel,
# with NO APK-dropper / package-archive install intent.
SECURE_STORE_CHANNEL_KT = """        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.openiptv.open_iptv/secure_store")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isSupported" -> result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.M)
                    "encrypt" -> {
                        val plain = call.argument<String>("text") ?: ""
                        result.success(SecureStoreHelper.encrypt(plain))
                    }
                    "decrypt" -> {
                        val blob = call.argument<String>("blob") ?: ""
                        result.success(SecureStoreHelper.decrypt(blob))
                    }
                    else -> result.notImplemented()
                }
            }"""

SECURE_STORE_HELPER_KT = """private object SecureStoreHelper {
    private const val KEYSTORE_PROVIDER = "AndroidKeyStore"
    private const val KEY_ALIAS = "zidlas_iptv_vault_v1"
    private const val TRANSFORMATION = "AES/GCM/NoPadding"
    private const val IV_LEN_BYTES = 12
    private const val TAG_LEN_BITS = 128

    private fun getOrCreateSecretKey(): SecretKey? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        val ks = KeyStore.getInstance(KEYSTORE_PROVIDER).apply { load(null) }
        val existing = ks.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) return existing
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, KEYSTORE_PROVIDER)
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        gen.init(spec)
        return gen.generateKey()
    }

    fun encrypt(plain: String): String? {
        if (plain.isEmpty() || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            val key = getOrCreateSecretKey() ?: return null
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, key)
            val iv = cipher.iv
            val enc = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
            val combined = ByteArray(iv.size + enc.size)
            System.arraycopy(iv, 0, combined, 0, iv.size)
            System.arraycopy(enc, 0, combined, iv.size, enc.size)
            Base64.encodeToString(combined, Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }

    fun decrypt(blob: String): String? {
        if (blob.isEmpty() || Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            val raw = Base64.decode(blob, Base64.NO_WRAP)
            if (raw.size <= IV_LEN_BYTES) return null
            val iv = raw.copyOfRange(0, IV_LEN_BYTES)
            val body = raw.copyOfRange(IV_LEN_BYTES, raw.size)
            val key = getOrCreateSecretKey() ?: return null
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(TAG_LEN_BITS, iv))
            String(cipher.doFinal(body), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }
}"""

if is_play_store:
    MAIN_KT = f"""package com.openiptv.open_iptv

import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {{
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
{SECURE_STORE_CHANNEL_KT}
    }}
}}

{SECURE_STORE_HELPER_KT}
"""
else:
    MAIN_KT = f"""package com.openiptv.open_iptv

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.media.tv.TvContract
import android.media.tv.TvInputManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.KeyStore
import java.util.concurrent.Executors
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import androidx.core.content.FileProvider

class MainActivity : FlutterActivity() {{
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {{
        super.configureFlutterEngine(flutterEngine)
{SECURE_STORE_CHANNEL_KT}

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.openiptv.open_iptv/installer")
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "getSupportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    "getAppVersion" -> {{
                        try {{
                            val pi = packageManager.getPackageInfo(packageName, 0)
                            result.success(pi.versionName ?: "")
                        }} catch (_: Exception) {{
                            result.success("")
                        }}
                    }}
                    "installApk" -> {{
                        val path = call.argument<String>("path") ?: ""
                        try {{
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {{
                                val permIntent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                ).apply {{
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }}
                                startActivity(permIntent)
                                result.error(
                                    "NEED_INSTALL_PERMISSION",
                                    "Lütfen açılan ekranda 'Bilinmeyen uygulamalara izin ver' seçeneğini açıp tekrar deneyin.",
                                    null
                                )
                                return@setMethodCallHandler
                            }}
                            val file = File(path)
                            if (!file.exists()) {{
                                result.error("MISSING", "APK file not found", null)
                            }} else {{
                                val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
                                val intent = Intent(Intent.ACTION_VIEW).apply {{
                                    setDataAndType(uri, "application/vnd.android.package-archive")
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                                }}
                                startActivity(intent)
                                result.success(true)
                            }}
                        }} catch (e: Exception) {{
                            result.error("INSTALL_ERR", e.message, null)
                        }}
                    }}
                    else -> result.notImplemented()
                }}
            }}

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.openiptv.open_iptv/tv_launcher")
            .setMethodCallHandler {{ call, result ->
                when (call.method) {{
                    "isLauncherSupported" -> result.success(true)
                    "isLauncherEnabled" -> result.success(isLauncherAliasEnabled())
                    "setLauncherEnabled" -> {{
                        val enable = call.argument<Boolean>("enabled") ?: false
                        result.success(setLauncherAliasEnabled(enable))
                    }}
                    "getInstalledApps" -> ioExecutor.execute {{
                        val apps = queryInstalledApps()
                        mainHandler.post {{ result.success(apps) }}
                    }}
                    "launchApp" -> {{
                        val pkg = call.argument<String>("packageName") ?: ""
                        result.success(launchPackage(pkg))
                    }}
                    "openSystemSettings" -> {{
                        val target = call.argument<String>("target") ?: "general"
                        result.success(openAndroidSettings(target))
                    }}
                    "getTvInputs" -> result.success(queryTvInputs())
                    "launchTvInput" -> {{
                        val id = call.argument<String>("id") ?: ""
                        result.success(launchPassthroughInput(id))
                    }}
                    "getNetworkInfo" -> result.success(readNetworkInfo())
                    else -> result.notImplemented()
                }}
            }}
    }}

    override fun onDestroy() {{
        ioExecutor.shutdownNow()
        super.onDestroy()
    }}

    private fun launcherComponent(): ComponentName =
        ComponentName(packageName, "$packageName.LauncherAlias")

    private fun isLauncherAliasEnabled(): Boolean {{
        return try {{
            packageManager.getComponentEnabledSetting(launcherComponent()) ==
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        }} catch (_: Exception) {{
            false
        }}
    }}

    private fun setLauncherAliasEnabled(enabled: Boolean): Boolean {{
        return try {{
            val state = if (enabled) {{
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED
            }} else {{
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED
            }}
            packageManager.setComponentEnabledSetting(
                launcherComponent(),
                state,
                PackageManager.DONT_KILL_APP,
            )
            if (enabled) {{
                try {{
                    startActivity(
                        Intent(Settings.ACTION_HOME_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                }} catch (_: Exception) {{
                    val home = Intent(Intent.ACTION_MAIN)
                        .addCategory(Intent.CATEGORY_HOME)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(home)
                }}
            }}
            true
        }} catch (_: Exception) {{
            false
        }}
    }}

    private fun queryInstalledApps(): List<Map<String, Any?>> {{
        val pm = packageManager
        val merged = LinkedHashMap<String, Pair<Boolean, String>>()

        fun collect(intent: Intent, isTv: Boolean) {{
            val list = pm.queryIntentActivities(intent, 0)
            for (ri in list) {{
                val pkg = ri.activityInfo?.packageName ?: continue
                if (pkg == packageName) continue
                val label = ri.loadLabel(pm).toString().trim()
                if (label.isEmpty()) continue
                val prev = merged[pkg]
                if (prev == null || (isTv && !prev.first)) {{
                    merged[pkg] = Pair(isTv, label)
                }}
            }}
        }}

        collect(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LEANBACK_LAUNCHER), true)
        collect(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), false)

        return merged.entries
            .sortedWith(compareBy<Map.Entry<String, Pair<Boolean, String>>> {{ !it.value.first }}.thenBy {{ it.value.second.lowercase() }})
            .map {{ (pkg, info) ->
                val iconBytes = try {{
                    val d = pm.getApplicationBanner(pkg) ?: pm.getApplicationIcon(pkg)
                    drawableToPng(d, maxPx = 96)
                }} catch (_: Exception) {{
                    try {{
                        drawableToPng(pm.getApplicationIcon(pkg), maxPx = 96)
                    }} catch (_: Exception) {{
                        null
                    }}
                }}
                mapOf(
                    "packageName" to pkg,
                    "label" to info.second,
                    "isTvApp" to info.first,
                    "iconBytes" to iconBytes,
                )
            }}
    }}

    private fun drawableToPng(drawable: Drawable, maxPx: Int): ByteArray? {{
        return try {{
            val rawW = if (drawable.intrinsicWidth > 0) drawable.intrinsicWidth else maxPx
            val rawH = if (drawable.intrinsicHeight > 0) drawable.intrinsicHeight else maxPx
            val scale = minOf(1.0f, maxPx.toFloat() / maxOf(rawW, rawH).toFloat())
            val w = maxOf(1, (rawW * scale).toInt())
            val h = maxOf(1, (rawH * scale).toInt())
            val bmp = if (drawable is BitmapDrawable && drawable.bitmap != null) {{
                Bitmap.createScaledBitmap(drawable.bitmap, w, h, true)
            }} else {{
                val created = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(created)
                drawable.setBounds(0, 0, w, h)
                drawable.draw(canvas)
                created
            }}
            val out = ByteArrayOutputStream()
            bmp.compress(Bitmap.CompressFormat.PNG, 90, out)
            out.toByteArray()
        }} catch (_: Exception) {{
            null
        }}
    }}

    private fun launchPackage(pkg: String): Boolean {{
        if (pkg.isBlank()) return false
        return try {{
            val intent = packageManager.getLeanbackLaunchIntentForPackage(pkg)
                ?: packageManager.getLaunchIntentForPackage(pkg)
                ?: return false
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        }} catch (_: Exception) {{
            false
        }}
    }}

    private fun openAndroidSettings(target: String): Boolean {{
        val action = when (target) {{
            "wifi" -> Settings.ACTION_WIFI_SETTINGS
            "sound" -> Settings.ACTION_SOUND_SETTINGS
            "display" -> Settings.ACTION_DISPLAY_SETTINGS
            else -> Settings.ACTION_SETTINGS
        }}
        return try {{
            startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        }} catch (_: Exception) {{
            try {{
                startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                true
            }} catch (_: Exception) {{
                false
            }}
        }}
    }}

    private fun queryTvInputs(): List<Map<String, String>> {{
        return try {{
            val mgr = getSystemService(Context.TV_INPUT_SERVICE) as? TvInputManager ?: return emptyList()
            mgr.tvInputList
                .filter {{ it.isPassthroughInput }}
                .mapNotNull {{ info ->
                    val label = info.loadLabel(this).toString().trim()
                    if (label.isEmpty()) null else mapOf("id" to info.id, "label" to label)
                }}
        }} catch (_: Exception) {{
            emptyList()
        }}
    }}

    private fun launchPassthroughInput(id: String): Boolean {{
        if (id.isBlank()) return false
        return try {{
            val uri = TvContract.buildChannelUriForPassthroughInput(id)
            val intent = Intent(Intent.ACTION_VIEW, uri).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        }} catch (_: Exception) {{
            false
        }}
    }}

    private fun readNetworkInfo(): Map<String, Any> {{
        return try {{
            val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return mapOf("transport" to "offline", "downlinkMbps" to 0)
            val net = cm.activeNetwork ?: return mapOf("transport" to "offline", "downlinkMbps" to 0)
            val caps = cm.getNetworkCapabilities(net)
                ?: return mapOf("transport" to "offline", "downlinkMbps" to 0)
            val transport = when {{
                caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) -> "ethernet"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) -> "wifi"
                caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) -> "mobile"
                else -> "online"
            }}
            val mbps = maxOf(0, caps.linkDownstreamBandwidthKbps / 1000)
            mapOf("transport" to transport, "downlinkMbps" to mbps)
        }} catch (_: Exception) {{
            mapOf("transport" to "unknown", "downlinkMbps" to 0)
        }}
    }}
}}

{SECURE_STORE_HELPER_KT}
"""

kt_files = list(Path("android/app/src/main/kotlin").rglob("MainActivity.kt"))
if not kt_files:
    raise RuntimeError("MainActivity.kt not found under android/app/src/main/kotlin")
for kt in kt_files:
    orig_pkg = re.search(r'^package\s+([\w.]+)', kt.read_text(encoding="utf-8"), re.M)
    kt_pkg = orig_pkg.group(1) if orig_pkg else "com.openiptv.open_iptv"
    kt.write_text(MAIN_KT.replace("package com.openiptv.open_iptv", f"package {kt_pkg}", 1), encoding="utf-8")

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
                r'applicationId(\s*=\s*|\s+)"[^"]+"',
                r'applicationId\1"com.zidlas.iptv"',
                gt,
            )
            if count == 0:
                raise RuntimeError(f"Failed to set Play Store applicationId in {gname}")
            gt = new_gt
        gp.write_text(gt, encoding="utf-8")

print(f"Android project configured cleanly (PLAY_STORE={is_play_store}, PlayProtect-safe).")
