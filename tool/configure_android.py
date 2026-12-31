"""Applies app settings to the android/ folder made by `flutter create`."""
import pathlib
import re
import sys

root = pathlib.Path(__file__).resolve().parent.parent
manifest = root / "android/app/src/main/AndroidManifest.xml"
gradle = root / "android/app/build.gradle.kts"


def fail(why):
    sys.exit(f"configure_android.py: {why}")


# 1. App name, and no Android cloud auto-backup of the database.
text = manifest.read_text()
if 'android:allowBackup' not in text:
    text, n = re.subn(
        r'android:label="[^"]*"',
        'android:label="Work Hours"\n        android:allowBackup="false"\n'
        '        android:fullBackupContent="false"',
        text, count=1)
    if n != 1:
        fail("app label not found in AndroidManifest.xml")
    manifest.write_text(text)

# 2. Sign release builds with the same key every time, so updates install over
#    the old version without erasing data.
props = dict(line.split("=", 1) for line in
             (root / "signing/key.properties").read_text().split())
text = gradle.read_text()
if 'create("release")' not in text:
    debug = 'signingConfig = signingConfigs.getByName("debug")'
    if debug not in text or "buildTypes {" not in text:
        fail("Gradle template changed; set release signing by hand")
    block = f'''signingConfigs {{
        create("release") {{
            storeFile = file("../../signing/release.jks")
            storePassword = "{props['storePassword']}"
            keyAlias = "{props['keyAlias']}"
            keyPassword = "{props['storePassword']}"
        }}
    }}

    buildTypes {{'''
    text = text.replace("buildTypes {", block, 1)
    text = text.replace(debug, 'signingConfig = signingConfigs.getByName("release")')
    gradle.write_text(text)
print("Android project configured.")
