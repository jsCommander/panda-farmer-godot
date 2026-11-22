"""Crop generated build sheets and clean alpha; never synthesize artwork or call APIs."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "releases/art-openai/builds-forest-v1"
MANIFEST = SOURCE / "prepared_assets.json"
SHEETS = {
    "forest_equipment": (4, 2, 48, 205, "assets/images/items/forest", [
        "rootbreaker", "thicket_staff", "spore_wand", "grove_call",
        "bark_guard", "druid_wreath", "shepherd_hood"]),
    "forest_skills": (4, 2, 220, 31, "assets/battle/icons/skills/forest", [
        "heavy_root", "root_wave", "caustic_spores", "summon_grove",
        "oak_wrath", "forest_awakening", "contagion", "wild_growth"]),
    "common_icons": (3, 3, 48, 205, "assets/battle/icons/skills/common", [
        "magic", "summoning", "defense_down", "dot_vulnerability",
        "magic_projectile", "poison_needle", "weakening_strike"]),
    "forest_pet": (3, 1, 48, 205, "assets/battle/pets/forest", ["form_1", "form_2", "form_3"]),
}
CELL_BOUNDS = {"forest_pet": [(0, 0, 440, 1024), (440, 0, 930, 1024), (930, 0, 1536, 1024)]}


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def prepare(name: str, source_dir: Path) -> list[dict]:
    cols, rows, floor, span, target, names = SHEETS[name]
    source_dir = source_dir.resolve()
    source = source_dir / (name + ".png")
    metadata = json.loads(source.with_suffix(".png.json").read_text())
    if metadata["status"] != "succeeded":
        raise SystemExit(f"{name} is not a completed image; no replacement or retry made.")
    if name == "forest_equipment" and source_dir.resolve() == SOURCE.resolve():
        raise SystemExit("The v1 equipment is rejected: front-facing, not 3/4 right. Use an approved replacement source.")
    sheet = Image.open(source).convert("RGBA")
    records = []
    for index, asset_name in enumerate(names):
        x, y = index % cols, index // cols
        bounds = (x * sheet.width // cols, y * sheet.height // rows,
                  (x + 1) * sheet.width // cols, (y + 1) * sheet.height // rows)
        if name in CELL_BOUNDS:
            bounds = CELL_BOUNDS[name][index]
        cell = sheet.crop(bounds)
        # The skill sheet returned opaque symbols at alpha 251 over a spurious
        # low-alpha background; a documented alpha remap removes only that haze.
        cell.putalpha(cell.getchannel("A").point(lambda value: max(0, min(255, round((value - floor) * 255 / span)))))
        bbox = cell.getbbox()
        if bbox is None:
            raise SystemExit(f"Empty generated cell: {name}/{asset_name}")
        art = cell.crop(bbox)
        if name.endswith("pet"):
            height = (210, 285, 360)[index]
            factor = min(height / art.height, 340 / art.width)
            canvas = Image.new("RGBA", (384, 512))
        else:
            factor = min(416 / art.height, 416 / art.width)
            canvas = Image.new("RGBA", (512, 512))
        art = art.resize((round(art.width * factor), round(art.height * factor)), Image.Resampling.LANCZOS)
        top = 480 - art.height if name.endswith("pet") else (canvas.height - art.height) // 2
        canvas.alpha_composite(art, ((canvas.width - art.width) // 2, top))
        path = ROOT / target / (asset_name + ".png")
        archived = ROOT / "unused" / path.relative_to(ROOT)
        if archived.exists():
            path = archived
        path.parent.mkdir(parents=True, exist_ok=True)
        if path.exists():
            # Re-running offline extraction is safe only for byte-identical pixels.
            if Image.open(path).convert("RGBA").tobytes() != canvas.tobytes():
                raise SystemExit(f"Refusing to overwrite different existing artwork: {path}")
        else:
            canvas.save(path)
        records.append({"path": str(path.relative_to(ROOT)), "sha256": digest(path),
                        "source": str(source.relative_to(ROOT)), "source_sha256": digest(source),
                        "cell_bounds": bounds, "content_bounds": bbox,
                        "alpha_cleanup": {"floor": floor, "span": span},
                        "request_id": metadata.get("request_id"),
                        "usage": metadata.get("response", {}).get("usage"),
                        "sources": metadata.get("sources", {})})
    return records


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("sheets", nargs="+", choices=tuple(SHEETS))
    parser.add_argument("--source-dir", type=Path, default=SOURCE)
    args = parser.parse_args()
    previous = json.loads(MANIFEST.read_text()) if MANIFEST.exists() else {"assets": []}
    rejected = previous.get("rejected", []) + [row for row in previous["assets"] if row.get("status", "").startswith("rejected")]
    assets = {row["path"]: row for row in previous["assets"] if not row.get("status", "").startswith("rejected")}
    for name in args.sheets:
        for record in prepare(name, args.source_dir):
            assets[record["path"]] = record
    MANIFEST.write_text(json.dumps({"generator": "scripts/art/openai_image.py",
                                   "preparation": "scripts/art/prepare_build_art.py",
                                   "assets": list(assets.values()), "rejected": rejected}, ensure_ascii=False, indent=2) + "\n")
    print(f"Prepared {len(assets)} generated build assets; no API calls.")


if __name__ == "__main__":
    main()
