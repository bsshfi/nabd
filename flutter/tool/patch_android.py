"""يضبط مشروع الأندرويد اللي يولّده `flutter create` (يشتغل في GitHub Actions).
- الاسم: نبض | NABD — بالطول فقط — الصلاحيات (إنترنت، ميكروفون، إشعارات، اهتزاز)
- مفتاح التوقيع التجريبي الثابت عشان التحديث يتثبّت فوق القديم"""
import os, re, shutil
A = os.path.join(os.path.dirname(__file__), '..', 'android')
man = os.path.join(A, 'app', 'src', 'main', 'AndroidManifest.xml')
s = open(man, encoding='utf-8').read()
s = re.sub(r'android:label="[^"]*"', 'android:label="نبض | NABD"', s, count=1)
for perm in ['android.permission.INTERNET', 'android.permission.RECORD_AUDIO', 'android.permission.POST_NOTIFICATIONS', 'android.permission.VIBRATE', 'android.permission.WAKE_LOCK']:
    if perm not in s:
        s = s.replace('<application', f'<uses-permission android:name="{perm}"/>\n    <application', 1)
if 'screenOrientation' not in s:
    s = s.replace('android:name=".MainActivity"', 'android:name=".MainActivity"\n            android:screenOrientation="portrait"', 1)
if 'xmlns:tools' not in s:
    s = s.replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
if 'permission.AD_ID' not in s:
    s = s.replace('<application', '<uses-permission android:name="com.google.android.gms.permission.AD_ID" tools:node="remove"/>\n    <application', 1)
open(man, 'w', encoding='utf-8').write(s)

shutil.copy(os.path.join(os.path.dirname(__file__), 'nabd-test.keystore'), os.path.join(A, 'app', 'nabd-test.keystore'))
g = os.path.join(A, 'app', 'build.gradle.kts')
t = open(g, encoding='utf-8').read()
if 'nabd-test.keystore' not in t:
    t = t.replace('    buildTypes {', '''    signingConfigs {
        create("upload") {
            storeFile = file("upload.jks")
            storePassword = System.getenv("NABD_KEYSTORE_PASSWORD") ?: ""
            keyAlias = System.getenv("NABD_KEY_ALIAS") ?: ""
            keyPassword = System.getenv("NABD_KEY_PASSWORD") ?: ""
        }
        create("nabd") {
            storeFile = file("nabd-test.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }

    buildTypes {''', 1)
    t = t.replace('signingConfig = signingConfigs.getByName("debug")', 'signingConfig = if (System.getenv("NABD_PLAY") == "1") signingConfigs.getByName("upload") else signingConfigs.getByName("nabd")')
t = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 23', t)
open(g, 'w', encoding='utf-8').write(t)
print('✓ android patched')
