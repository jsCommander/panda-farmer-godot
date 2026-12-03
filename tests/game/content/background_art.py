"""Measure background composition from source pixels, without Godot or UI cover plates."""

from __future__ import annotations

from dataclasses import dataclass
from statistics import median

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

REFERENCE_SIZE: tuple[int, int] = (1920, 1080)
ANALYSIS_SIZE: tuple[int, int] = (480, 270)
CLEAR_RECT: tuple[int, int, int, int] = (384, 0, 1536, 432)
HORIZON_Y: int = 540
HORIZON_TOLERANCE: int = 24
DETAIL_CONTRAST: int = 32


@dataclass
class Measurement:
    detail_pixels: int
    horizon_y: float | None
    horizon_band: tuple[float, float] | None
    horizon_profile: list[tuple[int, int]]
    detail_mask: Image.Image
    issues: list[str]


def measure(source: Image.Image) -> Measurement:
    # A shared scale makes texture noise and line thickness comparable across PNG sizes.
    image: Image.Image = source.convert("RGB").resize(ANALYSIS_SIZE, Image.Resampling.LANCZOS)
    image = image.filter(ImageFilter.GaussianBlur(0.65))
    spread: Image.Image = ImageChops.subtract(image.filter(ImageFilter.MaxFilter(5)),
                                            image.filter(ImageFilter.MinFilter(5)))
    red, green, blue = spread.split()
    contrast: Image.Image = ImageChops.lighter(ImageChops.lighter(red, green), blue)
    edges: Image.Image = contrast.point(lambda value: 255 if value >= DETAIL_CONTRAST else 0)
    scale: int = REFERENCE_SIZE[0] // ANALYSIS_SIZE[0]
    clear: tuple[int, int, int, int] = tuple(value // scale for value in CLEAR_RECT)
    detail_mask: Image.Image = Image.new("L", ANALYSIS_SIZE)
    detail_mask.paste(edges.crop(clear), clear[:2])
    detail_pixels: int = detail_mask.histogram()[255]
    issues: list[str] = []
    if detail_pixels:
        issues.append(f"learning area contains {detail_pixels} high-contrast detail pixels; requires plain sky/background")

    # Trace the open ground connected to the bottom centre, not the strongest roof,
    # cloud or building edge elsewhere in the scene. The same rule covers floor/wall.
    ground: Image.Image = edges.copy()
    seed: tuple[int, int] = (ANALYSIS_SIZE[0] // 2, ANALYSIS_SIZE[1] - 1)
    profile: list[tuple[int, int]] = []
    if ground.getpixel(seed) == 0:
        ImageDraw.floodfill(ground, seed, 128)
        pixels = ground.load()
        colors = image.load()
        for x in range(clear[0], clear[2]):
            top: int = next((y for y in range(ANALYSIS_SIZE[1]) if pixels[x, y] == 128), ANALYSIS_SIZE[1])
            if top == 0 or top == ANALYSIS_SIZE[1]:
                continue
            # Locate the local ground rim, without following a connected facade upwards.
            candidates: range = range(max(1, top - 6), min(top + 1, ANALYSIS_SIZE[1] - 1))
            boundary: int = max(candidates, key=lambda y: max(abs(a - b) for a, b in
                                                             zip(colors[x, y - 1], colors[x, y + 1])))
            profile.append((x * scale, boundary * scale))
    horizon: float | None = None
    band: tuple[float, float] | None = None
    if len(profile) < (clear[2] - clear[0]) * 0.9:
        issues.append("cannot trace a ground/sky (or floor/wall) boundary across the central scene")
    else:
        heights: list[int] = sorted(y for _, y in profile)
        horizon = float(median(heights))
        band = (float(heights[len(heights) // 20]), float(heights[len(heights) * 19 // 20]))
        if band[0] < HORIZON_Y - HORIZON_TOLERANCE or band[1] > HORIZON_Y + HORIZON_TOLERANCE:
            issues.append(f"ground boundary is y={horizon:g}, central 90% band {band[0]:g}–{band[1]:g}; "
                          f"requires y={HORIZON_Y}±{HORIZON_TOLERANCE} on the shared 1920×1080 canvas")
    return Measurement(detail_pixels, horizon, band, profile, detail_mask, issues)


def report(source: Image.Image, measurement: Measurement, title: str) -> Image.Image:
    canvas: Image.Image = source.convert("RGBA").resize(REFERENCE_SIZE, Image.Resampling.LANCZOS)
    detail: Image.Image = Image.new("RGBA", REFERENCE_SIZE, (255, 30, 50, 0))
    detail.putalpha(measurement.detail_mask.resize(REFERENCE_SIZE, Image.Resampling.NEAREST)
                    .point(lambda value: 190 if value else 0))
    canvas.alpha_composite(detail)
    draw: ImageDraw.ImageDraw = ImageDraw.Draw(canvas)
    draw.rectangle(CLEAR_RECT, outline="#ff9900", width=4)
    for y in (HORIZON_Y - HORIZON_TOLERANCE, HORIZON_Y + HORIZON_TOLERANCE):
        draw.line((0, y, REFERENCE_SIZE[0], y), fill="#7acb64", width=2)
    draw.line((0, HORIZON_Y, REFERENCE_SIZE[0], HORIZON_Y), fill="#15e345", width=4)
    for x, y in measurement.horizon_profile:
        draw.ellipse((x - 2, y - 2, x + 2, y + 2), fill="#00eaff")
    draw.rectangle((12, 936, REFERENCE_SIZE[0] - 12, 1068), fill="#fffdf5", outline="#333333", width=2)
    font: ImageFont.FreeTypeFont = ImageFont.load_default(size=20)
    draw.text((24, 946), title, fill="black", font=font)
    draw.text((24, 974), "Orange: learning clear area. Red: forbidden detail. Green: expected horizon. Cyan: measured rim.",
              fill="black", font=font)
    draw.text((24, 1002), f"Detail pixels: {measurement.detail_pixels}. Ground y: {measurement.horizon_y}. "
              f"Central 90% band: {measurement.horizon_band}.", fill="black", font=font)
    return canvas.convert("RGB")
