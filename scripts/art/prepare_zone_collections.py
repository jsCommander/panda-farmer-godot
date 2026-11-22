"""Extract the twelve reviewed location sheets; no API calls or synthetic art."""

import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "releases/art-openai/zone-collections-v1"
ZONES = json.loads((ROOT / "scripts/art/data/zone_collections.json").read_text())
PET_GUTTERS = {"robots": (366, 920), "ocean": (368, 832), "space": (388, 892), "necropolis": (348, 830)}


def main() -> None:
    records = []
    for zone, data in ZONES.items():
        for category in ("equipment", "skills", "pet"):
            source = SOURCE / f"{zone}_{category}.png"
            metadata = json.loads(source.with_suffix(".png.json").read_text())
            if metadata["status"] != "succeeded":
                raise SystemExit(f"Incomplete source: {source}")
            sheet = Image.open(source).convert("RGBA")
            names = ["form_1", "form_2", "form_3"] if category == "pet" else [row[0] for row in data[category]]
            for index, name in enumerate(names):
                if category == "pet":
                    cuts = (0, *PET_GUTTERS[zone], sheet.width)
                    bounds = (cuts[index], 0, cuts[index + 1], sheet.height)
                else:
                    bounds = (index % 4 * sheet.width // 4, index // 4 * sheet.height // 2,
                              (index % 4 + 1) * sheet.width // 4, (index // 4 + 1) * sheet.height // 2)
                cell = sheet.crop(bounds)
                # The returned sheets contain low-alpha baked haze. Keep opaque
                # ink/fills (253–254), remove the haze and resample clean edges.
                cell.putalpha(cell.getchannel("A").point(lambda a: max(0, min(255, round((a - 200) * 255 / 53)))))
                box = cell.getbbox()
                if box is None:
                    raise SystemExit(f"Empty sprite: {zone}/{category}/{name}")
                art = cell.crop(box)
                if category == "pet":
                    factor = min((210, 285, 360)[index] / art.height, 340 / art.width)
                    canvas = Image.new("RGBA", (384, 512))
                    target_dir = f"assets/battle/pets/{zone}"
                else:
                    factor = min(416 / art.height, 416 / art.width)
                    canvas = Image.new("RGBA", (512, 512))
                    target_dir = f"assets/images/items/{zone}" if category == "equipment" else f"assets/battle/icons/skills/{zone}"
                art = art.resize((round(art.width * factor), round(art.height * factor)), Image.Resampling.LANCZOS)
                top = 480 - art.height if category == "pet" else (512 - art.height) // 2
                canvas.alpha_composite(art, ((canvas.width - art.width) // 2, top))
                target = ROOT / target_dir / (name + ".png")
                archived = ROOT / "unused" / target.relative_to(ROOT)
                if archived.exists():
                    target = archived
                target.parent.mkdir(parents=True, exist_ok=True)
                if target.exists() and Image.open(target).convert("RGBA").tobytes() != canvas.tobytes():
                    raise SystemExit(f"Refusing to overwrite different artwork: {target}")
                canvas.save(target)
                records.append({"path": str(target.relative_to(ROOT)), "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
                                "source": str(source.relative_to(ROOT)), "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
                                "cell_bounds": bounds, "content_bounds": box, "alpha_cleanup": {"floor": 200, "span": 53},
                                "request_id": metadata.get("request_id"), "sources": metadata.get("sources", {}),
                                "usage": metadata.get("response", {}).get("usage")})
    (SOURCE / "prepared_assets.json").write_text(json.dumps({"assets": records}, ensure_ascii=False, indent=2) + "\n")
    print(f"Prepared {len(records)} generated location sprites; no API calls.")


if __name__ == "__main__":
    main()
