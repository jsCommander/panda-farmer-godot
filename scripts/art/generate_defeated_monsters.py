"""Generate or extract intact defeated poses using the original monster artwork."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
COLLECTIONS = json.loads((ROOT / "scripts/art/data/defeated_monsters.json").read_text())


def generate(zone: str, output: Path, references: Path) -> int:
    monsters = COLLECTIONS[zone]
    prompt = (
        "Create a transparent 1536x768 production sprite sheet: THREE equal 512x768 cells, one row. "
        "Images 1-3 are the EXACT three source monsters, in left-to-right cell order. "
        "Draw each of those same monsters ONCE in an intact DEFEATED resting pose. Preserve its identity, "
        "colors, body parts, equipment, chunky silhouette and facing direction. Slumped seated or kneeling, "
        "lowered arms, tired eyes: clearly defeated but alive and child-friendly. Machines slump and stop, "
        "the crystal tilts and dims, the mushroom bends its cap. No new character designs, broken pieces, "
        "injuries, gore, skull symbols or X eyes. Image 4 is the approved boss defeated-pose reference. "
        "Remaining images are the approved handmade style: thick uneven near-black outlines, flat opaque "
        "fills, deliberately simple rough cartoon drawing. No realism, glossy rendering or gradients. "
        "Each entire figure stays inside the central 424x550 area of its own cell, with generous transparent "
        "gutters. Genuine RGBA transparency, no floor, shadow, scenery, aura, captions, grid or borders. "
        "Do not draw any of the style-reference characters or excrement. Exactly three complete poses."
    )
    command = [sys.executable, str(ROOT / "scripts/art/openai_image.py"), "edit"]
    for monster in monsters:
        command += ["--image", str(ROOT / f"assets/battle/enemies/{monster}.png")]
    command += ["--image", str(ROOT / f"assets/battle/bosses/{zone}/phase_1_weakened.png")]
    for name in ("dev_head.png", "dev_front.png", "dev_backend.png", "shit_body.png"):
        command += ["--image", str(references / name)]
    command += ["--prompt", prompt, "--out", str(output / f"{zone}.png"),
                "--size", "1536x768", "--quality", "high", "--timeout", "600"]
    result = subprocess.run(command, capture_output=True, text=True, check=False)
    (output / f"{zone}.log").write_text(result.stdout + result.stderr)
    print(json.dumps({"zone": zone, "poses": 3, "exit_code": result.returncode,
                      "automatic_retries": 0}), flush=True)
    return result.returncode


def prepare(output: Path) -> None:
    from PIL import Image
    from prepare_boss_art import isolate

    for zone, monsters in COLLECTIONS.items():
        source = output / f"{zone}.png"
        metadata = json.loads(source.with_suffix(".png.json").read_text())
        if metadata["status"] != "succeeded":
            raise SystemExit(f"Incomplete generation: {source}")
        sheet = Image.open(source).convert("RGBA")
        for index, monster in enumerate(monsters):
            cell = sheet.crop((index * 512, 0, (index + 1) * 512, 768))
            cell = isolate(cell)
            box = cell.getbbox()
            if box is None:
                raise SystemExit(f"Empty pose: {monster}")
            pose = cell.crop(box)
            original = Image.open(ROOT / f"assets/battle/enemies/{monster}.png").convert("RGBA")
            original_box = original.getbbox()
            width = original_box[2] - original_box[0]
            height = original_box[3] - original_box[1]
            pose.thumbnail((width, height), Image.Resampling.LANCZOS)
            canvas = Image.new("RGBA", original.size)
            canvas.alpha_composite(pose, ((original.width - pose.width) // 2, original_box[3] - pose.height))
            target = ROOT / f"assets/battle/enemies/defeated/{monster}.png"
            target.parent.mkdir(parents=True, exist_ok=True)
            if target.exists():
                raise SystemExit(f"Refusing to overwrite {target}")
            canvas.save(target)
    print("Prepared 15 generated defeated poses; no API calls.")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=("generate", "prepare"))
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--references", type=Path)
    args = parser.parse_args()
    output = args.output.resolve()
    if ROOT / "releases/art-openai" not in output.parents:
        parser.error("Output must be under releases/art-openai.")
    if args.command == "prepare":
        prepare(output)
        return
    if args.references is None:
        parser.error("Generation requires --references with the approved handmade PNG files.")
    for zone in COLLECTIONS:
        if (output / f"{zone}.png").exists() or (output / f"{zone}.png.json").exists():
            parser.error(f"A request already exists for {zone}; no automatic retries.")
    output.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=3) as pool:
        codes = list(pool.map(lambda zone: generate(zone, output, args.references), COLLECTIONS))
    raise SystemExit(0 if all(code == 0 for code in codes) else 1)


if __name__ == "__main__":
    main()
