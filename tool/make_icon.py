#!/usr/bin/env python3
"""Generates the Idea Atlas launcher icon (one root node linked to two nodes).

Writes into android/app/src/main/res:
  - mipmap-*dpi/ic_launcher.png     (legacy icons for Android 7.x, API 24-25)
  - mipmap-anydpi-v26/ic_launcher.xml + drawable/ic_launcher_foreground.xml
    (adaptive icon for Android 8+, crisp at every size)
Safe to re-run. Needs Pillow:  pip install pillow
"""
import os, sys

try:
    from PIL import Image, ImageDraw
except ImportError:
    sys.exit("Pillow is missing. Run: pip install pillow")

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
if not os.path.isdir(RES):
    sys.exit("android/ not found. Run tool/setup.sh first.")

BG = (75, 58, 168)          # deep indigo
ROOT_COLOR = (255, 200, 87)  # warm amber for the root idea
NODE_COLOR = (255, 255, 255)
LINE_COLOR = (255, 255, 255)

# Layout in a 108 x 108 grid (same grid as the Android adaptive icon).
ROOT_XY, ROOT_R = (54, 38), 11
KIDS = [((33, 72), 8.5), ((75, 72), 8.5)]
LINE_W = 4


def draw_graph(size, rounded):
    """Renders the icon at `size` px, 8x supersampled for smooth edges."""
    ss = 8
    big = size * ss
    k = big / 108.0
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if rounded:
        d.rounded_rectangle([0, 0, big - 1, big - 1], radius=int(big * 0.22), fill=BG)
    else:
        d.rectangle([0, 0, big, big], fill=BG)
    # Scale the graph up a little for the legacy (non-adaptive) icon.
    s = 1.18 if rounded else 1.0
    def P(x, y):
        return ((54 + (x - 54) * s) * k, (54 + (y - 54) * s) * k)
    for (x, y), _ in KIDS:
        d.line([P(*ROOT_XY), P(x, y)], fill=LINE_COLOR, width=int(LINE_W * s * k))
        cx, cy = P(x, y)
        d.ellipse([cx - 0, cy - 0, cx, cy], fill=LINE_COLOR)
    for (x, y), r in KIDS:
        cx, cy = P(x, y); rr = r * s * k
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=NODE_COLOR)
    cx, cy = P(*ROOT_XY); rr = ROOT_R * s * k
    d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=ROOT_COLOR)
    return img.resize((size, size), Image.LANCZOS)


def circle_path(cx, cy, r):
    return f"M{cx},{cy - r} a{r},{r} 0 1,0 0,{2 * r} a{r},{r} 0 1,0 0,{-2 * r} z"


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(text)


# 1) Legacy PNGs
for folder, px in (("mdpi", 48), ("hdpi", 72), ("xhdpi", 96), ("xxhdpi", 144), ("xxxhdpi", 192)):
    out = os.path.join(RES, f"mipmap-{folder}", "ic_launcher.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    draw_graph(px, rounded=True).save(out)

# 2) Adaptive icon (vector foreground + colour background)
lines = " ".join(f"M{ROOT_XY[0]},{ROOT_XY[1]} L{x},{y}" for (x, y), _ in KIDS)
fg = f'''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:strokeColor="#FFFFFFFF" android:strokeWidth="{LINE_W}"
        android:strokeLineCap="round" android:pathData="{lines}"/>
    <path android:fillColor="#FFFFFFFF" android:pathData="{circle_path(*KIDS[0][0], KIDS[0][1])}"/>
    <path android:fillColor="#FFFFFFFF" android:pathData="{circle_path(*KIDS[1][0], KIDS[1][1])}"/>
    <path android:fillColor="#FFFFC857" android:pathData="{circle_path(*ROOT_XY, ROOT_R)}"/>
</vector>
'''
write(os.path.join(RES, "drawable", "ic_launcher_foreground.xml"), fg)
write(os.path.join(RES, "values", "ic_launcher_background.xml"),
      '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
      '    <color name="ic_launcher_background">#4B3AA8</color>\n</resources>\n')
write(os.path.join(RES, "mipmap-anydpi-v26", "ic_launcher.xml"),
      '<?xml version="1.0" encoding="utf-8"?>\n'
      '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
      '    <background android:drawable="@color/ic_launcher_background"/>\n'
      '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
      '</adaptive-icon>\n')

# Optional preview for you to look at (not part of the app build).
if "--preview" in sys.argv:
    draw_graph(512, rounded=True).save(os.path.join(ROOT, "icon_preview.png"))
print("Icon written to", RES)
