"""Extract reviewed generated boss sheets without drawing replacement artwork."""

import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "releases/art-openai/bosses-three-forms-v1"
BOUNDS = {
    "robots": [(15, 249, 440, 734), (474, 117, 974, 734), (1004, 81, 1526, 734),
               (30, 1018, 414, 1466), (464, 861, 941, 1469), (1007, 840, 1503, 1469)],
    "ocean": [(28, 338, 412, 781), (452, 237, 911, 784), (928, 60, 1505, 796),
              (32, 1101, 407, 1461), (452, 1011, 886, 1462), (934, 903, 1511, 1467)],
    "space": [(36, 238, 422, 733), (453, 124, 939, 732), (960, 49, 1500, 731),
              (56, 994, 405, 1460), (463, 884, 909, 1459), (956, 837, 1483, 1462)],
    "necropolis": [(15, 266, 411, 778), (467, 166, 950, 779), (985, 74, 1518, 784),
                   (34, 1040, 466, 1478), (464, 973, 975, 1480), (968, 934, 1517, 1487)],
}


def isolate(cell: Image.Image) -> Image.Image:
    """Keep the connected figure and its AA edge, not a neighbouring cell/glow."""
    width, height = cell.size
    mask = bytearray(1 if value >= 200 else 0 for value in cell.getchannel("A").tobytes())
    largest = []
    for seed in range(width * height):
        if not mask[seed]:
            continue
        mask[seed] = 0
        stack, component = [seed], []
        while stack:
            point = stack.pop()
            component.append(point)
            y, x = divmod(point, width)
            for neighbour in (point - 1 if x else -1, point + 1 if x + 1 < width else -1,
                              point - width, point + width):
                if 0 <= neighbour < width * height and mask[neighbour]:
                    mask[neighbour] = 0
                    stack.append(neighbour)
        if len(component) > len(largest):
            largest = component
    keep = bytearray(width * height)
    for point in largest:
        keep[point] = 255
    edge = Image.frombytes("L", cell.size, bytes(keep)).filter(ImageFilter.MaxFilter(5))
    alpha = cell.getchannel("A").point(lambda a: max(0, min(255, round((a - 48) * 255 / 205))))
    cell.putalpha(ImageChops.multiply(alpha, edge))
    return cell


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--update-reviewed", action="store_true")
    args = parser.parse_args()
    manifest = ROOT / "scripts/art/data/openai_boss_assets.json"
    previous = {row["path"]: row["sha256"] for row in json.loads(manifest.read_text())["assets"]} if manifest.exists() else {}
    records = []
    for zone in ("robots", "ocean", "space", "necropolis"):
        source = SOURCE / (zone + ".png")
        metadata = json.loads(source.with_suffix(".png.json").read_text())
        if metadata["status"] != "succeeded":
            raise SystemExit(f"Incomplete source: {source}")
        sheet = Image.open(source).convert("RGBA")
        for column in range(3):
            pair = []
            for row in range(2):
                # The generated gutters are unequal, and ocean/necropolis feet
                # extend past y=768. Reviewed connected bounds preserve whole poses.
                left, top, right, bottom = BOUNDS[zone][row * 3 + column]
                bounds = (max(0, left - 4), max(0, top - 4), min(sheet.width, right + 4), min(sheet.height, bottom + 4))
                cell = isolate(sheet.crop(bounds))
                box = cell.getbbox()
                if box is None:
                    raise SystemExit(f"Empty cell: {zone}/{column}/{row}")
                pair.append((cell.crop(box), bounds, box))
            factor = min((510, 590, 680)[column] / pair[0][0].height, 620 / max(entry[0].width for entry in pair))
            for row, (art, bounds, box) in enumerate(pair):
                canvas = Image.new("RGBA", (768, 1024))
                art = art.resize((round(art.width * factor), round(art.height * factor)), Image.Resampling.LANCZOS)
                canvas.alpha_composite(art, ((768 - art.width) // 2, 960 - art.height))
                target = ROOT / f"assets/battle/bosses/{zone}/phase_{column + 1}{'_weakened' if row else ''}.png"
                target.parent.mkdir(parents=True, exist_ok=True)
                if target.exists() and Image.open(target).convert("RGBA").tobytes() != canvas.tobytes():
                    relative = str(target.relative_to(ROOT))
                    if not args.update_reviewed or previous.get(relative) != hashlib.sha256(target.read_bytes()).hexdigest():
                        raise SystemExit(f"Refusing to overwrite unreviewed/edited artwork: {target}")
                canvas.save(target)
                records.append({"path": str(target.relative_to(ROOT)), "sha256": hashlib.sha256(target.read_bytes()).hexdigest(),
                                "source": str(source.relative_to(ROOT)), "source_sha256": hashlib.sha256(source.read_bytes()).hexdigest(),
                                 "cell_bounds": bounds, "content_bounds": box,
                                 "alpha_cleanup": {"floor": 48, "span": 205, "connected_figure_edge": 2},
                                "request_id": metadata.get("request_id"), "sources": metadata.get("sources", {}),
                                "usage": metadata.get("response", {}).get("usage")})
    manifest.write_text(json.dumps({"assets": records}, ensure_ascii=False, indent=2) + "\n")
    print(f"Prepared {len(records)} generated boss sprites; no API calls.")


if __name__ == "__main__":
    main()
