"""Generate the four authorized location collections once, without automatic retries."""

from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "releases/art-openai/zone-collections-v1"
REFS = Path("/Users/jscom/coding/ld60 - ai slop td/assets/exports")
ZONES = json.loads((ROOT / "scripts/art/data/zone_collections.json").read_text())
STYLE = "Match the first four actual original handmade cartoon style references: thick uneven near-black outlines, large flat saturated color fills, minimal chunky details, no polished vector detail, no realism, no gradients, no 3D. True transparent RGBA outside silhouettes, enclosed color fills opaque. No text, captions, grid, borders, frame, ground, shadows or checkerboard. "


def prompt(zone: str, category: str) -> str:
    data = ZONES[zone]
    if category == "equipment":
        items = "; ".join(f"cell {index + 1}: {row[2]}" for index, row in enumerate(data[category]))
        return STYLE + "1536x1024 transparent sheet, FOUR columns and TWO rows, eight 384x512 cells; seven isolated equipment items, last cell empty. At least 36 px transparent padding inside each cell, no overlap or clipped silhouettes. Match the panda wearer facing THREE-QUARTER RIGHT. Image 6 is our original assembled panda facing right: these items must be wearable on this rig. Image 7 is the original farmer hat for orientation only. Weapons stand UPRIGHT with the handle at bottom center, striking/tip head above. Every headwear item is ONE FLAT FOREGROUND OVERLAY on the forehead, with a single open downward brim, never a hollow helmet or face frame. Omit all rear walls, inner lining, far/right cheek flaps, chin bars and back ring arcs. A near-side temple detail may extend on image LEFT only. Crowns and wreaths show ONLY their front tiara strip, never a complete oval or receding rear half. Hoods are soft caps above the eyebrows, not tunnels around the face. Headwear sits on TOP of the panda's head and must NOT cover the eyes, nose or mouth. These foreground-only constraints override any description of an opening or rim below. Order left-to-right top row, then bottom row: " + items + "."
    if category == "skills":
        items = "; ".join(f"cell {index + 1}: {row[2]}" for index, row in enumerate(data[category]))
        return STYLE + "1536x1536 transparent skill icon sheet, FOUR columns TWO rows, eight 384x768 cells, a SINGLE LARGE compact icon centered in each cell. Each entire icon fits comfortably inside a square area in its cell, at least 50 px transparent padding, no overlap. No colored tile backgrounds. Clear simple silhouettes readable at 64 px. Order left-to-right top row, then bottom row: " + items + "."
    return STYLE + "1536x1024 transparent sprite sheet. THREE equal columns ONE row, one separate COMPLETE full-body creature per column. At least 50 px transparent padding around each entire creature; all feet align on y=920. First form fits within 350x450 px; second within 390x580; third within 420x700. No clipping or crossing cell boundaries. " + data["pet_art"]


def run(job: tuple[str, str]) -> dict:
    zone, category = job
    args = [sys.executable, str(ROOT / "scripts/art/openai_image.py"), "edit"]
    for ref in ("dev_head.png", "dev_front.png", "dev_backend.png", "shit_body.png"):
        args += ["--image", str(REFS / ref)]
    args += ["--image", str(ROOT / "assets/battle/backgrounds" / (ZONES[zone]["background"] + ".png"))]
    if category == "equipment":
        args += ["--image", str(ROOT / "releases/ui-review/builds-v1/panda-reference.png"),
                 "--image", str(ROOT / "unused/assets/images/items/item_farmer_hat.png")]
    args += ["--prompt", prompt(zone, category), "--out", str(OUT / (zone + "_" + category + ".png")),
             "--size", "1536x1536" if category == "skills" else "1536x1024",
             "--quality", "high", "--timeout", "600"]
    result = subprocess.run(args, capture_output=True, text=True, check=False)
    (OUT / (zone + "_" + category + ".log")).write_text(result.stdout + result.stderr)
    row = {"zone": zone, "category": category, "exit_code": result.returncode, "automatic_retries": 0}
    print(json.dumps(row), flush=True)
    return row


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = [(zone, category) for zone in ZONES for category in ("equipment", "skills", "pet")]
    with ThreadPoolExecutor(max_workers=3) as pool:
        rows = list(pool.map(run, jobs))
    (OUT / "generation_manifest.json").write_text(json.dumps(rows, indent=2) + "\n")
    raise SystemExit(0 if all(row["exit_code"] == 0 for row in rows) else 1)


if __name__ == "__main__":
    main()
