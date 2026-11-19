"""Crop the six actual generated treant poses; never draw replacement artwork."""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "releases/art-openai/forest-boss-v1/treant_forms.png"
TARGET = ROOT / "assets/battle/bosses/forest"
# Actual opaque silhouettes in the returned sheet (its columns were not equal).
BOUNDS = [
    [(30, 189, 404, 708), (24, 1047, 387, 1470)],
    [(425, 119, 897, 711), (428, 948, 871, 1471)],
    [(923, 67, 1517, 720), (922, 908, 1503, 1480)],
]


def digest(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main() -> None:
    sheet = Image.open(SOURCE).convert("RGBA")
    TARGET.mkdir(parents=True, exist_ok=True)
    records = []
    review = Image.new("RGBA", (1536, 1536), "#dce8d3")
    for phase, poses in enumerate(BOUNDS):
        factor = (570, 625, 670)[phase] / (poses[0][3] - poses[0][1])
        for pose, bounds in enumerate(poses):
            rectangle = (bounds[0] - 4, bounds[1] - 4, bounds[2] + 4, bounds[3] + 4)
            art = sheet.crop(rectangle)
            # Strip the unintended exterior haze and repair nearly opaque fills.
            art.putalpha(art.getchannel("A").point(lambda v: max(0, min(255, round((v - 48) * 255 / 192)))))
            art = art.resize((round(art.width * factor), round(art.height * factor)), Image.Resampling.LANCZOS)
            canvas = Image.new("RGBA", (768, 1024))
            canvas.alpha_composite(art, ((768 - art.width) // 2, 960 - art.height))
            name = f"phase_{phase + 1}" + ("_weakened" if pose else "") + ".png"
            path = TARGET / name
            if path.exists():
                raise SystemExit(f"Refusing to overwrite artwork: {path}")
            canvas.save(path)
            preview = canvas.resize((512, 683), Image.Resampling.LANCZOS)
            review.alpha_composite(preview, (phase * 512, pose * 768 + 40))
            records.append({"path": str(path.relative_to(ROOT)), "source_crop": rectangle, "sha256": digest(path)})
    review.convert("RGB").save(SOURCE.parent / "prepared_review.png")
    metadata = json.loads(SOURCE.with_name(SOURCE.name + ".json").read_text())
    record = {
        "status": "generated_and_connected", "generator": "scripts/art/openai_image.py edit",
        "model": metadata["parameters"]["model"], "quality": "high", "complexity": "medium",
        "request_id": metadata["request_id"], "requests": 1, "retries": 0,
        "source": str(SOURCE.relative_to(ROOT)), "request_metadata": str(SOURCE.relative_to(ROOT)) + ".json",
        "prompt": "scripts/art/data/openai_forest_boss.prompt.txt", "preparation_script": "scripts/art/prepare_forest_boss.py",
        "style_references": ["ld60 - ai slop td/assets/exports/" + name for name in
                             ("dev_head.png", "dev_front.png", "dev_backend.png", "shit_body.png")]
                            + ["assets/battle/backgrounds/forest_clearing.png"],
        "source_size": [1536, 1536], "installed_size": [768, 1024], "foot_baseline": 960,
        "usage": {"input_tokens": 2450, "image_input_tokens": 1652, "text_input_tokens": 798, "image_output_tokens": 2511},
        "source_sha256": digest(SOURCE),
        "preparation": "Crop generated raster poses, clean alpha, scale and align feet. No drawn substitutes or SVG rasterization.",
        "assets": records,
    }
    (ROOT / "scripts/art/data/openai_forest_boss_assets.json").write_text(json.dumps(record, indent=2) + "\n")
    print(f"Installed {len(records)} generated treant PNGs with a shared foot baseline.")


if __name__ == "__main__":
    main()
