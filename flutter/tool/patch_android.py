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

# 🔔 الإشعارات: Firebase (google-services) + أيقونة شريط الحالة + desugaring لمكتبة الإشعارات
T = os.path.dirname(__file__)
shutil.copy(os.path.join(T, 'google-services.json'), os.path.join(A, 'app', 'google-services.json'))
for d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']:
    o = os.path.join(A, 'app', 'src', 'main', 'res', 'drawable-' + d)
    os.makedirs(o, exist_ok=True)
    shutil.copy(os.path.join(T, 'res', 'drawable-' + d + '.png'), os.path.join(o, 'ic_stat_nabd.png'))
sg = os.path.join(A, 'settings.gradle.kts')
u = open(sg, encoding='utf-8').read()
if 'google-services' not in u:
    u = re.sub(r'(id\("com\.android\.application"\)[^\n]*\n)', r'\1    id("com.google.gms.google-services") version "4.4.2" apply false\n', u, count=1)
    open(sg, 'w', encoding='utf-8').write(u)
t = open(g, encoding='utf-8').read()
if 'google-services' not in t:
    t = re.sub(r'(plugins \{\n)', r'\1    id("com.google.gms.google-services")\n', t, count=1)
if 'isCoreLibraryDesugaringEnabled' not in t:
    t = t.replace('compileOptions {', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', 1)
    t = t.rstrip() + '\n\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
open(g, 'w', encoding='utf-8').write(t)
if 'google-services' not in u or 'google-services' not in t or 'isCoreLibraryDesugaringEnabled' not in t:
    raise SystemExit('✗ gradle patch failed')
print('✓ firebase patched')

# ⬛ Edge-to-edge (أندرويد ١٥): MainActivity يفعّل enableEdgeToEdge لكل إصدارات أندرويد (تنبيه Play)
import glob, urllib.request
T = os.path.dirname(os.path.abspath(__file__))
for _ma in glob.glob(os.path.join(A, 'app', 'src', 'main', 'kotlin', '**', 'MainActivity.kt'), recursive=True):
    _pkg = re.search(r'^package\s+([\w.]+)', open(_ma, encoding='utf-8').read(), re.M).group(1)
    open(_ma, 'w', encoding='utf-8').write(f'''package {_pkg}

import android.os.Bundle
import androidx.activity.enableEdgeToEdge
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity() {{
    override fun onCreate(savedInstanceState: Bundle?) {{
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
    }}
}}
''')
_g = os.path.join(A, 'app', 'build.gradle.kts')
_t = open(_g, encoding='utf-8').read()
if 'androidx.activity:activity-ktx' not in _t:
    if re.search(r'^dependencies\s*\{', _t, re.M):
        _t = re.sub(r'^dependencies\s*\{', 'dependencies {\n    implementation("androidx.activity:activity-ktx:1.9.3")', _t, count=1, flags=re.M)
    else:
        _t += '\ndependencies {\n    implementation("androidx.activity:activity-ktx:1.9.3")\n}\n'
    open(_g, 'w', encoding='utf-8').write(_t)

# 🔒 سياسة الخصوصية داخل التطبيق: آخر نسخة من الموقع (فرع main) — والتطبيق يحدّثها بنفسه لما يكون فيه إنترنت
_pv = os.path.join(T, '..', 'assets', 'brand', 'privacy.html')
try:
    _r = urllib.request.urlopen('https://raw.githubusercontent.com/bsshfi/nabd/main/privacy.html', timeout=20).read()
    open(_pv, 'wb').write(_r)
except Exception as _e:
    print('تحذير: ما قدرت أجيب الخصوصية من main، أستخدم النسخة المحلية', _e)
    shutil.copy(os.path.join(T, '..', '..', 'privacy.html'), _pv)
print('✓ edge-to-edge + privacy')
