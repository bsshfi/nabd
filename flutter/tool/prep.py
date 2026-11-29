"""ينسخ محرّك الشخصيات من نسخة الويب (chars.js + avatars.js) عشان التطبيق يرسمها بنفس الشكل بالضبط"""
import os, shutil
R = os.path.join(os.path.dirname(__file__), '..', '..')
O = os.path.join(os.path.dirname(__file__), '..', 'assets', 'js')
os.makedirs(O, exist_ok=True)
for f in ['chars.js', 'avatars.js']:
    shutil.copy(os.path.join(R, f), os.path.join(O, f))
print('✓ js copied')
