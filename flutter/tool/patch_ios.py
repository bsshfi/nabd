"""يضبط مشروع الآيفون اللي يولّده `flutter create` (يشتغل في GitHub Actions على ماك).
- الاسم: نبض | NABD — أسباب الأذونات بالعربي — بالطول فقط — iOS 15 وفوق
- NABD_STORE=1: نسخة المتجر (إشعارات + ملحق الإشعارات + App Group) وتحتاج اشتراك أبل المدفوع.
  بدونها: نسخة تجربة تشتغل على الآيفون بحساب أبل مجاني (بدون إشعارات)."""
import os, plistlib, re, shutil
T = os.path.dirname(os.path.abspath(__file__))
I = os.path.join(T, '..', 'ios')
STORE = os.environ.get('NABD_STORE') == '1'
VER, BN = os.environ.get('VER', '6.0.0'), os.environ.get('BN', '1')

p = os.path.join(I, 'Runner', 'Info.plist')
d = plistlib.load(open(p, 'rb'))
d.update({
    'CFBundleDisplayName': 'نبض | NABD', 'CFBundleName': 'NABD', 'CFBundleDevelopmentRegion': 'ar', 'CFBundleLocalizations': ['ar'],
    'NSMicrophoneUsageDescription': 'عشان تسجّل رسائل صوتية لعائلتك',
    'NSCameraUsageDescription': 'عشان تصوّر وترسل الصورة لعائلتك',
    'NSPhotoLibraryUsageDescription': 'عشان تختار صورة ترسلها لعائلتك أو تخليها خلفية',
    'NSPhotoLibraryAddUsageDescription': 'عشان تحفظ صور ورسومات عائلتك في جهازك',
    'NSFaceIDUsageDescription': 'عشان تفتح المحادثة المقفولة بوجهك',
    'UISupportedInterfaceOrientations': ['UIInterfaceOrientationPortrait'],
    'UISupportedInterfaceOrientations~ipad': ['UIInterfaceOrientationPortrait', 'UIInterfaceOrientationPortraitUpsideDown'],
    'UIRequiresFullScreen': True, 'UIViewControllerBasedStatusBarAppearance': True,
    'LSMinimumSystemVersion': '15.0',
})
d.pop('LSMinimumSystemVersion')
if STORE:
    d['UIBackgroundModes'] = ['remote-notification']
gid = '662418953189-lpgnar0qq0rue2j8ch7m1nkciiedjj61.apps.googleusercontent.com'   # نفس _iosId في lib/core/backup.dart
if gid:
    d['GIDClientID'] = gid
    d['CFBundleURLTypes'] = [{'CFBundleTypeRole': 'Editor', 'CFBundleURLSchemes': ['.'.join(reversed(gid.split('.')))]}]
plistlib.dump(d, open(p, 'wb'))

shutil.copy(os.path.join(T, 'ios', 'AppDelegate.swift'), os.path.join(I, 'Runner', 'AppDelegate.swift'))
g = os.path.join(T, 'GoogleService-Info.plist')   # يطلع من Firebase لما ينضاف تطبيق الآيفون
if os.path.exists(g):
    shutil.copy(g, os.path.join(I, 'Runner', 'GoogleService-Info.plist'))

x = os.path.join(I, 'Runner.xcodeproj', 'project.pbxproj')
s = open(x, encoding='utf-8').read()
s = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.0;', s)
s = s.replace('developmentRegion = en;', 'developmentRegion = ar;')
open(x, 'w', encoding='utf-8').write(s)
pf = os.path.join(I, 'Podfile')
if os.path.exists(pf):
    t = open(pf, encoding='utf-8').read()
    t = re.sub(r"#?\s*platform :ios, '[\d.]+'", "platform :ios, '15.0'", t)
    open(pf, 'w', encoding='utf-8').write(t)

grp = {'com.apple.security.application-groups': ['group.com.wamdarc.nabd']}
if STORE:
    plistlib.dump({**grp, 'aps-environment': 'production', 'com.apple.developer.usernotifications.time-sensitive': True}, open(os.path.join(I, 'Runner', 'Runner.entitlements'), 'wb'))
    o = os.path.join(I, 'NabdNotify')
    shutil.copytree(os.path.join(T, 'ios', 'NabdNotify'), o, dirs_exist_ok=True)
    plistlib.dump(grp, open(os.path.join(o, 'NabdNotify.entitlements'), 'wb'))
    plistlib.dump({
        'CFBundleDevelopmentRegion': 'ar', 'CFBundleDisplayName': 'نبض', 'CFBundleExecutable': '$(EXECUTABLE_NAME)', 'CFBundleIdentifier': '$(PRODUCT_BUNDLE_IDENTIFIER)',
        'CFBundleInfoDictionaryVersion': '6.0', 'CFBundleName': '$(PRODUCT_NAME)', 'CFBundlePackageType': 'XPC!', 'CFBundleShortVersionString': VER, 'CFBundleVersion': BN,
        'NSExtension': {'NSExtensionPointIdentifier': 'com.apple.usernotifications.service', 'NSExtensionPrincipalClass': '$(PRODUCT_MODULE_NAME).NotificationService'},
    }, open(os.path.join(o, 'Info.plist'), 'wb'))

# الأيقونات للآيفون
y = os.path.join(T, '..', 'pubspec.yaml')
s = open(y, encoding='utf-8').read()
open(y, 'w', encoding='utf-8').write(s.replace('  android: true\n  ios: false\n', '  android: false\n  ios: true\n  remove_alpha_ios: true\n'))
print('✓ ios patched', 'store' if STORE else 'trial')
