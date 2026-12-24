#!/usr/bin/env python3
"""Generate the typed data resource consumed by GameDataRegistry."""

import json
import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = Path("game_data/registry/registry_data.tres")
GROUPS = {
    "ItemData": "items",
    "SkillData": "skills",
    "EnemyData": "enemies",
    "LearningTopic": "topics",
    "LearningCourse": "courses",
    "CampaignLevelData": "levels",
}


def generate(root: Path = ROOT) -> None:
    data = root / "game_data"
    groups: dict[str, dict[str, Path]] = {name: {} for name in GROUPS.values()}
    for path in sorted(data.rglob("*.tres")):
        text = path.read_text(encoding="utf-8")
        kind = re.search(r'script_class="([^"]+)"', text.partition("\n")[0])
        if not kind or kind[1] not in GROUPS:
            continue
        group = GROUPS[kind[1]]
        if group == "levels" and not path.is_relative_to(data / "campaign/levels"):
            continue  # The library keeper is a template, not a selectable campaign lesson.
        body = text.partition("\n[resource]\n")[2]
        fields = dict(re.findall(r"(?m)^(\w+) = (.+)$", body))
        if group == "skills" and fields.get("ordinary_attack") != "true" and fields.get("slot", "null") == "null":
            continue
        identity = json.loads(fields["id"])
        if not identity or identity in groups[group]:
            raise ValueError(f"{path}: empty or duplicate {group} ID {identity!r}")
        groups[group][identity] = path

    header = ['[gd_resource type="Resource" script_class="RegistryData" format=3]\n',
              '[ext_resource type="Script" path="res://game_data/registry/registry_data.gd" id="registry"]']
    properties = ['\n[resource]', 'script = ExtResource("registry")']

    def reference(path: Path, ref: str) -> str:
        source = json.dumps("res://" + path.relative_to(root).as_posix(), ensure_ascii=False)
        header.append(f'[ext_resource type="Resource" path={source} id="{ref}"]')
        return f'ExtResource("{ref}")'

    for name, entries in groups.items():
        properties.append(f"{name} = {{")
        for key, path in entries.items():
            value = reference(path, f"{name}_{key}")
            properties.append(f"{json.dumps(key, ensure_ascii=False)}: {value},")
        properties.append("}")
    properties.append('player = ' + reference(data / "player/player.tres", "player"))
    properties.append('campaign = ' + reference(data / "campaign/main_campaign.tres", "campaign"))
    (root / OUTPUT).write_text("\n".join(header + properties) + "\n", encoding="utf-8")


if __name__ == "__main__":
    generate()
