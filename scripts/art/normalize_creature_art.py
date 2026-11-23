"""Prepare the three fixed creature PNG formats; never fit individual art at runtime.

Check: python3 scripts/art/normalize_creature_art.py --check
Prepare: python3 scripts/art/normalize_creature_art.py --write --backup releases/creature-art-originals
"""

from __future__ import annotations

import argparse
import shutil
from dataclasses import dataclass
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]


@dataclass(frozen=True)
class Format:
    folder: str
    canvas: tuple[int, int]
    full_height: bool = True


FORMATS = (
    Format("enemies", (660, 480)),
    Format("pets", (540, 420)),
    Format("bosses", (760, 480), full_height=False),
)


def problems(image: Image.Image, size: tuple[int, int], full_height: bool = True) -> list[str]:
    bounds = image.getchannel("A").getbbox()
    errors = []
    if image.size != size:
        errors.append(f"canvas {image.size}, expected {size}")
    if bounds is None:
        errors.append("empty artwork")
    else:
        left, top, right, bottom = bounds
        if (full_height and top != 0) or bottom != size[1]:
            expected = f"0..{size[1]}" if full_height else f"bottom at {size[1]}"
            errors.append(f"visible vertical bounds {top}..{bottom}, expected {expected}")
        if abs((left + right) / 2 - size[0] / 2) > 0.5:
            errors.append("visible artwork is not horizontally centered")
    return errors


def normalize(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    if not problems(image, size):
        return image.copy()
    bounds = image.getchannel("A").getbbox()
    if bounds is None:
        raise ValueError("Cannot normalize empty artwork")
    content = image.crop(bounds)
    height = size[1]
    width = round(content.width * height / content.height)
    if width > size[0]:
        raise ValueError(f"Artwork needs {width}px width at the fixed {height}px height; canvas is {size}")
    content = content.resize((width, height), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", size)
    canvas.paste(content, ((size[0] - width) // 2, 0))
    errors = problems(canvas, size)
    if errors:
        raise ValueError("; ".join(errors))
    return canvas


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--write", action="store_true")
    parser.add_argument("--backup", type=Path, help="Required for writes; preserve original PNGs here")
    args = parser.parse_args()
    if args.write and args.backup is None:
        parser.error("--write requires --backup")
    prepared: list[tuple[Path, Image.Image]] = []
    errors: list[str] = []
    checked = 0
    for format in FORMATS:
        for path in sorted((ROOT / "assets/battle" / format.folder).rglob("*.png")):
            checked += 1
            with Image.open(path) as source:
                image = source.convert("RGBA")
            issues = problems(image, format.canvas, format.full_height)
            if not issues:
                continue
            if args.check:
                errors.append(f"{path.relative_to(ROOT)}: {'; '.join(issues)}")
            elif not format.full_height:
                errors.append(f"{path.relative_to(ROOT)}: prepare boss poses together at one body scale; do not independently fit a pose by its alpha bounds")
            else:
                try:
                    prepared.append((path, normalize(image, format.canvas)))
                except ValueError as error:
                    errors.append(f"{path.relative_to(ROOT)}: {error}")
    if errors:
        raise SystemExit("\n".join(errors))
    # Prepare and check the complete batch before changing any source file.
    for path, image in prepared:
        backup = args.backup / path.relative_to(ROOT)
        if backup.exists():
            raise SystemExit(f"Refusing to overwrite original backup: {backup}")
    for path, image in prepared:
        backup = args.backup / path.relative_to(ROOT)
        backup.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, backup)
        image.save(path)
    print(f"Creature artwork: {checked} PNGs checked, {len(prepared)} normalized")


if __name__ == "__main__":
    main()
