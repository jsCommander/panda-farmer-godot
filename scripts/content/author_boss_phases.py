"""Author missing boss waves from existing forms and guards; never replace content."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GUARDS = {
    "forest": ["forest_goblin", "forest_mushroom_round", "forest_stump"],
    "robots": ["robot_worker", "robot_magnet", "robot_roller"],
    "ocean": ["ocean_puffer", "ocean_jelly", "ocean_crab"],
    "space": ["space_meteor", "space_crystal", "space_rover"],
    "necropolis": ["necropolis/skeleton", "necropolis/apprentice", "necropolis/bone_guard"],
    "district": ["district/gopnik", "district/seed_eater", "district/garage_bruiser"],
    "lava": ["lava/elemental", "lava/flame", "lava/basalt_guard"],
}


def write_new(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_text() != text:
        raise SystemExit(f"Refusing to overwrite edited Resource: {path}")
    path.write_text(text)


def main() -> None:
    for zone, guards in GUARDS.items():
        for phase in range(3):
            suffix = "" if phase == 0 else f"_{phase + 1}"
            path = ROOT / f"game_data/battle/waves/{zone}_boss{suffix}.tres"
            if path.exists():
                continue
            boss = f"{zone}_boss" if phase == 0 else f"boss_forms/{zone}_phase_{phase + 1}"
            roster = [boss, *guards[:2 + phase]]
            if phase == 2:
                roster.append(guards[2])
            for enemy in roster:
                if not (ROOT / f"game_data/enemy/{enemy}.tres").is_file():
                    raise SystemExit(f"Missing authored boss form or guard: {enemy}")
            refs = "\n".join(f'[ext_resource type="Resource" path="res://game_data/enemy/{enemy}.tres" id="e{index}"]'
                             for index, enemy in enumerate(roster))
            array = ", ".join(f'ExtResource("e{index}")' for index in range(len(roster)))
            write_new(path, f'''[gd_resource type="Resource" script_class="BattleWaveData" format=3]
[ext_resource type="Script" path="res://game_data/battle/battle_wave_data.gd" id="wave"]
[ext_resource type="Script" path="res://game_data/enemy/enemy_data.gd" id="enemy"]
{refs}
[resource]
script = ExtResource("wave")
enemies = Array[ExtResource("enemy")]([{array}])
''')
    print("Three boss waves per zone are available.")


if __name__ == "__main__":
    main()
