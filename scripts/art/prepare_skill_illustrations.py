"""Extract generated skill sheets into unique PNGs; never synthesize artwork."""

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    collections = json.loads((args.source / "collections.json").read_text())
    records = []
    for theme, rows in collections.items():
        source = args.source / f"{theme}.png"
        metadata = json.loads(source.with_suffix(".png.json").read_text())
        if metadata["status"] != "succeeded":
            raise SystemExit(f"Incomplete generation: {source}")
        sheet = Image.open(source).convert("RGBA")
        expected = (1536, max(2, (len(rows) + 3) // 4) * 384)
        if sheet.size != expected:
            raise SystemExit(f"Unexpected sheet dimensions {sheet.size}; expected {expected}: {source}")
        for index, (skill_id, _) in enumerate(rows):
            left, top = index % 4 * 384, index // 4 * 384
            cell = sheet.crop((left, top, left + 384, top + 384))
            # The image API returns opaque fills at alpha 253 and low-alpha haze
            # in the gutters. Keep the generated ink/fills, remove that haze.
            cell.putalpha(cell.getchannel("A").point(lambda alpha: max(0, min(255, round((alpha - 200) * 255 / 53)))))
            box = cell.getbbox()
            if box is None:
                raise SystemExit(f"Empty illustration: {theme}/{skill_id}")
            art = cell.crop(box)
            factor = min(416 / art.width, 416 / art.height)
            art = art.resize((round(art.width * factor), round(art.height * factor)), Image.Resampling.LANCZOS)
            canvas = Image.new("RGBA", (512, 512))
            canvas.alpha_composite(art, ((512 - art.width) // 2, (512 - art.height) // 2))
            target = ROOT / f"assets/battle/icons/skills/cards/{theme}/{skill_id}.png"
            archived = ROOT / "unused" / target.relative_to(ROOT)
            if archived.exists():
                target = archived
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists():
                raise SystemExit(f"Refusing to overwrite artwork: {target}")
            canvas.save(target)
            records.append({"id": skill_id, "path": str(target.relative_to(ROOT)),
                            "source": str(source), "cell": [left, top, left + 384, top + 384],
                            "alpha_cleanup": {"floor": 200, "span": 53},
                            "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
                            "request_id": metadata.get("request_id")})
    (args.source / "prepared_assets.json").write_text(json.dumps(records, ensure_ascii=False, indent=2) + "\n")
    print(f"Prepared {len(records)} unique skill illustrations.")


if __name__ == "__main__":
    main()
