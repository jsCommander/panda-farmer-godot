"""Author missing EnemyData forms with their summons. Never replace authored content."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = {
    "robots": ("robots_boss", "Главный сборщик", [20, 26, 32], [2, 3, 4], [2, 3, 4], "reactor_overheat",
               ["robot_worker", "robot_drone", "robot_magnet", "robot_battery"], "lightning"),
    "ocean": ("ocean_boss", "Кракен глубин", [23, 30, 37], [3, 4, 5], [4, 4, 5], "deep_pressure",
              ["ocean_crab", "ocean_jelly", "ocean_shell", "ocean_puffer"], "ice_shard"),
    "space": ("space_boss", "Орбитальный страж", [26, 34, 42], [3, 4, 5], [4, 5, 6], "orbital_breach",
              ["space_alien", "space_ufo", "space_crystal", "space_rover"], "drain_mote"),
    "necropolis": ("necropolis_boss", "Владыка Некрополя", [29, 38, 47], [4, 5, 6], [4, 5, 6], "poison_lead",
                   ["necropolis/skeleton", "necropolis/ghost", "necropolis/bone_guard", "necropolis/apprentice"], "poison_bubble"),
}


def write_new(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and path.read_text() != text:
        raise SystemExit(f"Refusing to overwrite edited Resource: {path}")
    path.write_text(text)


def main() -> None:
    for zone, (boss_id, name, health, strength, defense, skill, helpers, particle) in DATA.items():
        for phase in range(3):
            enemy_id = boss_id if phase == 0 else f"{zone}_phase_{phase + 1}"
            boss_path = f"game_data/enemy/{boss_id}.tres" if phase == 0 else f"game_data/enemy/boss_forms/{enemy_id}.tres"
            if (ROOT / boss_path).exists():
                continue
            refs = "\n".join(f'[ext_resource type="Resource" path="res://game_data/enemy/{helper}.tres" id="helper{index}"]' for index, helper in enumerate(helpers[:phase + 2]))
            array = ", ".join(f'ExtResource("helper{index}")' for index in range(phase + 2))
            forms = ""
            form_assignment = ""
            if phase == 0:
                forms = "\n".join(f'[ext_resource type="Resource" path="res://game_data/enemy/boss_forms/{zone}_phase_{index}.tres" id="phase{index}"]' for index in (2, 3))
                form_assignment = 'phases = Array[ExtResource("data")]([ExtResource("phase2"), ExtResource("phase3")])\n'
            write_new(ROOT / boss_path, f'''[gd_resource type="Resource" script_class="EnemyData" format=3]
[ext_resource type="Script" path="res://game_data/enemy/enemy_data.gd" id="data"]
[ext_resource type="PackedScene" path="res://components/rigs/large_monster_rig.tscn" id="rig"]
[ext_resource type="Texture2D" path="res://assets/battle/bosses/{zone}/phase_{phase + 1}.png" id="art"]
[ext_resource type="Texture2D" path="res://assets/battle/bosses/{zone}/phase_{phase + 1}_weakened.png" id="down"]
[ext_resource type="Script" path="res://game_data/skill/skill_data.gd" id="skill_type"]
[ext_resource type="Resource" path="res://game_data/skill/monsters/{skill}.tres" id="skill"]
{refs}
{forms}
[ext_resource type="Texture2D" path="res://assets/battle/effects/particles/{particle}.png" id="particle"]
[resource]
script = ExtResource("data")
id = "{enemy_id}"
zone_id = "{zone}"
display_name = "{name} · форма {phase + 1}"
description = "Усиленная форма босса. Превращение начинается только после зачистки всей группы."
max_health = {health[phase]}
strength = {strength[phase]}
defense = {defense[phase]}
skills = Array[ExtResource("skill_type")]([ExtResource("skill")])
rig_scene = ExtResource("rig")
texture = ExtResource("art")
defeated_texture = ExtResource("down")
overhead_offset = Vector2(0, -570)
impact_offset = Vector2(0, -275)
{form_assignment}summons = Array[ExtResource("data")]([{array}])
phase_transition_particle = ExtResource("particle")
''')
    print("Enemy form resources are available.")


if __name__ == "__main__":
    main()
