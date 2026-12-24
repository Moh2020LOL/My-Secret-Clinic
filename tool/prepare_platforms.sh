#!/usr/bin/env bash
# يولّد مجلدات المنصات (لا يلمس lib/ ولا pubspec.yaml) ويضبط الأذونات.
set -euo pipefail
flutter create --platforms=android,ios,web,windows --project-name iyadati --org com.iyadati .
rm -f test/widget_test.dart

manifest=android/app/src/main/AndroidManifest.xml
grep -q 'android.permission.INTERNET' "$manifest" || \
  sed -i.bak 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <application|' "$manifest"
sed -i.bak 's|android:label="[^"]*"|android:label="My Secret Clinic"|' "$manifest"
rm -f "$manifest.bak"

plist=ios/Runner/Info.plist
grep -q NSPhotoLibraryUsageDescription "$plist" || \
  sed -i.bak '0,/<dict>/s|<dict>|<dict>\n\t<key>NSPhotoLibraryUsageDescription</key>\n\t<string>لإرفاق صور ملف المريض</string>|' "$plist"
rm -f "$plist.bak"

sed -i.bak '/<key>CFBundleDisplayName<\/key>/{n;s|<string>.*</string>|<string>My Secret Clinic</string>|;}' "$plist"
sed -i.bak 's|<title>.*</title>|<title>My Secret Clinic</title>|' web/index.html
sed -i.bak 's|"name": "[^"]*"|"name": "My Secret Clinic"|; s|"short_name": "[^"]*"|"short_name": "Clinic"|' web/manifest.json
sed -i.bak 's|L"iyadati"|L"My Secret Clinic"|' windows/runner/main.cpp
rm -f "$plist.bak" web/*.bak windows/runner/*.bak

# مفتاح توقيع ثابت: بدونه لا يقبل أندرويد تحديث التطبيق، وحذفه يمسح البيانات.
# وlint معطل في بناء الإصدار (ينهار داخل مكتبة image_picker).
gradle=android/app/build.gradle.kts
grep -q 'tool/debug.keystore' "$gradle" || cat >> "$gradle" <<'GRADLE'

android {
    lint {
        checkReleaseBuilds = false
    }
    signingConfigs {
        getByName("debug") {
            storeFile = rootProject.file("../tool/debug.keystore") // tool/debug.keystore
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }
}
GRADLE
