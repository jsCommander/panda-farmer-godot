"""Generate the four authorized missing boss sheets, one call each, no retries."""

from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "releases/art-openai/bosses-three-forms-v1"
REFS = Path("/Users/jscom/coding/ld60 - ai slop td/assets/exports")
BOSSES = {
    "robots": ("robots_yard.png", "A hostile oversized ROBOT factory foreman. Same blue-gray steel box torso, yellow hazard shoulder panels, thick short mechanical arms, dark treads/boots and a bold angry rectangular face. Form one: simple blocky foreman with one wrench-like fist. Form two: broader armored chest with one big electric coil and larger blunt shoulders. Form three: huge compact reactor robot with two large shoulder coils, a large yellow chest core and heavier feet. Electrical theme, but no floating lightning, particles or tiny cables. Weakened poses slump with lowered arms and bent knees, machinery remains intact."),
    "ocean": ("ocean_seabed.png", "A malicious giant purple KRAKEN. One unified full-body creature per cell: large rounded mantle head, big white angry eyes, a short scowling beak mouth and four to six thick visible curling tentacles that support the body. Form one: simple small mantle and short tentacles. Form two: larger crown-like mantle with two blunt fins and heavier tentacles. Form three: imposing crowned deep-sea kraken with three broad pale-blue coral-like crown points, broad mantle and huge chunky tentacles. No human torso or arms, no cut-off tentacle parts. Water/ice theme, no baked water, mist or aura. Weakened poses are intact slumped mantles with low curled tentacles, still facing left."),
    "space": ("space_plain.png", "A hostile ORBITAL GUARDIAN, a large chunky floating-armored alien sentinel with two broad boot feet, two mitten-like mechanical fists and a simple angular helmet with big white angry eyes. Dark purple armor, blue-gray plates, one large cyan star-shaped core on the chest. Form one: compact simple sentinel. Form two: broader shoulder armor, one large crescent-shaped helmet crest. Form three: imposing wide armored stellar guardian with three big crown-like helmet points and heavy shoulder plates. SAME recognizable face and core. Gravity/star theme but no scenery, planets, floating debris or baked glow. Weakened poses lower their fists and bend their knees; all armor remains intact."),
    "necropolis": ("forest_clearing.png", "A malicious but child-friendly NECROMANCER, not a skeleton boss collage. A squat robed sorcerer with a simple pale skull-like round face, large white angry eyes with black pupils, two small visible boot feet, two mitten hands and one thick crooked bone staff held on the LEFT-facing attack side. Purple/near-black robe, acid-green cloth accent, thick bone details. Form one: plain hood and short staff. Form two: larger hood with two blunt bone points and broad shoulder cape. Form three: an imposing crown of three big blunt bone points, wide purple layered robe and a larger staff with ONE green crystal. Still the same recognizable character. No gore, realistic skull anatomy, horror, floating souls, flames, pets or aura. Weakened poses kneel/slump with lowered staff, robe and body remain intact."),
}


def command(zone: str) -> list[str]:
    background, subject = BOSSES[zone]
    args = [sys.executable, str(ROOT / "scripts/art/openai_image.py"), "edit"]
    for name in ("dev_head.png", "dev_front.png", "dev_backend.png", "shit_body.png"):
        args += ["--image", str(REFS / name)]
    args += ["--image", str(ROOT / "assets/battle/backgrounds" / background),
             "--image", str(ROOT / "assets/battle/bosses/forest/phase_3.png"),
             "--prompt-file", str(ROOT / "scripts/art/data/bosses_three_forms.prompt.txt"),
             "--prompt", subject, "--out", str(OUT / (zone + ".png")),
             "--size", "1536x1536", "--quality", "high", "--timeout", "600"]
    return args


def run(zone: str) -> dict:
    result = subprocess.run(command(zone), capture_output=True, text=True, check=False)
    (OUT / (zone + ".log")).write_text(result.stdout + result.stderr)
    row = {"zone": zone, "exit_code": result.returncode, "automatic_retries": 0}
    print(json.dumps(row), flush=True)
    return row


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for zone in BOSSES:
        result = subprocess.run(command(zone) + ["--dry-run"], capture_output=True, text=True, check=False)
        if result.returncode:
            raise SystemExit(result.stderr)
        (OUT / (zone + "-dry-run.json")).write_text(result.stdout)
    with ThreadPoolExecutor(max_workers=3) as pool:
        rows = list(pool.map(run, BOSSES))
    (OUT / "generation_manifest.json").write_text(json.dumps(rows, indent=2) + "\n")
    raise SystemExit(0 if all(row["exit_code"] == 0 for row in rows) else 1)


if __name__ == "__main__":
    main()
