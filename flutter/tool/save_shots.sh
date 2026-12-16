#!/bin/bash
# يحفظ اللقطات (مصغّرة webp) في مجلد plus-shots على فرع plus نفسه — للمراجعة فقط
set -e
OS="$1"
cd "$(git rev-parse --show-toplevel)"
python3 -m pip install -q pillow --break-system-packages 2>/dev/null || python3 -m pip install -q pillow
python3 - "$OS" <<'P'
import sys, glob, os, shutil
from PIL import Image
o = sys.argv[1]
for src, dst in ({'android': [('flutter/shots', 'android')], 'ios': [('flutter/shots/iphone', 'iphone'), ('flutter/shots/ipad', 'ipad')]}[o]):
    d = f'/tmp/ps/{dst}'
    os.makedirs(d, exist_ok=True)
    for f in glob.glob(src + '/*.png'):
        im = Image.open(f).convert('RGB'); h = 1100
        im.resize((round(im.width * h / im.height), h), Image.LANCZOS).save(f'{d}/{os.path.basename(f)[:-4]}.webp', quality=58, method=6)
    for t in glob.glob(src + '/*.txt'):
        shutil.copy(t, d)
P
ls /tmp/ps/*/*.webp >/dev/null 2>&1 || { echo "ما فيه لقطات"; exit 0; }
for d in /tmp/ps/*; do ls "$d"/*.webp >/dev/null 2>&1 || rm -rf "$d"; done
git config user.name "github-actions"; git config user.email "actions@users.noreply.github.com"
git checkout -q -- . || true
for i in 1 2 3 4 5; do
  git fetch -q origin plus && git checkout -qB plus origin/plus
  for d in /tmp/ps/*; do rm -rf "plus-shots/$(basename $d)"; mkdir -p plus-shots; cp -R "$d" plus-shots/; done
  git add -f plus-shots && git commit -qm "لقطات $OS" || exit 0
  git push -q origin plus && exit 0
  sleep 5
done
exit 1
