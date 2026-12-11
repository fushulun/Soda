#!/usr/bin/env python3
"""生成 App 图标（1024×1024，无透明通道）。

风格跟着 App 走：汽水绿到青的渐变 + 白色 EQ 竖条。
改配色/图案改这里的常量，重跑即可，别去手搓 PNG。

用法：python tools/make-icon.py
"""

from PIL import Image, ImageDraw, ImageFilter

SIZE = 1024
TOP_LEFT = (59, 232, 123)      # #3BE87B 汽水绿
BOTTOM_RIGHT = (31, 201, 201)  # #1FC9C9 青
BARS = [0.42, 0.68, 1.0, 0.62, 0.36]   # 五根竖条的相对高度
BAR_WIDTH = 94
BAR_GAP = 46
BAR_RADIUS = 40


def gradient(size):
    """对角渐变：先横向插值，再纵向叠加，最后转成 RGB。"""
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x / size + y / size) / 2
            px[x, y] = (
                int(TOP_LEFT[0] + (BOTTOM_RIGHT[0] - TOP_LEFT[0]) * t),
                int(TOP_LEFT[1] + (BOTTOM_RIGHT[1] - TOP_LEFT[1]) * t),
                int(TOP_LEFT[2] + (BOTTOM_RIGHT[2] - TOP_LEFT[2]) * t),
            )
    return img


def main():
    img = gradient(SIZE).convert("RGBA")

    # 左上角一团柔光，避免大色块太平
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    g.ellipse((-260, -300, 760, 700), fill=(255, 255, 255, 46))
    glow = glow.filter(ImageFilter.GaussianBlur(120))
    img = Image.alpha_composite(img, glow)

    # 五根竖条：底部对齐、垂直居中
    bars = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(bars)

    total_w = len(BARS) * BAR_WIDTH + (len(BARS) - 1) * BAR_GAP
    start_x = (SIZE - total_w) // 2
    max_bar_h = int(SIZE * 0.50)
    baseline = SIZE // 2 + max_bar_h // 2

    for i, ratio in enumerate(BARS):
        h = int(max_bar_h * ratio)
        x0 = start_x + i * (BAR_WIDTH + BAR_GAP)
        d.rounded_rectangle(
            (x0, baseline - h, x0 + BAR_WIDTH, baseline),
            radius=BAR_RADIUS,
            fill=(255, 255, 255, 235),
        )

    # 竖条外发光
    shadow = bars.filter(ImageFilter.GaussianBlur(38))
    img = Image.alpha_composite(img, shadow)
    img = Image.alpha_composite(img, bars)

    out = img.convert("RGB")
    target = "SodaMusic/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
    out.save(target, "PNG", optimize=True)
    print("saved", target, out.size)


if __name__ == "__main__":
    main()
