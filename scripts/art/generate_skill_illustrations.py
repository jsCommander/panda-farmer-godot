"""Generate location-themed skill illustration sheets with approved references."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
REFS = Path("/Users/jscom/coding/ld60 - ai slop td/assets/exports")
COLLECTIONS = json.loads((ROOT / "scripts/art/data/skill_illustrations.json").read_text())
BACKGROUNDS = {
    "common": "forest_clearing", "forest": "forest_clearing", "robots": "robots_yard",
    "ocean": "ocean_seabed", "space": "space_plain", "necropolis": "necropolis",
}
PALETTES = {
    "common": "natural wood, steel, purple magic and a few warm accents; neutral starter equipment",
    "forest": "oak brown, moss green, leafy lime, occasional purple woodland mushrooms",
    "robots": "blue-gray industrial steel, chunky yellow machinery, copper wiring",
    "ocean": "turquoise water, blue shells, pink coral and purple sea creatures",
    "space": "purple space hardware, cyan crystals and cratered gray moon rocks",
    "necropolis": "cream bones, purple stone and cloth, acid-green spirit light; friendly, never horror",
}


def run(theme: str, output: Path, rows: list[list[str]]) -> int:
    height = max(2, (len(rows) + 3) // 4) * 384
    subjects = "; ".join(f"cell {index + 1}: {subject}" for index, (_, subject) in enumerate(rows))
    prompt = (
        f"Create a transparent {1536}x{height} production sprite sheet, FOUR columns and {height // 384} rows, "
        "equal square 384x384 cells in row-major order. Each cell contains ONE complete COMPACT SKILL ILLUSTRATION. "
        "Use the first four attached original handmade raster references for their thick uneven near-black outlines, "
        "large flat saturated fills and chunky deliberately simple drawing. Use image five for the location palette, "
        "not for scenery. Do not copy reference characters, eyes or bodies; never draw excrement. "
        f"Location palette: {PALETTES[theme]}. "
        "These are distinctive illustrations of specific actions, NOT generic stat icons, damage-type symbols or status badges. "
        "A skill should depict its own equipment or creature performing the action, with a unique silhouette. "
        "Do not draw standalone hearts, biceps, brains, generic shields, isolated poison drops, generic snowflakes or buff arrows. "
        "One or two large props maximum per compact illustration. Recognizable at 64px. No slick vector detail, gradients, "
        "realism, gore, 3D, glossy shading, tiny detail or fuzzy glow. Genuine RGBA transparency outside opaque silhouettes. "
        "No tile backgrounds, scenery, floor, shadows, checkerboard, borders, grid, captions, letters or numbers. "
        "Keep every complete illustration within the central 280x280 pixels of its cell, with at least 52 pixels of "
        "fully transparent padding on every side. Never cross a cell boundary. Draw each subject once, in this exact order: "
        + subjects + ". Any remaining cells at the end are completely empty transparent cells."
    )
    args = [sys.executable, str(ROOT / "scripts/art/openai_image.py"), "edit"]
    for name in ("dev_head.png", "dev_front.png", "dev_backend.png", "shit_body.png"):
        args += ["--image", str(REFS / name)]
    args += ["--image", str(ROOT / f"assets/battle/backgrounds/{BACKGROUNDS[theme]}.png"),
             "--prompt", prompt, "--out", str(output / f"{theme}.png"),
             "--size", f"1536x{height}", "--quality", "high", "--timeout", "600"]
    result = subprocess.run(args, capture_output=True, text=True, check=False)
    (output / f"{theme}.log").write_text(result.stdout + result.stderr)
    print(json.dumps({"theme": theme, "icons": len(rows), "exit_code": result.returncode,
                      "automatic_retries": 0}), flush=True)
    if result.returncode:
        print(result.stdout + result.stderr, file=sys.stderr, flush=True)
    return result.returncode


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True, help="New ignored output directory.")
    parser.add_argument("--theme", choices=COLLECTIONS, action="append")
    parser.add_argument("--skill", choices=[row[0] for rows in COLLECTIONS.values() for row in rows], action="append")
    args = parser.parse_args()
    output = args.output.resolve()
    if ROOT / "releases/art-openai" not in output.parents:
        parser.error("Output must be under releases/art-openai.")
    output.mkdir(parents=True, exist_ok=True)
    collections = {theme: [row for row in COLLECTIONS[theme] if not args.skill or row[0] in args.skill]
                   for theme in (args.theme or COLLECTIONS)}
    collections = {theme: rows for theme, rows in collections.items() if rows}
    if not collections:
        parser.error("No skills match the selected themes.")
    themes = list(collections)
    for theme in themes:
        if (output / f"{theme}.png").exists() or (output / f"{theme}.png.json").exists():
            parser.error(f"A request record already exists for {theme}; no automatic retry is permitted.")
    (output / "collections.json").write_text(json.dumps(collections, ensure_ascii=False, indent=2) + "\n")
    with ThreadPoolExecutor(max_workers=3) as pool:
        codes = list(pool.map(lambda theme: run(theme, output, collections[theme]), themes))
    raise SystemExit(0 if all(code == 0 for code in codes) else 1)


if __name__ == "__main__":
    main()
