#!/usr/bin/env python3
"""把一张方形图标原图处理成 iOS 用的 1024×1024 无透明 App 图标。

做三件事：
  1. 裁掉四周的白边（按"非纯白内容"自动找 bbox）
  2. 把原图自带圆角挡住的那四个角用相邻边缘色补上（避免出现白角）
  3. 缩放到 1024×1024 并转成 RGB（不带 alpha，否则 App Store 拒包）

用法：
    python tools/make-icon.py path/to/icon.png
    python tools/make-icon.py path/to/icon.png --radius 0.163
"""

import argparse
import os
import sys

from PIL import Image, ImageChops, ImageDraw

OUT = "SodaMusic/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
SIZE = 1024


def is_white(pixel, threshold=245):
    return all(c > threshold for c in pixel[:3])


def content_bbox(image):
    white = Image.new("RGB", image.size, (255, 255, 255))
    diff = ImageChops.difference(image.convert("RGB"), white).convert("L")
    mask = diff.point(lambda v: 255 if v > 12 else 0)
    bbox = mask.getbbox()
    if bbox is None:
        raise SystemExit("整张图都是白的，是不是选错文件了")
    return bbox


def square_crop(image):
    left, top, right, bottom = content_bbox(image)
    side = min(right - left, bottom - top)
    cx = (left + right) // 2
    cy = (top + bottom) // 2
    return image.convert("RGB").crop((cx - side // 2, cy - side // 2,
                                      cx - side // 2 + side, cy - side // 2 + side))


def fill_corners(image, radius_ratio):
    """每一行取左右最外侧非白像素的颜色，铺满该行；圆角外就被这些色补齐。"""
    w, h = image.size
    px = image.load()

    strip = Image.new("RGB", (1, h))
    sp = strip.load()
    fallback = (60, 160, 190)

    for y in range(h):
        left = right = None
        for x in range(w):
            if not is_white(px[x, y]):
                left = px[x, y]
                break
        for x in range(w - 1, -1, -1):
            if not is_white(px[x, y]):
                right = px[x, y]
                break
        if left and right:
            fallback = ((left[0] + right[0]) // 2, (left[1] + right[1]) // 2, (left[2] + right[2]) // 2)
        sp[0, y] = fallback

    background = strip.resize((w, h), Image.NEAREST)

    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, w - 1, h - 1], radius=int(w * radius_ratio), fill=255
    )
    return Image.composite(image, background, mask)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("source", help="原图路径（正方形最佳，带白边也能处理）")
    parser.add_argument("--radius", type=float, default=0.163, help="原图圆角占边长比例")
    parser.add_argument("--out", default=OUT)
    args = parser.parse_args()

    if not os.path.exists(args.source):
        raise SystemExit(f"找不到文件：{args.source}")

    image = Image.open(args.source)
    squared = square_crop(image)
    filled = fill_corners(squared, args.radius)
    final = filled.resize((SIZE, SIZE), Image.LANCZOS).convert("RGB")
    final.save(args.out, "PNG", optimize=True)

    print(f"[ok] {args.out}  {final.size[0]}x{final.size[1]}  mode={final.mode}")


if __name__ == "__main__":
    sys.exit(main())
