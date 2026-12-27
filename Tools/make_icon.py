#!/usr/bin/env python3
"""يرسم أيقونة التطبيق 1024x1024 (دراجة بيضاء على أزرق) بدون أي مكتبات خارجية.

تُشغَّل في CI قبل البناء لأن رفع الملفات الثنائية غير متاح،
ويمكن تشغيلها محليًا بنفس الطريقة: python3 Tools/make_icon.py
"""
import math
import os
import struct
import zlib

SIZE = 1024
OUT = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "CourierApp", "Assets.xcassets", "AppIcon.appiconset", "Icon.png",
)

# خلفية متدرجة زرقاء
TOP = (0, 140, 255)
BOTTOM = (0, 82, 214)
WHITE = (255, 255, 255)

canvas = bytearray(SIZE * SIZE * 3)
for y in range(SIZE):
    t = y / (SIZE - 1)
    r = int(TOP[0] + (BOTTOM[0] - TOP[0]) * t)
    g = int(TOP[1] + (BOTTOM[1] - TOP[1]) * t)
    b = int(TOP[2] + (BOTTOM[2] - TOP[2]) * t)
    row = bytes((r, g, b)) * SIZE
    canvas[y * SIZE * 3:(y + 1) * SIZE * 3] = row


def put(x, y, color=WHITE):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        i = (y * SIZE + x) * 3
        canvas[i:i + 3] = bytes(color)


def disc(cx, cy, radius, color=WHITE):
    for y in range(int(cy - radius), int(cy + radius) + 1):
        for x in range(int(cx - radius), int(cx + radius) + 1):
            if (x - cx) ** 2 + (y - cy) ** 2 <= radius ** 2:
                put(x, y, color)


def ring(cx, cy, radius, width):
    outer = radius + width / 2
    inner = radius - width / 2
    for y in range(int(cy - outer), int(cy + outer) + 1):
        for x in range(int(cx - outer), int(cx + outer) + 1):
            d = math.hypot(x - cx, y - cy)
            if inner <= d <= outer:
                put(x, y)


def line(x1, y1, x2, y2, width):
    half = width / 2
    min_x, max_x = int(min(x1, x2) - half - 1), int(max(x1, x2) + half + 1)
    min_y, max_y = int(min(y1, y2) - half - 1), int(max(y1, y2) + half + 1)
    dx, dy = x2 - x1, y2 - y1
    length_sq = dx * dx + dy * dy
    for y in range(min_y, max_y + 1):
        for x in range(min_x, max_x + 1):
            t = 0 if length_sq == 0 else max(0, min(1, ((x - x1) * dx + (y - y1) * dy) / length_sq))
            px, py = x1 + t * dx, y1 + t * dy
            if math.hypot(x - px, y - py) <= half:
                put(x, y)


# العجلتان
ring(320, 680, 150, 34)
ring(704, 680, 150, 34)
disc(320, 680, 26)
disc(704, 680, 26)

# هيكل الدراجة
line(320, 680, 480, 470, 30)   # من العجلة الخلفية للمقعد
line(480, 470, 640, 470, 30)   # الأنبوب العلوي
line(640, 470, 704, 680, 30)   # الشوكة الأمامية
line(320, 680, 520, 680, 30)   # الأنبوب السفلي الخلفي
line(520, 680, 640, 470, 30)   # الأنبوب السفلي الأمامي
line(520, 680, 480, 470, 30)   # أنبوب المقعد
disc(520, 680, 30)             # الدواسة
line(440, 440, 520, 440, 28)   # المقعد
line(640, 470, 660, 420, 28)   # عمود المقود
line(610, 415, 700, 415, 28)   # المقود

# الراكب: رأس وجسم وذراع وساق
disc(520, 270, 58)             # الرأس
line(520, 340, 470, 480, 44)   # الجذع
line(505, 380, 650, 425, 36)   # الذراع للمقود
line(470, 480, 560, 590, 40)   # الفخذ
line(560, 590, 520, 680, 36)   # الساق للدواسة
line(470, 480, 420, 600, 40)   # الساق الثانية
line(420, 600, 480, 680, 36)


def chunk(kind, data):
    return (
        struct.pack(">I", len(data))
        + kind
        + data
        + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    )


raw = bytearray()
for y in range(SIZE):
    raw.append(0)
    raw += canvas[y * SIZE * 3:(y + 1) * SIZE * 3]

png = (
    b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0))
    + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    + chunk(b"IEND", b"")
)

os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "wb") as f:
    f.write(png)
print(f"Wrote {OUT} ({len(png)} bytes)")
