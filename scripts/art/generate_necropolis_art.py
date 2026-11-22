"""Generate the authorized replacement zone art once; preserve request metadata."""

from concurrent.futures import ThreadPoolExecutor
import argparse
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "releases/art-openai/necropolis-v1"
REFS = Path("/Users/jscom/coding/ld60 - ai slop td/assets/exports")
STYLE = "Match the first four attached original handmade cartoon references: very thick uneven black ink outlines, large simple flat color fills, rough charming child-friendly shapes, no realistic shading, no gradients, no 3D, no polished vector detail, no lettering. Purple, muted blue-gray, bone cream and small acid-green accents. Friendly spooky necromancy, absolutely no gore or horror. "
JOBS = {
    "mobs": ("1536x1024", STYLE + "Transparent RGBA sprite sheet, SIX COMPLETE FULL-BODY enemies, THREE columns TWO rows, each cell 512x512, at least 30 px transparent padding, NO overlap, NO shadows, NO ground, no borders or grid. All face three-quarter LEFT toward the hero, angry large white eyes and tiny black pupils. Top row: a squat simple skeleton with a blunt bone club; a floating purple ghost with two little mitten hands; a small hunched blue-gray ghoul with two feet and two hands. Bottom row: a chunky bone guard in simple purple chest armor with a blunt bone shield; a purple bat with two large triangular ears and spread chunky wings; a little necromancer apprentice in a purple hood with a short crooked staff and TWO visible feet. One character per cell, opaque color fills and eyes, true transparent background, no skulls or other detached props outside bodies."),
    "background": ("1536x1024", STYLE + "A wide 16:9 battle arena background for NECROPOLIS. Image 5 is an existing approved arena: preserve its camera/composition, wide empty flat foreground for fighters across the bottom two-thirds, a high horizon and distant simple scenery only across the top third. Muted gray-purple stone floor, small distant crooked mausoleums, two broken stone arches, a few blunt bone-shaped fence posts and acid-green windows, pale desaturated purple sky. NOT a cemetery full of detailed gravestones. No characters, no enemies, no panda, no text, no foreground obstacles, no HUD or frame. Fully opaque landscape, not a transparent sprite sheet."),
    "island": ("1536x1024", STYLE + "One isolated world-map island, transparent RGBA PNG. Image 5 is the original fifth island layout that this replaces: keep the same overall outer land silhouette, same top-down three-quarter overhead view, similar proportions and same clear open playable areas. Replace math-city scenery with a NECROPOLIS: muted gray-purple rocky island, a few small crooked purple-roof mausoleums, two little blunt bone arches, some desaturated purple leafless trees and tiny acid-green windows. Leave the whole central route area EMPTY for seven separately drawn game markers; do NOT draw paths, roads, characters, numbers, markers or text. Dark rough hand-drawn border, simple flat fills. Not a floating vertical cliff slice. True transparency outside the island, no shadows, background, checkerboard or watermark."),
}


def run(name: str, out: Path) -> dict:
    size, prompt = JOBS[name]
    args = [sys.executable, str(ROOT / "scripts/art/openai_image.py"), "edit"]
    for ref in ("dev_head.png", "dev_front.png", "dev_backend.png", "shit_body.png"):
        args += ["--image", str(REFS / ref)]
    reference = "unused/assets/battle/world_map/numbers.png" if name == "island" else "assets/battle/backgrounds/forest_clearing.png"
    args += ["--image", str(ROOT / reference), "--prompt", prompt,
             "--out", str(out / (name + ".png")), "--size", size,
             "--background", "opaque" if name == "background" else "transparent",
             "--quality", "high", "--timeout", "600"]
    result = subprocess.run(args, capture_output=True, text=True, check=False)
    (out / (name + ".log")).write_text(result.stdout + result.stderr)
    row = {"name": name, "exit_code": result.returncode, "automatic_retries": 0}
    print(json.dumps(row), flush=True)
    return row


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--only", nargs="+", choices=tuple(JOBS), default=list(JOBS))
    parser.add_argument("--out-dir", type=Path, default=OUT)
    args = parser.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=3) as pool:
        rows = list(pool.map(lambda name: run(name, args.out_dir), args.only))
    (args.out_dir / "generation_manifest.json").write_text(json.dumps(rows, indent=2) + "\n")
    raise SystemExit(0 if all(row["exit_code"] == 0 for row in rows) else 1)


if __name__ == "__main__":
    main()
