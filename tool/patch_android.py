"""flutter create が作った設定に、アプリ名などの表示だけを足す（CIで実行）。"""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
man = root / 'android/app/src/main/AndroidManifest.xml'
if man.exists():
    s = man.read_text(encoding='utf-8')
    s = re.sub(r'android:label="[^"]*"', 'android:label="学生アプリ(モック)"', s, count=1)
    man.write_text(s, encoding='utf-8')
# 起動直後（Flutterの描画前）も、スプラッシュと同じ色にする
LAUNCH = '<?xml version="1.0" encoding="utf-8"?>\n<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n    <item><color android:color="#0D5C4B"/></item>\n</layer-list>\n'
for d in ['drawable', 'drawable-v21']:
    f = root / f'android/app/src/main/res/{d}/launch_background.xml'
    if f.exists():
        f.write_text(LAUNCH, encoding='utf-8')
idx = root / 'web/index.html'
if idx.exists():
    h = idx.read_text(encoding='utf-8')
    h = re.sub(r'<title>[^<]*</title>', '<title>学生アプリ（モック）</title>', h, count=1)
    if 'apple-mobile-web-app-title' not in h:
        h = h.replace('</head>', '  <meta name="apple-mobile-web-app-title" content="学生アプリ">\n  <meta name="theme-color" content="#0D5C4B">\n  <style>html,body{background:#0D5C4B}</style>\n</head>', 1)
    idx.write_text(h, encoding='utf-8')
man_json = root / 'web/manifest.json'
if man_json.exists():
    m = man_json.read_text(encoding='utf-8')
    m = re.sub(r'"name":\s*"[^"]*"', '"name": "学生アプリ（モック）"', m, count=1)
    m = re.sub(r'"short_name":\s*"[^"]*"', '"short_name": "学生アプリ"', m, count=1)
    man_json.write_text(m, encoding='utf-8')
print('patched')
