#!/usr/bin/env python3
"""Build square install icons from the existing brand asset; no new branding."""
from pathlib import Path
from PIL import Image, ImageOps

root = Path(__file__).resolve().parents[1]
source = Image.open(root / "assets" / "gagarin-logo.webp").convert("RGBA")
for size in (180, 192, 512):
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 255))
    logo = ImageOps.contain(source, (round(size * .80), round(size * .80)), Image.Resampling.LANCZOS)
    canvas.alpha_composite(logo, ((size-logo.width)//2, (size-logo.height)//2))
    canvas.convert("RGB").save(root / "assets" / f"pwa-icon-{size}.png", optimize=True)
