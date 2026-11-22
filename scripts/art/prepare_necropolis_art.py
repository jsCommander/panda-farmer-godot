"""Prepare the reviewed replacement zone PNGs and retain their provenance."""

import hashlib
import argparse
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "releases/art-openai/necropolis-v1"
NAMES = ["skeleton", "ghost", "ghoul", "bone_guard", "bat", "apprentice"]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--update-reviewed", action="store_true")
    args = parser.parse_args()
    manifest = SOURCE / "prepared_assets.json"
    previous = {row["path"]: row["sha256"] for row in json.loads(manifest.read_text())["assets"]} if manifest.exists() else {}
    records = []
    for name in ("mobs", "island", "background"):
        source = (ROOT / "releases/art-openai/necropolis-v2-opaque" if name == "background" else SOURCE) / (name + ".png")
        metadata = json.loads(source.with_suffix(".png.json").read_text())
        if metadata["status"] != "succeeded":
            raise SystemExit(f"Incomplete source: {source}")
        image = Image.open(source).convert("RGBA")
        outputs = []
        if name == "mobs":
            for index, enemy in enumerate(NAMES):
                # Inspected bottom-row gutters differ from the requested grid;
                # using x=512 would clip the bat wing into the guard sprite.
                cuts = (0, 512, 1024, 1536) if index < 3 else (0, 466, 1030, 1536)
                bounds = (cuts[index % 3], index // 3 * 512, cuts[index % 3 + 1], (index // 3 + 1) * 512)
                cell = image.crop(bounds)
                cell.putalpha(cell.getchannel("A").point(lambda a: max(0, min(255, round((a - 48) * 255 / 205)))))
                art = cell.crop(cell.getbbox())
                factor = min(416 / art.height, 460 / art.width)
                art = art.resize((round(art.width * factor), round(art.height * factor)), Image.Resampling.LANCZOS)
                canvas = Image.new("RGBA", (512, 512))
                canvas.alpha_composite(art, ((512 - art.width) // 2, 480 - art.height))
                outputs.append((f"assets/battle/enemies/necropolis/{enemy}.png", canvas, bounds))
        elif name == "island":
            image.putalpha(image.getchannel("A").point(lambda a: max(0, min(255, round((a - 48) * 255 / 205)))))
            outputs.append(("assets/battle/world_map/necropolis.png", image.resize((1536, 768), Image.Resampling.LANCZOS), None))
        else:
            if image.getchannel("A").getextrema() != (255, 255):
                raise SystemExit("Arena must have truly opaque sky and floor.")
            outputs.append(("assets/battle/backgrounds/necropolis.png", image.resize((1536, 864), Image.Resampling.LANCZOS), None))
        for relative, canvas, bounds in outputs:
            target = ROOT / relative
            archived = ROOT / "unused" / relative
            if archived.exists():
                target = archived
            record_path = str(target.relative_to(ROOT))
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists() and Image.open(target).convert("RGBA").tobytes() != canvas.tobytes():
                if not args.update_reviewed or previous.get(record_path, previous.get(relative)) != hashlib.sha256(target.read_bytes()).hexdigest():
                    raise SystemExit(f"Refusing to overwrite unreviewed/edited artwork: {target}")
            canvas.save(target)
            records.append({"path": record_path, "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
                            "source": str(source.relative_to(ROOT)), "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
                            "cell_bounds": bounds, "alpha_cleanup": None if name == "background" else {"floor": 48, "span": 205},
                            "request_id": metadata.get("request_id"), "sources": metadata.get("sources", {}),
                            "usage": metadata.get("response", {}).get("usage")})
    manifest.write_text(json.dumps({"assets": records}, ensure_ascii=False, indent=2) + "\n")
    print(f"Prepared {len(records)} generated zone assets; no API calls.")


if __name__ == "__main__":
    main()
