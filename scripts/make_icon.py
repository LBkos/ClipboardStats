#!/usr/bin/env python3
"""Draws the Pasteboard app icon (clipboard + bar chart) at 1024px."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 4096
OUT = Path(__file__).resolve().parent.parent / "Resources" / "AppIcon-1024.png"


def gradient(top: tuple[int, int, int], bottom: tuple[int, int, int]) -> Image.Image:
    y = np.linspace(0.0, 1.0, SIZE)[:, None]
    x = np.linspace(0.0, 1.0, SIZE)[None, :]
    t = np.clip(0.78 * y + 0.22 * x, 0.0, 1.0)[..., None]
    top_arr = np.array(top, dtype=np.float64)
    bottom_arr = np.array(bottom, dtype=np.float64)
    pixels = top_arr * (1.0 - t) + bottom_arr * t
    return Image.fromarray(pixels.astype(np.uint8), "RGB").convert("RGBA")


def main() -> None:
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))

    # Rounded-square background.
    radius = 900
    background = gradient((78, 105, 255), (138, 63, 227))
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [96, 96, SIZE - 96, SIZE - 96], radius=radius, fill=255
    )
    canvas.paste(background, (0, 0), mask)

    draw = ImageDraw.Draw(canvas, "RGBA")

    # Inner highlight along the top edge.
    draw.rounded_rectangle(
        [128, 128, SIZE - 128, SIZE - 128],
        radius=radius - 30,
        outline=(255, 255, 255, 46),
        width=14,
    )

    # Soft drop shadow under the clipboard.
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        [1150, 1080, 2946, 3210], radius=250, fill=(28, 20, 70, 110)
    )
    shadow = shadow.filter(ImageFilter.GaussianBlur(45))
    canvas.alpha_composite(shadow)

    # Clipboard body and clip.
    draw.rounded_rectangle([1660, 820, 2436, 1180], radius=150, fill="white")
    draw.rounded_rectangle([1130, 1000, 2966, 3170], radius=250, fill="white")

    # Chart bars inside the clipboard.
    bars = [
        (1390, 560, (76, 111, 255)),
        (1900, 1010, (114, 82, 240)),
        (2410, 1440, (154, 62, 226)),
    ]
    bottom = 2920
    for x, height, color in bars:
        draw.rounded_rectangle(
            [x, bottom - height, x + 420, bottom], radius=120, fill=color
        )

    # Small notch at the top of the clip.
    draw.rounded_rectangle([1870, 900, 2226, 982], radius=40, fill=(230, 232, 245, 255))

    icon = canvas.resize((1024, 1024), Image.LANCZOS)
    icon.save(OUT)
    print(f"Wrote {OUT}")


if __name__ == "__main__":
    main()
